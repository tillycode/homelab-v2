{
  perSystem =
    { config, pkgs, ... }:
    {
      devshell = {
        python.packages =
          ps: with ps; [
            mkdocs
            mkdocs-material
            # for development
            pkgs.devPackages.scripts.editable
          ];

        devshell.startup.pre-commit-hook.text = config.pre-commit.installationScript;
        devshell.packages = with pkgs; [
          # for deployment
          nixos-anywhere
          sops
          ssh-to-age
          opentofu
          s5cmd
          openbao
          kubeseal
          kubevirt
          nix-fast-build
          tigervnc
        ];
        env = [
          {
            name = "S3_ENDPOINT_URL";
            value = "https://s3.szp15.com";
          }
          {
            name = "SEALED_SECRETS_CERT";
            value = "https://sealed-secrets.k8s.szp.io/v1/cert.pem";
          }
          {
            name = "VIMRUNTIME";
            value = "${pkgs.neovim}/share/nvim/runtime";
          }
        ];
      };
    };
}
