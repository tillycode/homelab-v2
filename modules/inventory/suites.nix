{ config, lib, ... }:
{
  perHostModule = lib.mapAttrs (name: host: config.nixosSuites.base) (
    lib.filterAttrs (name: host: host.class == "nixos") config.inventory.hosts
  );
}
