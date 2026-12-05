{
  ipam.local4 = {
    type = "ipv4";
    pools = [
      "10.112.8.0/24"
    ];
  };

  ipam.local6 = {
    type = "ipv6";
    pools = [
      "fdfe:3c59:ba97::/48"
    ];
  };

  ipam.local6.children.services.prefix = 64;
}
