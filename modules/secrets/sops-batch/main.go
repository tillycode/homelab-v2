// sops-batch returns encrypted YAML, optionally paired with the original plaintext.
package main

import (
	"bytes"
	"encoding/base64"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"os"
	"slices"
	"strings"

	"github.com/getsops/sops/v3"
	"github.com/getsops/sops/v3/aes"
	"github.com/getsops/sops/v3/cmd/sops/common"
	"github.com/getsops/sops/v3/cmd/sops/formats"
	"github.com/getsops/sops/v3/config"
	"github.com/getsops/sops/v3/keyservice"
	"github.com/getsops/sops/v3/stores"
	yamlstore "github.com/getsops/sops/v3/stores/yaml"
	"github.com/getsops/sops/v3/version"
)

type request struct {
	Filename     string      `json:"filename"`
	Config       string      `json:"config"`
	Encrypted    []byte      `json:"encrypted"` // JSON null creates a document
	Operations   []operation `json:"operations"`
	Rotate       bool        `json:"rotate"`
	ReturnValues bool        `json:"return_values"`
}

type operation struct {
	Op     string          `json:"op"` // "set" or "unset"
	Path   []any           `json:"path"`
	Value  json.RawMessage `json:"value"`
	Binary bool            `json:"binary"` // Value is base64-encoded
}

func main() {
	out, err := run(os.Stdin, keyservice.NewLocalClient())
	if err == nil {
		_, err = os.Stdout.Write(out)
	}
	if err != nil {
		fmt.Fprintln(os.Stderr, "sops-batch:", err)
		os.Exit(1)
	}
}

func run(in io.Reader, client keyservice.KeyServiceClient) ([]byte, error) {
	var r request
	d := json.NewDecoder(in)
	d.DisallowUnknownFields()
	if d.Decode(&r) != nil || d.Decode(new(any)) != io.EOF {
		return nil, errors.New("expected one valid JSON batch")
	}
	if !formats.IsYAMLFile(r.Filename) {
		return nil, errors.New("filename must end in .yaml or .yml")
	}
	store, rule, err := r.settings()
	if err != nil {
		return nil, err
	}

	services := []keyservice.KeyServiceClient{client}
	cipher := aes.NewCipher()
	tree := sops.Tree{FilePath: r.Filename}
	if r.Encrypted == nil {
		if rule == nil {
			return nil, errors.New("creation requires a recipient configuration")
		}
		tree.Branches = sops.TreeBranches{{}}
		tree.Metadata = newMetadata(rule)
		r.Rotate = true
	} else {
		tree, err = store.LoadEncryptedFile(r.Encrypted)
		if err != nil {
			return nil, errors.New("invalid encrypted YAML document")
		}
		if len(tree.Branches) != 1 {
			return nil, errors.New("expected exactly one YAML document")
		}
		tree.FilePath = r.Filename
		order := sops.DefaultDecryptionOrder
		if v := os.Getenv("SOPS_DECRYPTION_ORDER"); v != "" {
			order = strings.Split(v, ",")
		}
		_, err = common.DecryptTree(common.DecryptTreeOpts{
			Tree: &tree, Cipher: cipher, KeyServices: services, DecryptionOrder: order,
		})
		if err != nil {
			return nil, errors.New("cannot decrypt document or verify its MAC")
		}
	}

	// Encryption mutates the tree in place. Capture verified values before edits.
	var before []byte
	if r.ReturnValues {
		before, err = store.EmitPlainFile(tree.Branches)
		if err != nil {
			return nil, errors.New("cannot serialize original values")
		}
	}

	edited := tree.Branches[0]
	for i, op := range r.Operations {
		edited, err = op.apply(edited)
		if err != nil {
			return nil, fmt.Errorf("operation %d: %w", i+1, err)
		}
	}

	added, err := r.syncRecipients(&tree.Metadata, rule, services)
	if err != nil {
		return nil, err
	}
	if r.Rotate {
		if _, errs := tree.GenerateDataKeyWithKeyServices(services); len(errs) > 0 {
			return nil, errors.New("cannot wrap new data key")
		}
		cipher = aes.NewCipher()
	}
	if r.Rotate || !edited.Equals(tree.Branches[0]) {
		tree.Branches[0] = edited
		if err := common.EncryptTree(common.EncryptTreeOpts{
			Tree: &tree, Cipher: cipher, DataKey: tree.Metadata.DataKey,
		}); err != nil {
			return nil, errors.New("cannot encrypt document")
		}
	} else if added {
		// Preserve ciphertext, MAC and timestamp when only recipients changed.
		original, err := store.LoadEncryptedFile(r.Encrypted)
		if err != nil {
			return nil, errors.New("invalid original document")
		}
		tree.Branches = original.Branches
	} else {
		return response(r.Encrypted, before)
	}
	out, err := store.EmitEncryptedFile(tree)
	if err != nil {
		return nil, errors.New("cannot serialize encrypted document")
	}
	return response(out, before)
}

func response(encrypted, before []byte) ([]byte, error) {
	if before == nil {
		return encrypted, nil
	}
	return json.Marshal(map[string][]byte{"encrypted": encrypted, "before": before})
}

// Decide on rotation before wrapping any key, even when a batch also adds recipients.
func (r *request) syncRecipients(m *sops.Metadata, c *config.Config, services []keyservice.KeyServiceClient) (bool, error) {
	if c == nil {
		return false, nil
	}
	diffs := common.DiffKeyGroups(m.KeyGroups, c.KeyGroups)
	added := false
	for _, diff := range diffs {
		r.Rotate = r.Rotate || len(diff.Removed) > 0
		added = added || len(diff.Added) > 0
	}
	if r.Rotate || m.ShamirThreshold != c.ShamirThreshold {
		r.Rotate = true
		m.KeyGroups, m.ShamirThreshold = c.KeyGroups, c.ShamirThreshold
		return false, nil
	}
	if !added {
		return false, nil
	}

	// Re-split Shamir shares together. In a single group only wrap new entries.
	target := sops.Metadata{KeyGroups: c.KeyGroups, ShamirThreshold: c.ShamirThreshold}
	if len(diffs) == 1 {
		target.KeyGroups = []sops.KeyGroup{diffs[0].Added}
	}
	if errs := target.UpdateMasterKeysWithKeyServices(m.DataKey, services); len(errs) > 0 {
		return false, errors.New("cannot wrap data key for new recipients")
	}
	if len(diffs) == 1 {
		target.KeyGroups[0] = append(m.KeyGroups[0], target.KeyGroups[0]...)
	}
	m.KeyGroups = target.KeyGroups
	return true, nil
}

func (r request) settings() (*yamlstore.Store, *config.Config, error) {
	if r.Config == "" {
		var settings config.YAMLStoreConfig
		for line := range bytes.Lines(r.Encrypted) {
			n := len(line) - len(bytes.TrimLeft(line, " "))
			if n > 0 && n <= 9 && len(bytes.TrimSpace(line)) > 0 {
				settings.Indent = n
				break
			}
		}
		return yamlstore.NewStore(&settings), nil, nil
	}

	rule, err := config.LoadCreationRuleForFile(r.Config, r.Filename, nil)
	if err != nil || rule == nil || len(rule.KeyGroups) == 0 {
		return nil, nil, errors.New("invalid configuration or no matching rule")
	}
	for _, group := range rule.KeyGroups {
		if len(group) == 0 {
			return nil, nil, errors.New("empty recipient group")
		}
	}
	if rule.ShamirThreshold == 0 && len(rule.KeyGroups) > 1 {
		rule.ShamirThreshold = len(rule.KeyGroups)
	}
	if n := rule.ShamirThreshold; n < 0 || n == 1 || n > len(rule.KeyGroups) {
		return nil, nil, errors.New("invalid key group threshold")
	}
	settings, err := config.LoadStoresConfig(r.Config)
	if err != nil {
		return nil, nil, errors.New("invalid store settings")
	}
	return yamlstore.NewStore(&settings.YAML), rule, nil
}

func newMetadata(c *config.Config) sops.Metadata {
	if c.UnencryptedSuffix == "" && c.EncryptedSuffix == "" && c.EncryptedRegex == "" &&
		c.UnencryptedRegex == "" && c.EncryptedCommentRegex == "" && c.UnencryptedCommentRegex == "" {
		c.UnencryptedSuffix = sops.DefaultUnencryptedSuffix
	}
	return sops.Metadata{
		Version:                 version.Version,
		MACOnlyEncrypted:        c.MACOnlyEncrypted,
		UnencryptedSuffix:       c.UnencryptedSuffix,
		EncryptedSuffix:         c.EncryptedSuffix,
		UnencryptedRegex:        c.UnencryptedRegex,
		EncryptedRegex:          c.EncryptedRegex,
		UnencryptedCommentRegex: c.UnencryptedCommentRegex,
		EncryptedCommentRegex:   c.EncryptedCommentRegex,
	}
}

func (op operation) apply(b sops.TreeBranch) (sops.TreeBranch, error) {
	if len(op.Path) == 0 || op.Path[0] == stores.SopsMetadataKey {
		return nil, errors.New("expected a nonempty path outside sops metadata")
	}
	for _, key := range op.Path {
		if _, ok := key.(string); !ok {
			return nil, errors.New("path keys must be strings")
		}
	}
	if op.Op == "unset" && op.Value == nil && !op.Binary {
		return edit(b, op.Path, nil)
	}
	var value *string
	if op.Op != "set" || json.Unmarshal(op.Value, &value) != nil || value == nil {
		return nil, errors.New("expected set with a string or binary value, or unset without a value")
	}
	if op.Binary {
		data, err := base64.StdEncoding.DecodeString(*value)
		if err != nil {
			return nil, errors.New("invalid base64 value")
		}
		*value = string(data) // SOPS stores YAML !!binary as a raw Go string.
	}
	return edit(b, op.Path, value)
}

// Copy only the mappings on the edited path so we can compare with the original.
// A nil value removes the leaf.
func edit(b sops.TreeBranch, path []any, value *string) (sops.TreeBranch, error) {
	i := slices.IndexFunc(b, func(item sops.TreeItem) bool { return item.Key == path[0] })
	if i < 0 {
		if value != nil {
			b, _ = slices.Clip(b).Set(path, *value)
		}
		return b, nil
	}
	b = slices.Clone(b)
	if len(path) > 1 {
		child, ok := b[i].Value.(sops.TreeBranch)
		if !ok {
			return nil, errors.New("path must descend through mappings")
		}
		var err error
		b[i].Value, err = edit(child, path[1:], value)
		return b, err
	}
	if _, ok := b[i].Value.(string); !ok {
		return nil, errors.New("can only edit string or binary values")
	}
	if value == nil {
		return slices.Delete(b, i, i+1), nil
	}
	b[i].Value = *value
	return b, nil
}
