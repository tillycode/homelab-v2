{ lib, ... }:
let
  mkNixosSuite =
    name: description:
    lib.mkOption {
      type = lib.types.deferredModule;
      default = { };
      description = description;
      apply = module: {
        _class = "nixos";
        _file = "${toString ./nixos-modules.nix}#nixosSuites.${lib.strings.escapeNixIdentifier name}";
        imports = [ module ];
      };
    };
in
{
  options.nixosSuites = {
    base = mkNixosSuite "base" ''
      Base NixOS configuration.

      It will be added to every NixOS.
    '';
    desktop = mkNixosSuite "desktop" ''
      Desktop NixOS configuration.
    '';
  };
}
