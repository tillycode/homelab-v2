{ config, lib, ... }:
{
  config = lib.mkMerge [
    {
      perHostModule = lib.mapAttrs (name: host: config.nixosSuites.base) (
        lib.filterAttrs (name: host: host.class == "nixos") config.inventory.hosts
      );
    }
    {
      perHostModule = lib.genAttrs config.inventory.tags.desktop (name: config.nixosSuites.desktop);
    }
  ];
}
