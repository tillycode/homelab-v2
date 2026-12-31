{ flakeLib, ... }:
{
  nixpkgs.overlays = [
    (final: prev: {
      sops-edit = final.callPackage (
        { buildGoModule }:
        buildGoModule {
          pname = "sops-edit";
          version = "0.1.0";
          src = ./sops-edit;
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

    # TODO: remove this after testing
    devshell.devshell.packages = [
      pkgs.sops-edit
    ];
  };
}
