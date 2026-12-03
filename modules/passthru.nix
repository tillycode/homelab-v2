{ lib, ... }:
{
  options.flake.passthru = lib.mkOption {
    type = lib.types.attrsOf lib.types.raw;
    default = { };
    description = "Passthru attributes for the flake.";
  };
}
