{
  inputs,
  lib,
  self,
  ...
}:
{
  # Use deploy-rs lib from the upstream flake,
  # and deploy-rs executable from nixpkgs.
  nixpkgs.overlays = [
    (final: prev: {
      # make deploy-rs has the same shape as the one from the upstream
      deploy-rs = prev.deploy-rs.overrideAttrs (oldAttrs: {
        passthru = oldAttrs.passthru or { } // {
          inherit (final) deploy-rs;
          inherit ((inputs.deploy-rs.overlays.default final prev).deploy-rs) lib;
        };
      });
    })
  ];

  perSystem = { pkgs, ... }: {
    devshell.packages = [
      pkgs.deploy-rs
    ];
  };

  flake.deploy = {
    fastConnection = true;
    autoRollback = false;

    nodes = lib.mapAttrs (name: node: {
      hostname = name;
      sshUser = "root";
      profiles.system = {
        path = node.config.system.build.deploy-rs-activate;
      };
    }) self.nixosConfigurations;
  };

  nixosSuites.base =
    { config, pkgs, ... }:
    {
      options.system.build.deploy-rs-activate = lib.mkOption {
        type = lib.types.package;
        readOnly = true;
        description = "The deploy-rs activate script";
      };

      config.system.build.deploy-rs-activate = pkgs.deploy-rs.lib.activate.nixos { inherit config; };
    };
}
