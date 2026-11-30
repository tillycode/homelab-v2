{
  inputs,
  flake-parts-lib,
  lib,
  ...
}:
{
  imports = [
    inputs.devshell.flakeModule
  ];
  options.perSystem = flake-parts-lib.mkPerSystemOption (
    { config, ... }: {
      options.devshell = lib.mkOption {
        type = lib.types.deferredModule;
        default = { };
        description = [
          "Default devshell configuration"
        ];
      };

      config.devshells.default = config.devshell;
    }
  );
}
