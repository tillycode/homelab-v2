{
  lib,
  flake-parts-lib,
  inputs,
  ...
}:
let
  nixosLib = import (inputs.nixpkgs + "/nixos/lib") { };
in
{
  options.perSystem = flake-parts-lib.mkPerSystemOption (
    { config, pkgs, ... }: {
      options.nixosTests = lib.mkOption {
        type = lib.types.attrsOf lib.types.raw;
        description = " NixOS tests to run.";
        default = { };
      };

      config.checks = lib.optionalAttrs pkgs.stdenv.hostPlatform.isLinux (
        lib.mapAttrs (
          _: test:
          nixosLib.runTest (
            { ... }: {
              imports = [ test ];
              hostPkgs = pkgs;
            }
          )
        ) config.nixosTests
      );
    }
  );
}
