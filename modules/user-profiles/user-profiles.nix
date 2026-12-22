{ lib, config, ... }:
let
  flakeConfig = config;
in
{
  options.userModules = lib.mkOption {
    type = lib.types.lazyAttrsOf lib.types.raw;
    description = "Registry of user profiles";
    default = { };
  };

  options.userProfiles = lib.mkOption {
    type = lib.types.lazyAttrsOf (
      lib.types.submoduleWith {
        class = "userProfile";
        modules = [
          lib.genericModules.assertions
          (
            { config, name, ... }:
            let
              unknownUser = lib.findFirst (user: !flakeConfig.users ? ${user}) null config.users;
            in
            {
              options = {
                users = lib.mkOption {
                  type = lib.types.listOf lib.types.str;
                  default = [ ];
                  apply =
                    users:
                    lib.uniqueStrings (users ++ lib.concatMap (tag: flakeConfig.userTags.${tag}) config.userTags);
                  description = "The users to deploy the profile on";
                };
                userTags = lib.mkOption {
                  type = lib.types.listOf lib.types.str;
                  default = [ ];
                  description = "The tags of the users to deploy the profile on";
                };
                nixosModule = lib.mkOption {
                  type = lib.types.raw;
                  default = null;
                  description = "The nixos module to deploy on each host of the users";
                };
                darwinModule = lib.mkOption {
                  type = lib.types.raw;
                  default = null;
                  description = "The darwin module to deploy on each host of the users";
                };
                homeModule = lib.mkOption {
                  type = lib.types.raw;
                  default = null;
                  description = "The home-manager module to deploy on each host of the users";
                };
              };
              config.assertions = [
                {
                  assertion = unknownUser == null;
                  message = "Unknown user ${unknownUser} in userProfiles.${name}";
                }
                {
                  assertion = (config.nixosModule != null) == (config.darwinModule != null);
                  message = "Either both nixosModule and darwinModule must be set or neither";
                }
              ];
            }
          )
        ];
      }
    );
    description = "User profiles";
    default = { };
  };

  config.perUserModule = lib.zipAttrsWith (_: lib.zipAttrsWith (_: values: { imports = values; })) (
    lib.mapAttrsToList (
      _: userProfile:
      lib.asserts.checkAssertWarn userProfile.assertions userProfile.warnings (
        lib.genAttrs userProfile.users (
          userName:
          lib.optionalAttrs (userProfile.nixosModule != null) {
            nixos = userProfile.nixosModule;
          }
          // lib.optionalAttrs (userProfile.darwinModule != null) {
            darwin = userProfile.darwinModule;
          }
          // lib.optionalAttrs (userProfile.homeModule != null) {
            home = userProfile.homeModule;
          }
        )
      )
    ) config.userProfiles
  );
}
