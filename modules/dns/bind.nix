{ config, ... }:
let
  ip = config.ipam.local6.children.services.children.bind.ip;
in
{
  ipam.local6.children.services.children.bind = { };

  zones.default.SOA.nameServer = "ns1";
  zones.default.NS = [ "ns1" ];
  zones.default.subdomains.ns1.AAAA = [
    { address = ip; }
  ];

  # TODO: add service module?
}
