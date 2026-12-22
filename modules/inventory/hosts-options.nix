{
  lib,
  config,
  inputs,
  ...
}:
{
  options.hosts = lib.mkOption {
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
  options.hostTags = lib.mkOption {
    type = lib.types.lazyAttrsOf (lib.types.listOf lib.types.str);
    default = { };
    description = "The groups of hosts in the inventory";
  };
  options.perHostModule = lib.mkOption {
    type = lib.types.lazyAttrsOf lib.types.deferredModule;
    description = "NixOS or Darwin module by host";
  };

  # TODO: remove this as it is against dendritic pattern.
  options.nixosSpecialArgs = lib.mkOption {
    type = lib.types.attrsOf lib.types.raw;
    default = { };
    description = "Special arguments for nixosSystem";
  };

  config.hostTags = {
    all = lib.attrNames config.hosts;
  };
  config.perHostModule = lib.mapAttrs (name: _: {
    networking.hostName = name;
  }) config.hosts;

  config.flake.nixosConfigurations = lib.mapAttrs (
    name: host:
    inputs.nixpkgs.lib.nixosSystem {
      modules = [ config.perHostModule.${name} ];
      specialArgs = config.nixosSpecialArgs;
    }
  ) (lib.filterAttrs (name: host: host.class == "nixos") config.hosts);
}
