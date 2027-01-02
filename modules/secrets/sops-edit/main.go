package main

import (
	"bytes"
	"errors"
	"fmt"
	"io"
	"os"

	"github.com/getsops/sops/v3"
	"github.com/getsops/sops/v3/aes"
	"github.com/getsops/sops/v3/age"
	"github.com/getsops/sops/v3/cmd/sops/common"
	"github.com/getsops/sops/v3/config"
	"github.com/getsops/sops/v3/keyservice"
	yamlstore "github.com/getsops/sops/v3/stores/yaml"
	"github.com/getsops/sops/v3/version"
	"go.yaml.in/yaml/v3"
)

type configuration struct {
	New           bool `yaml:"new"`
	ShowPlaintext bool `yaml:"show_plaintext"`
	DecryptOnly   bool `yaml:"decrypt_only"`

	Rotate       bool        `yaml:"rotate"`
	Operations   []operation `yaml:"operations"`
	CreationRule *struct {
		KeyGroups       []keyGroup `yaml:"key_groups"`
		ShamirThreshold int        `yaml:"shamir_threshold"`
	} `yaml:"creation_rule"`
}

type operation struct {
	Op    string    `yaml:"op"` // "set" or "unset"
	Path  []any     `yaml:"path"`
	Value yaml.Node `yaml:"value"`
}

func (op operation) sopsValue(store *yamlstore.Store) (any, error) {
	if op.Value.IsZero() {
		return nil, errors.New("set requires a value")
	}
	if op.Value.Kind == yaml.ScalarNode {
		var value any
		err := op.Value.Decode(&value)
		return value, err
	}
	data, err := yaml.Marshal(map[string]yaml.Node{"value": op.Value})
	if err != nil {
		return nil, err
	}
	branches, err := store.LoadPlainFile(data)
	if err != nil {
		return nil, err
	}
	return branches[0].Truncate([]any{"value"})
}

type keyGroup struct {
	Age []string `yaml:"age"`
}

func main() {
	out, err := run(os.Stdin, []keyservice.KeyServiceClient{keyservice.NewLocalClient()})
	if err == nil {
		_, err = os.Stdout.Write(out)
	}
	if err != nil {
		fmt.Fprintln(os.Stderr, "sops-edit:", err)
		os.Exit(1)
	}
}

func run(in io.Reader, keyServices []keyservice.KeyServiceClient) ([]byte, error) {
	inBytes, err := io.ReadAll(in)
	if err != nil {
		return nil, err
	}
	// assume the first doc starts without newlines or doesn't have a start marker
	rawConfig, encrypted, found := bytes.Cut(inBytes, []byte("\n---\n"))
	if !found {
		rawConfig, encrypted = inBytes, nil
	}
	var c configuration
	d := yaml.NewDecoder(bytes.NewReader(rawConfig))
	d.KnownFields(true)
	if err = d.Decode(&c); err != nil {
		return nil, fmt.Errorf("failed to decode the config: %w", err)
	}
	if d.Decode(new(any)) != io.EOF {
		return nil, errors.New("found multiple YAML document before the explicit YAML document end marker")
	}

	cipher := aes.NewCipher()
	store := yamlstore.NewStore(&config.YAMLStoreConfig{Indent: 2})
	var tree sops.Tree
	if c.New {
		if c.CreationRule == nil {
			return nil, errors.New("creation requires a creation rule")
		}
		tree.Branches = sops.TreeBranches{{}}
		tree.Metadata.Version = version.Version
		tree.Metadata.UnencryptedSuffix = sops.DefaultUnencryptedSuffix
		c.Rotate = true
	} else {
		if tree, err = store.LoadEncryptedFile(encrypted); err != nil {
			return nil, fmt.Errorf("failed to load the encrypted YAML document: %w", err)
		}
		if len(tree.Branches) != 1 {
			return nil, errors.New("expected exactly one encrypted YAML document")
		}
		if _, err = common.DecryptTree(common.DecryptTreeOpts{
			Tree:            &tree,
			KeyServices:     keyServices,
			DecryptionOrder: sops.DefaultDecryptionOrder,
			Cipher:          cipher,
		}); err != nil {
			return nil, fmt.Errorf("failed to decrypt the YAML document: %w", err)
		}
	}

	var plaintext []byte
	if c.DecryptOnly || c.ShowPlaintext {
		if plaintext, err = store.EmitPlainFile(tree.Branches); err != nil {
			return nil, fmt.Errorf("failed to emit the plaintext YAML document: %w", err)
		}
		if c.DecryptOnly {
			return plaintext, nil
		}
	}

	changed := false
	for _, op := range c.Operations {
		switch op.Op {
		case "set":
			value, err := op.sopsValue(store)
			if err != nil {
				return nil, fmt.Errorf("invalid set value at %v: %w", op.Path, err)
			}
			var modified bool
			tree.Branches[0], modified = tree.Branches[0].Set(op.Path, value)
			changed = changed || modified
		case "unset":
			tree.Branches[0], err = tree.Branches[0].Unset(op.Path)
			if err != nil {
				return nil, fmt.Errorf("failed to unset path %v: %w", op.Path, err)
			}
			changed = true
		default:
			return nil, fmt.Errorf("unknown operation %q", op.Op)
		}
	}

	if c.CreationRule != nil {
		keyGroups := make([]sops.KeyGroup, 0, len(c.CreationRule.KeyGroups))
		for _, kg := range c.CreationRule.KeyGroups {
			masterKeys := make(sops.KeyGroup, 0, len(kg.Age))
			for _, r := range kg.Age {
				masterKey, err := age.MasterKeyFromRecipient(r)
				if err != nil {
					return nil, fmt.Errorf("failed to create an age master key for %q: %w", r, err)
				}
				masterKeys = append(masterKeys, masterKey)
			}
			if len(masterKeys) == 0 {
				return nil, errors.New("creation rule must have at least one recipient in each key group")
			}
			keyGroups = append(keyGroups, masterKeys)
		}
		if len(keyGroups) == 0 {
			return nil, errors.New("creation rule must have at least one key group")
		}
		shamirThreshold := c.CreationRule.ShamirThreshold
		if shamirThreshold == 0 && len(keyGroups) > 1 {
			shamirThreshold = len(keyGroups)
		}
		if n := shamirThreshold; n < 0 || n == 1 || n > len(keyGroups) {
			return nil, errors.New("invalid key group threshold")
		}

		diffs := common.DiffKeyGroups(tree.Metadata.KeyGroups, keyGroups)
		keyAdded := false
		for _, diff := range diffs {
			c.Rotate = c.Rotate || len(diff.Removed) > 0
			keyAdded = keyAdded || len(diff.Added) > 0
		}
		if c.Rotate || tree.Metadata.ShamirThreshold != shamirThreshold {
			c.Rotate = true
			tree.Metadata.KeyGroups = keyGroups
			tree.Metadata.ShamirThreshold = shamirThreshold
		} else if keyAdded {
			target := sops.Metadata{KeyGroups: keyGroups, ShamirThreshold: shamirThreshold}
			if len(diffs) == 1 {
				target.KeyGroups = []sops.KeyGroup{diffs[0].Added}
			}
			if errs := target.UpdateMasterKeysWithKeyServices(tree.Metadata.DataKey, keyServices); len(errs) > 0 {
				return nil, fmt.Errorf("cannot wrap data key for new recipients")
			}
			if len(diffs) == 1 {
				target.KeyGroups[0] = append(tree.Metadata.KeyGroups[0], target.KeyGroups[0]...)
			}
			tree.Metadata.KeyGroups = target.KeyGroups
			changed = true
		}
	}

	if c.Rotate {
		if _, errs := tree.GenerateDataKeyWithKeyServices(keyServices); len(errs) > 0 {
			return nil, fmt.Errorf("failed to generate new data key: %w", errors.Join(errs...))
		}
		cipher = aes.NewCipher()
		changed = true
	}

	var output []byte
	if !changed {
		output = encrypted
	} else {
		if err = common.EncryptTree(common.EncryptTreeOpts{
			Tree:    &tree,
			Cipher:  cipher,
			DataKey: tree.Metadata.DataKey,
		}); err != nil {
			return nil, fmt.Errorf("failed to encrypt the YAML document: %w", err)
		}
		if output, err = store.EmitEncryptedFile(tree); err != nil {
			return nil, fmt.Errorf("failed to serialize the encrypted YAML document: %w", err)
		}
	}

	if c.ShowPlaintext {
		return bytes.Join([][]byte{[]byte("---\n"), plaintext, []byte("---\n"), output}, nil), nil
	}
	return output, nil
}
