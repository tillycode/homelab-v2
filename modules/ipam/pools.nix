{
  ipam.local4.cidrs = [
    "10.112.8.0/24"
  ];
  ipam.local6.cidrs = [
    "fdfe:3c59:ba97::/48"
  ];

  ipam.local6.children.services.prefix = 64;
}
