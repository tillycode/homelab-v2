{ config, lib, ... }:
{
  options.suites = {
    nixos = lib.mkOption {
      type = lib.types.lazyAttrsOf lib.types.deferredModule;
      default = { };
      description = "NixOS modules";
    };
    darwin = lib.mkOption {
      type = lib.types.lazyAttrsOf lib.types.deferredModule;
      default = { };
      description = "Darwin modules";
    };
    home = lib.mkOption {
      type = lib.types.lazyAttrsOf lib.types.deferredModule;
      default = { };
      description = "Home Manager modules";
    };
  };

  config.suites.nixos = lib.mapAttrs (tag: _: { }) config.hostTags;
  config.suites.darwin = lib.mapAttrs (tag: _: { }) config.hostTags;
  config.suites.home = lib.mapAttrs (tag: _: { }) config.userTags;

  config.perHostModule = lib.zipAttrsWith (_: values: { imports = values; }) (
    lib.mapAttrsToList (
      tagName: hosts:
      lib.genAttrs hosts (hostName: config.suites.${config.hosts.${hostName}.class}.${tagName})
    ) config.hostTags
  );
  config.perUserModule = lib.zipAttrsWith (_: values: { home.imports = values; }) (
    lib.mapAttrsToList (
      tagName: users: lib.genAttrs users (userName: config.suites.home.${tagName})
    ) config.userTags
  );
}
