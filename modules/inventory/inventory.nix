{
  lib,
  config,
  inputs,
  ...
}:
{
  options.inventory = {
    hosts = lib.mkOption {
      type = lib.types.lazyAttrsOf (
        lib.types.submodule {
          options = {
            class = lib.mkOption {
              type = lib.types.enum [
                "nixos"
                "darwin"
              ];
              default = "nixos";
              description = "The class of the host";
            };
          };
        }
      );
      default = { };
      description = "The hosts in the inventory";
    };
    tags = lib.mkOption {
      type = lib.types.lazyAttrsOf (lib.types.listOf lib.types.str);
      default = { };
      description = "Group of hosts in the inventory";
    };
  };

  options.perHostModule = lib.mkOption {
    type = lib.types.lazyAttrsOf lib.types.deferredModule;
    description = "Deploy module by host";
  };

  # TODO: remove this as it is against dendritic pattern.
  options.nixosSpecialArgs = lib.mkOption {
    type = lib.types.attrsOf lib.types.raw;
    default = { };
    description = "Special arguments for nixosSystem";
  };

  config.inventory.tags = {
    all = lib.attrNames config.inventory.hosts;
    nixos = lib.attrNames (lib.filterAttrs (name: host: host.class == "nixos") config.inventory.hosts);
  };

  config.perHostModule = lib.mapAttrs (name: host: {
    networking.hostName = lib.mkDefault name;
  }) config.inventory.hosts;

  config.flake.nixosConfigurations = lib.mapAttrs (
    name: host:
    inputs.nixpkgs.lib.nixosSystem {
      modules = [ config.perHostModule.${name} ];
      specialArgs = config.nixosSpecialArgs;
    }
  ) (lib.filterAttrs (name: host: host.class == "nixos") config.inventory.hosts);
}
