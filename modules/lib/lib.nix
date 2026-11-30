{ config, lib, ... }:
{
  options.flakeLib = lib.mkOption {
    type = lib.types.lazyAttrsOf lib.types.raw;
    default = { };
    description = "Library functions.";
  };

  config._module.args.flakeLib = config.flakeLib;
}
