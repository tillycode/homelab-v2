{ config, lib, ... }:
let
  hosts4 = config.ipam.local4.children.hosts.children;
  hosts6 = config.ipam.local6.children.hosts.children;
in
{
  ipam.local4.children.hosts.prefix = 24;
  ipam.local6.children.hosts.prefix = 64;

  ipam.local4.children.hosts.children = lib.mapAttrs (
    name: machine: { }
  ) config.flake.clan.inventory.machines;
  ipam.local6.children.hosts.children = lib.mapAttrs (
    name: machine: { }
  ) config.flake.clan.inventory.machines;

  zones.default.subdomains."nodes.internal".subdomains = lib.mapAttrs (name: machine: {
    AAAA = [
      { address = hosts6.${name}.ip; }
    ];
  }) config.flake.clan.inventory.machines;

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
