{
  lib,
  flake-parts-lib,
  config,
  ...
}:
let
  inherit (lib) types mkOption;
  keyType = types.attrTag {
    age = mkOption {
      description = "Age key";
      type = types.submodule {
        options.recipient = mkOption {
          description = "Age recipient";
          type = types.str;
        };
      };
    };
  };
  secretType = types.submodule {
    options.prompt = {
      multiline = mkOption {
        description = "Whether to prompt for multiline input";
        type = types.bool;
        default = false;
      };
    };
    options.generate = mkOption {
      description = ''
        Program to generate the secret.

        On success, the program should print the result to stdout and exit with 0.
        On failure, the program should exit with a non-zero exit code.
      '';
      type = types.nullOr (
        types.submodule {
          options.command = mkOption {
            description = "Command arguments to be executed";
            type = types.listOf types.str;
          };
        }
      );
      default = null;
    };
    options.compute = mkOption {
      description = ''
        Compute secret value based on other secret.

        The computation must be deterministic.
        The input secret will be decrypted and passed to the command's stdin.
        On success, the program should print the result to stdout and exit with 0.
        On failure, the program should exit with a non-zero exit code.
      '';
      type = types.nullOr (
        types.submodule {
          options = {
            input = mkOption {
              description = "The input secret attribute name for the computation";
            };
            command = mkOption {
              description = "Command arguments to be executed";
              type = types.listOf types.str;
            };
            version = mkOption {
              description = ''
                Version of the computation command.

                This is used to determine whether the computed secret is outdated.
                If `version = null`, whenever the command changes, the secret is marked as outdated.
                If `version` is string, it replaces the 1st element of the command
                when determining whether the command changes.
              '';
              type = types.nullOr types.str;
            };
          };
        }
      );
      default = null;
    };
  };
  hostType = types.submodule {
    options.keys = mkOption {
      description = ''
        Public keys of the hosts.

        Anyone of the keys can decrypt the secret file.
      '';
      type = types.listOf keyType;
      default = [ ];
    };
    options.secrets = mkOption {
      description = ''
        Secrets for the host.

        The key is the desired nested attribute path of the secret in the host secret file.
        The value is the secret attribute name.
      '';
      type = types.coercedTo (types.listOf types.str) (list: lib.genAttrs list lib.id) (
        types.attrsOf types.str
      );
      default = { };
    };
  };

  encodeKey =
    key:
    let
      tag = lib.head (lib.attrNames key);
    in
    key.${tag} // { type = tag; };
  flakeConfig = config;
in
{
  options.perSystem = flake-parts-lib.mkPerSystemOption (
    { pkgs, config, ... }: {
      options.secrets = {
        keys = mkOption {
          description = ''
            Public keys of the secrets.

            Anyone of the keys can decrypt the secret file.
          '';
          type = types.listOf keyType;
          default = [ ];
        };
        secrets = mkOption {
          description = "Secrets";
          type = types.lazyAttrsOf secretType;
          default = { };
        };
        hosts = mkOption {
          description = "Hosts";
          type = types.lazyAttrsOf hostType;
          default = { };
        };
      };

      config.packages.secret-manifest = (pkgs.formats.json { }).generate "secret-manifest.json" (
        config.secrets
        // {
          keys = map encodeKey config.secrets.keys;
          hosts = lib.mapAttrs (_: host: host // { keys = map encodeKey host.keys; }) config.secrets.hosts;
          path = lib.makeBinPath [
            pkgs.sops-edit
            pkgs.age
            pkgs.age-plugin-yubikey
          ];
        }
      );

      config.secrets.hosts = lib.mapAttrs (name: _: {
        secrets = lib.attrNames flakeConfig.flake.nixosConfigurations.${name}.config.sops.secrets;
      }) flakeConfig.hosts;
    }
  );
}
