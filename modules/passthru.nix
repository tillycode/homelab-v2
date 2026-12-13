{ lib, inputs, ... }:
{
  options.flake.passthru = lib.mkOption {
    type = lib.types.attrsOf lib.types.raw;
    default = { };
    description = "Passthru attributes for the flake.";
  };

  # for easy debug
  config.flake.passthru.inputs = inputs;
}
