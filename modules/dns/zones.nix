{
  lib,
  inputs,
  config,
  self,
  ...
}:
let
  stateFile = "${self}/states/dns-serial.toml";
  states = lib.optionalAttrs (builtins.pathExists stateFile) (fromTOML (builtins.readFile stateFile));
  bindIp = config.ipam.local6.children.services.children.bind.ip;

  zoneType = lib.types.submodule (
    { name, config, ... }:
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
      options.hash = lib.mkOption {
        type = lib.types.str;
        readOnly = true;
        internal = true;
      };
      config = {
        useOrigin = true;
        TTL = 5 * 60; # 5m
        hash = hashZone config;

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
              states.${name}.hash or null == config.hash
            ) "Zone content has changed. Run 'lab state apply' to update the serial.";
            states.${name}.serial;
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

  config.perSystem = { pkgs, ... }: {
    states."dns-serial.toml" = { manifest, ... }: {
      description = "DNS zone serials";
      manifest = lib.mapAttrs (name: zone: { inherit (zone) hash; }) config.zones;
      source = (pkgs.formats.toml { }).generate "dns-serial.toml" (
        lib.mapAttrs (name: zone: {
          inherit (zone) hash;
          serial =
            if states.${name}.hash or null == zone.hash then
              states.${name}.serial
            else
              states.${name}.serial or 2100000000 + 1;
        }) manifest
      );
    };
  };
}
