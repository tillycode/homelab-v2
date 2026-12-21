{
  inputs,
  config,
  flakeLib,
  ...
}:
let
  inherit (config.ipam.local6.children.services.children.minecraft) ip;
  domain = "mc.${config.zones.default.origin}";
  mapDomain = "map.${config.zones.default.origin}";
in
{
  nixpkgs.overlays = [ inputs.nix-minecraft.overlay ];
  nixpkgs.allowUnfreePackages = [ "minecraft-server" ];

  ipam.local6.children.services.children.minecraft = { };
  zones.default.subdomains."mc".AAAA = [ ip ];
  zones.default.subdomains."map".CNAME = [ "hgh0.nodes.szp.io." ];
  zones.local6Reverse = flakeLib.dns.mkLocal6Ptr ip domain;

  services.minecraft = {
    imports = [ config.serviceModules.minecraft ];
    inherit ip domain mapDomain;
    roles.default.hosts = [ "desktop" ];
    roles.gateway.hosts = [ "router" ];
    roles.map-gateway.hosts = [ "hgh0" ];
  };
}
