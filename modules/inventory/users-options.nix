{ lib, config, ... }:
let
  flakeConfig = config;
in
{
  options.users = lib.mkOption {
    type = lib.types.lazyAttrsOf (
      lib.types.submodule (
        { config, ... }: {
          options.hosts = lib.mkOption {
            type = lib.types.listOf lib.types.str;
            default = [ ];
            apply =
              hosts:
              lib.uniqueStrings (hosts ++ lib.concatMap (tag: flakeConfig.hostTags.${tag}) config.hostTags);
            description = "The hosts to deploy the user on";
          };
          options.hostTags = lib.mkOption {
            type = lib.types.listOf lib.types.str;
            default = [ ];
            description = "The Groups of the hosts to deploy the user on";
          };
        }
      )
    );
    default = { };
    description = "The users in the inventory";
  };
  options.userTags = lib.mkOption {
    type = lib.types.lazyAttrsOf (lib.types.listOf lib.types.str);
    default = { };
    description = "The groups of users in the inventory";
  };
  options.perUserModule = lib.mkOption {
    type = lib.types.lazyAttrsOf (
      lib.types.submodule (
        { name, config, ... }: {
          options = {
            nixos = lib.mkOption {
              type = lib.types.deferredModule;
              default = { };
              description = "NixOS module by user";
            };
            darwin = lib.mkOption {
              type = lib.types.deferredModule;
              default = { };
              description = "Darwin module by user";
            };
            home = lib.mkOption {
              type = lib.types.deferredModule;
              default = { };
              description = "Home Manager module by user";
            };
          };

          config.nixos.home-manager.users.${name} = config.home;
          config.darwin.home-manager.users.${name} = config.home;
        }
      )
    );
    description = "Nix modules by user";
  };

  config.userTags = {
    all = lib.attrNames config.users;
  };
  config.perUserModule = lib.mapAttrs (_: _: { }) config.users;
  config.perHostModule = lib.zipAttrsWith (_: values: { imports = values; }) (
    lib.mapAttrsToList (
      userName: user:
      lib.genAttrs user.hosts (
        hostName: config.perUserModule.${userName}.${config.hosts.${hostName}.class}
      )
    ) config.users
  );
}
