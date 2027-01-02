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

  perSystem = {
    mkdocs.nav.ops.children.yubikey = {
      order = 0;
      source = ./yubikey.md;
    };

    devshell.python.packages = ps: [
      (ps.callPackage (
        {
          mkPythonEditablePackage,
          lab-cli,
          click,
          colorama,
          pyyaml,
          pydantic,
          prompt-toolkit,
        }:
        mkPythonEditablePackage {
          pname = "lab-cli-secret";
          version = "0.1.0";
          root = "$PRJ_ROOT/${flakeLib.path.relativeToProjectRoot ./.}";
          dependencies = [
            lab-cli
            click
            colorama
            pyyaml
            pydantic
            prompt-toolkit
          ];
          entry-points."lab_cli.plugins" = {
            lab-cli-secret = "lab_cli_secret";
          };
        }
      ) { })
    ];
  };
}
