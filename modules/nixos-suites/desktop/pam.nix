{ lib, ... }:
{
  suites.nixos.desktop =
    { config, pkgs, ... }:
    let
      pam = config.security.pam.services;
      xfce = config.services.xserver.desktopManager.xfce;
      lightdm = config.services.xserver.displayManager.lightdm;
      gnome-keyring = config.services.gnome.gnome-keyring;
      polkit = config.security.polkit;
    in
    {
      services.gnome.gnome-keyring.enable = true;
      environment.systemPackages = [ pkgs.pam_u2f ];

      security.pam.u2f.settings = {
        cue = true;
        origin = "pam://workstation";
        pinverification = 1;
        userpresence = 1;
        allowauthtok = true;
      };

      security.pam.services.login.u2f.enable = true;
      security.pam.services.polkit-1 = lib.mkIf polkit.enable {
        u2f.enable = true;
      };

      security.pam.services.xfce4-screensaver = lib.mkIf (xfce.enable && xfce.enableScreensaver) {
        u2f.enable = true;
      };

      security.pam.services.lightdm = lib.mkIf (lightdm.enable && gnome-keyring.enable) {
        rules.auth.gnome_keyring = {
          order = pam.lightdm.rules.auth.login.order + 10;
          control = "optional";
          inherit (pam.login.rules.session.gnome_keyring) modulePath;
        };
      };
    };

  # Decrypt the enrolled PAM_AUTHTOK using FIDO2 hmac-secret.
  # https://github.com/Yubico/pam-u2f/pull/294
  nixpkgs.overlays = [
    (final: prev: {
      pam_u2f = prev.pam_u2f.overrideAttrs (old: {
        patches = (old.patches or [ ]) ++ [
          (final.fetchpatch {
            url = "https://github.com/Yubico/pam-u2f/compare/9a89cb109fdb202d44642cd5dda4ab150d847bc3...5e1c3c1790f9e4522d05b832674bb258d3a2e898.diff";
            hash = "sha256-wT6/QnNM37Scy+XOsnEqicolEX9H8OHrK2sRKPNgsrg=";
          })
        ];
        nativeBuildInputs = old.nativeBuildInputs ++ [
          final.autoreconfHook
          final.autoconf-archive
        ];
      });
    })
  ];
}
