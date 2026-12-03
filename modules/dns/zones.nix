{
  lib,
  inputs,
  config,
  ...
}:
{
  options = {
    zones = lib.mkOption {
      type = lib.types.lazyAttrsOf inputs.dns.lib.types.zone;
      default = { };
      description = "DNS zones";
    };
  };

  config.flake.passthru.zones = lib.mapAttrs (name: zone: toString zone) config.zones;
}
