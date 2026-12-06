{
  config,
  lib,
  self,
  ...
}:
let
  stateFile = "${self}/states/state-versions.toml";
  states = lib.optionalAttrs (builtins.pathExists stateFile) (fromTOML (builtins.readFile stateFile));
in
{
  options.stateVersions = lib.mkOption {
    type = lib.types.attrsOf (
      lib.types.submodule (
        { name, ... }:
        let
          kind = name;
        in
        {
          options = {
            defaultStateVersion = lib.mkOption {
              type = lib.types.str;
              description = "The state version for new entry";
            };
            entries = lib.mkOption {
              type = lib.types.attrsOf (
                lib.types.submodule (
                  { name, ... }: {
                    options.value = lib.mkOption {
                      type = lib.types.str;
                      readOnly = true;
                      description = "The state version for this entry";
                    };

                    config.value =
                      states.${kind}.${name}.value
                        or (throw "Missing state version for ${kind}/${name}. Run 'lab state apply' to update the state version.");
                  }
                )
              );
              default = { };
              description = "The state version entries";
            };
          };
        }
      )
    );
    default = { };
    description = "State versions";
  };

  config.perSystem = { pkgs, ... }: {
    states."state-versions.toml" = { manifest, ... }: {
      description = "Configured IP pools";
      manifest = builtins.mapAttrs (name: kind: {
        inherit (kind) defaultStateVersion;
        entries = builtins.attrNames kind.entries;
      }) config.stateVersions;
      source = (pkgs.formats.toml { }).generate "state-versions.toml" (
        builtins.mapAttrs (
          kindName: kind:
          lib.genAttrs kind.entries (name: {
            value = states.${kindName}.${name}.value or kind.defaultStateVersion;
          })
        ) manifest
      );
    };
  };
}
