{ flake-parts-lib, lib, ... }:
{
  options.perSystem = flake-parts-lib.mkPerSystemOption (
    { pkgs, ... }: {
      options.devshells = lib.mkOption {
        type = lib.types.lazyAttrsOf (
          lib.types.submoduleWith {
            modules = lib.singleton (
              { config, ... }:
              {
                options.python = {
                  packages = lib.mkOption {
                    type = with lib.types; functionTo (listOf package);
                    default = _: [ ];
                    description = ''
                      Python packages to include in the development environment.
                    '';
                  };

                  result = lib.mkOption {
                    type = lib.types.package;
                    readOnly = true;
                    internal = true;
                    description = "The resulting Python environment.";
                  };

                };

                config = {
                  python.result = pkgs.python3.withPackages config.python.packages;

                  devshell.packages = [ config.python.result ];

                  # To make IDEs aware of the packages.
                  files.".venv".source = config.python.result;
                };
              }
            );
          }
        );
      };
    }
  );
}
