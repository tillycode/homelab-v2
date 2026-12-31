{
  lib,
  flake-parts-lib,
  flakeLib,
  self,
  ...
}:
{
  options.perSystem = flake-parts-lib.mkPerSystemOption (
    { pkgs, config, ... }: {
      options.states = lib.mkOption {
        type = lib.types.lazyAttrsOf (
          lib.types.submodule (
            {
              config,
              name,
              manifest,
              ...
            }:
            {
              options = {
                description = lib.mkOption {
                  type = lib.types.str;
                  default = name;
                  description = "State file description";
                };
                manifest = lib.mkOption {
                  type = lib.types.raw;
                  default = null;
                  description = ''
                    Input to the state file.

                    If deep evaluation to this value throws,
                    the state file generation is disabled for this pass.
                  '';
                };
                disabled = lib.mkOption {
                  type = lib.types.bool;
                  readOnly = true;
                  description = "Whether evaluating the manifest threw an error or failed an assertion.";
                };
                source = lib.mkOption {
                  type = lib.types.package;
                  description = "State file source";
                };
              };
              config._module.args = {
                manifest = config.manifest;
              };
              config.disabled = !(builtins.tryEval (builtins.deepSeq manifest manifest)).success;
            }
          )
        );
        default = { };
        description = "State files";
      };

      config.packages.state-manifest = pkgs.linkFarm "state-manifest" (
        (lib.mapAttrs' (name: state: lib.nameValuePair "states/${name}" state.source) (
          lib.filterAttrs (_: state: !state.disabled) config.states
        ))
        // {
          "meta.json" = (pkgs.formats.json { }).generate "meta.json" (
            lib.mapAttrs (name: state: {
              inherit (state) description disabled;
            }) config.states
          );
        }
      );

      config.checks.state =
        pkgs.runCommandLocal "check-state"
          {
            nativeBuildInputs = [
              (pkgs.python3.withPackages (ps: [
                ps.click
                ps.pydantic
                ps.colorama
              ]))
            ];
          }
          ''
            python ${toString ./lab_cli_state/reconcile.py} --root ${self} --drv-output ${config.packages.state-manifest}
            touch $out
          '';
    }
  );

  config.perSystem = {
    mkdocs.nav.dev.children.state = {
      source = ./README.md;
      order = 30;
    };

    devshell.python.packages = ps: [
      (ps.callPackage (
        {
          mkPythonEditablePackage,
          lab-cli,
          click,
          pydantic,
          colorama,
        }:
        mkPythonEditablePackage {
          pname = "lab-cli-state";
          version = "0.1.0";
          root = "$PRJ_ROOT/${flakeLib.path.relativeToProjectRoot ./.}";
          dependencies = [
            lab-cli
            click
            pydantic
            colorama
          ];
          entry-points."lab_cli.plugins" = {
            lab-cli-state = "lab_cli_state";
          };
        }
      ) { })
    ];
  };
}
