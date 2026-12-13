{ lib, config, ... }:
let
  hosts = lib.attrNames config.inventory.hosts;
  flakeConfig = config;
in
{
  options.serviceModules = lib.mkOption {
    type = lib.types.lazyAttrsOf lib.types.raw;
    description = "Registry of services";
    default = { };

    apply = lib.mapAttrs (
      name: module: {
        imports = [ module ];
        config.name = name;
      }
    );
  };

  options.services = lib.mkOption {
    type = lib.types.lazyAttrsOf (
      lib.types.submoduleWith {
        class = "distService";
        modules = [
          lib.genericModules.assertions
          (
            { name, config, ... }:
            let
              unknownHost = lib.findFirst (x: x != null) null (
                lib.mapAttrsToList (
                  name: role:
                  lib.mapNullable (host: {
                    role = name;
                    inherit host;
                  }) (lib.findFirst (host: !builtins.elem host hosts) null role.hosts)
                ) config.roles
              );
              numInstances = lib.count (x: x.name == config.name) (lib.attrValues flakeConfig.services);
            in
            {
              options.name = lib.mkOption {
                type = lib.types.str;
                default = name;
                description = "The name of the service";
              };
              options.maxInstances = lib.mkOption {
                type = lib.types.nullOr lib.types.ints.positive;
                default = null;
                description = "The maximum number of instances of the service to deploy";
              };

              options.roles = lib.mkOption {
                type = lib.types.lazyAttrsOf (
                  lib.types.submodule (
                    { config, ... }: {
                      options = {
                        hosts = lib.mkOption {
                          type = lib.types.listOf lib.types.str;
                          default = [ ];
                          apply =
                            hosts:
                            lib.uniqueStrings (hosts ++ lib.concatMap (tag: flakeConfig.inventory.tags.${tag}) config.tags);
                          description = "The hosts to deploy the service on";
                        };
                        tags = lib.mkOption {
                          type = lib.types.listOf lib.types.str;
                          default = [ ];
                          description = "The tags of the hosts to deploy the service on";
                        };
                        nixosModule = lib.mkOption {
                          type = lib.types.raw;
                          description = "The nixos module to deploy on the hosts";
                        };
                        darwinModule = lib.mkOption {
                          type = lib.types.raw;
                          description = "The darwin module to deploy on the hosts";
                        };
                      };
                    }
                  )
                );
                default = { };
                description = "The roles of the service";
              };

              config.assertions = [
                {
                  assertion = unknownHost == null;
                  message = "Unknown host ${unknownHost.host} in services.${name}.roles.${unknownHost.role}.hosts";
                }
                {
                  assertion = config.maxInstances != null -> numInstances <= config.maxInstances;
                  message = "Too many instances of service ${config.name} (max=${toString config.maxInstances} count=${toString numInstances})";
                }
              ];
            }
          )
        ];
      }
    );
    description = "Services";
    default = { };
  };

  config.perHostModule = lib.zipAttrsWith (name: values: { imports = values; }) (
    lib.mapAttrsToList (
      serviceName: service:
      lib.asserts.checkAssertWarn service.assertions service.warnings (
        lib.zipAttrsWith (hostName: values: { imports = values; }) (
          lib.mapAttrsToList (
            roleName: role:
            lib.genAttrs role.hosts (
              hostName:
              let
                host = config.inventory.hosts.${hostName};
                inherit (host) class;
              in
              if class == "nixos" then
                role.nixosModule
              else if class == "darwin" then
                role.darwinModule
              else
                throw "Unknown class ${class}"
            )
          ) service.roles
        )
      )
    ) config.services
  );
}
