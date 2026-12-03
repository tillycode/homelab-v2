{ config, flakeLib, ... }:
let
  ip = config.ipam.local6.children.services.children.bind.ip;
in
{
  ipam.local6.children.services.children.bind = { };
  zones.local6Reverse = flakeLib.dns.mkLocal6Ptr ip "ns1.${config.zones.default.origin}";

  # TODO: add service module?
}
