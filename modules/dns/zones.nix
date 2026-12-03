{
  lib,
  inputs,
  config,
  self,
  ...
}:
let
  stateFile = "${self}/state/dns-serial.json";
  serials = lib.optionalAttrs (builtins.pathExists stateFile) (
    builtins.fromJSON (builtins.readFile stateFile)
  );
  bindIp = config.ipam.local6.children.services.children.bind.ip;

  zoneType = lib.types.submodule (
    { name, config, ... }:
    let
      state = serials.${name} or { };
    in
    {
      imports = inputs.dns.lib.types.zone.getSubModules;

      options.origin = lib.mkOption {
        type = inputs.dns.lib.types.domain-name;
        default = name;
        description = "DNS origin of the zone, without the trailing dot.";
      };
      options.__toString = lib.mkOption {
        apply = _: (inputs.dns.lib.evalZone config.origin { }).__toString;
      };
      config = {
        useOrigin = true;
        TTL = 5 * 60; # 5m

        SOA = {
          nameServer = "ns1";
          adminEmail = "me@szp.io";
          refresh = 10000; # 2h46m40s
          retry = 40 * 60; # 40m
          expire = 7 * 24 * 60 * 60; # 1w
          # note the effective TTL of negative caching is
          #   min(minimum, SOA's TTL)
          minimum = 5 * 60; # 5m
          ttl = 60 * 60; # 1h
          serial =
            assert lib.assertMsg (
              state ? "serial" && state.hash or "" == hashZone config
            ) "Zone content has changed. Run 'lab dns serial' to update the serial.";
            state.serial;
        };

        NS = [ "ns1" ];
        subdomains.ns1.AAAA = [ { address = bindIp; } ];
      };
    }
  );
  hashZone =
    zone:
    builtins.hashString "sha256" (
      toString (
        zone
        // {
          SOA = zone.SOA // {
            serial = 0;
          };
        }
      )
    );
in
{
  options = {
    zones = lib.mkOption {
      type = lib.types.lazyAttrsOf zoneType;
      default = { };
      description = "DNS zones";
    };
  };

  config.flake.passthru.zones = lib.mapAttrs (name: zone: {
    hash = hashZone zone;
  }) config.zones;
}
