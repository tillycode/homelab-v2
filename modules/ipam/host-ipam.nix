{
  config,
  flakeLib,
  lib,
  ...
}:
let
  inherit (config.flake.clan.inventory) machines;
  hosts4 = config.ipam.local4.children.hosts.children;
  hosts6 = config.ipam.local6.children.hosts.children;
  hostSubdomain = "nodes.internal";
in
{
  ipam.local4.children.hosts.prefix = 24;
  ipam.local6.children.hosts.prefix = 64;

  ipam.local4.children.hosts.children = lib.mapAttrs (name: machine: { }) machines;
  ipam.local6.children.hosts.children = lib.mapAttrs (name: machine: { }) machines;

  zones.default.subdomains.${hostSubdomain}.subdomains = lib.mapAttrs (name: machine: {
    AAAA = [
      { address = hosts6.${name}.ip; }
    ];
  }) machines;

  zones.local6Reverse = lib.mkMerge (
    lib.mapAttrsToList (
      name: machine:
      flakeLib.dns.mkLocal6Ptr hosts6.${name}.ip "${name}.${hostSubdomain}.${config.zones.default.origin}"
    ) machines
  );

  nixosSuites.base = { config, ... }: {
    options = {
      networking.ipv4Address = lib.mkOption {
        type = lib.types.str;
        readOnly = true;
        description = "Node local IPv4 address";
      };
      networking.ipv6Address = lib.mkOption {
        type = lib.types.str;
        readOnly = true;
        description = "Node local IPv6 address";
      };
    };

    config = {
      networking.ipv4Address = hosts4.${config.system.name}.ip;
      networking.ipv6Address = hosts6.${config.system.name}.ip;

      systemd.network.networks."40-loopback" = {
        name = "lo";
        address = [
          "${config.networking.ipv4Address}/32"
          "${config.networking.ipv6Address}/128"
        ];
      };
    };
  };
}
