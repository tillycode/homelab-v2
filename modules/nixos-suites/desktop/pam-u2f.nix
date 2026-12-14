{
  nixosSuites.desktop = {
    security.pam = {
      u2f = {
        enable = true;
        settings = {
          origin = "pam://workstation";
          cue = true;
        };
      };
    };
  };

  # Currently, when logging in with pam_u2f as a single factor, gnome-keyring cannot be auto-unlocked.
  # There is a long-lived PR implementing the feature using HMAC-SECRET:
  # https://github.com/Yubico/pam-u2f/pull/294.
  # Interestingly, there's some recent activity in this PR in Dec 7th, 2026.
  # A rough review suggests this PR can be used. Let's try this.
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
