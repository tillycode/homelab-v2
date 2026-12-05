{
  config,
  inputs,
  lib,
  ...
}:
let
  cidr = (builtins.head config.ipam.local6.pools).cidr;
  parts = lib.splitString "/" cidr;
  prefixLength = lib.toInt (lib.last parts);

  reverseName = ip: inputs.dns.lib.mkIPv6ReverseRecord (lib.network.ipv6.fromString ip).address;
  local6ReverseOrigin =
    assert lib.assertMsg (
      lib.mod prefixLength 4 == 0
    ) "local6 reverse DNS requires a nibble-aligned IPv6 CIDR, got ${cidr}";
    lib.pipe (reverseName (builtins.head parts)) [
      (lib.splitString ".")
      (lib.drop (builtins.div (128 - prefixLength) 4))
      (lib.concatStringsSep ".")
    ];
in
{
  zones.default.origin = "szp15.com";
  zones.local6Reverse.origin = local6ReverseOrigin;

  flakeLib.dns.mkLocal6Ptr =
    ip: target:
    let
      name = reverseName ip;
      record.PTR = [ "${lib.removeSuffix "." target}." ];
    in
    if name == local6ReverseOrigin then
      record
    else
      assert lib.assertMsg (lib.hasSuffix ".${local6ReverseOrigin}" name)
        "PTR address ${ip} is outside local6 (${cidr})";
      {
        subdomains.${lib.removeSuffix ".${local6ReverseOrigin}" name} = record;
      };
}
