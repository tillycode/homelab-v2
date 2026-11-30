{ flake-parts-lib, lib, ... }:
let
  mkFileScript = files: ''
    link_file() {
        local target="$1"
        local source="$2"
        local current_source
        current_source=$(readlink "$target")
        if [[ $? -eq 0 && "$current_source" == "$source" ]]; then
            return
        fi
        mkdir -p "$(dirname "$target")"
        ln -sf "$source" "$target"
        echo -e "\e[32mlink $target updated\e[0m"
    }
    ${lib.concatMapStrings (
      f:
      "link_file ${
        lib.escapeShellArgs [
          f.target
          f.source
        ]
      }\n"
    ) files}
    unset -f link_file
  '';
in
{
  options.perSystem = flake-parts-lib.mkPerSystemOption {
    options.devshells = lib.mkOption {
      type = lib.types.lazyAttrsOf (
        lib.types.submoduleWith {
          modules = lib.singleton (
            { config, ... }:
            let
              files = lib.attrValues config.files;
              interactiveFiles = lib.filter (x: x.interactive) files;
              nonInteractiveFiles = lib.filter (x: !x.interactive) files;
            in
            {
              options.files = lib.mkOption {
                type = lib.types.attrsOf (
                  lib.types.submodule (
                    { name, ... }: {
                      options = {
                        target = lib.mkOption {
                          type = lib.types.str;
                          default = name;
                          description = "Path to the target file relative to base path";
                        };
                        source = lib.mkOption {
                          type = lib.types.path;
                          description = "Path of the source file or directory.";
                        };
                        interactive = lib.mkOption {
                          type = lib.types.bool;
                          default = true;
                          description = "Whether the file should be linked in interactive shells.";
                        };
                      };
                    }
                  )
                );
                default = { };
                description = "Files to link into the repository";
              };
              config.devshell.startup.files.text = mkFileScript nonInteractiveFiles;
              config.devshell.interactive.files.text = mkFileScript interactiveFiles;
            }
          );
        }
      );
    };
  };
}
