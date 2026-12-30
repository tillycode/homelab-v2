{
  nixpkgs.overlays = [
    (final: prev: {
      sops-batch = final.callPackage (
        { buildGoModule }:
        buildGoModule {
          pname = "sops-batch";
          version = "0.1.0";
          src = ./sops-batch;
          vendorHash = "sha256-EyEaP+TNsRFA8hSJ7dsZfKiq83zZcxpt2W3IYWnF81Q=";
        }
      ) { };
    })
  ];

  perSystem = { pkgs, ... }: {
    mkdocs.nav.ops.children.yubikey = {
      order = 0;
      source = ./yubikey.md;
    };
    devshell.devshell.packages = [
      pkgs.sops-batch
    ];
  };
}
