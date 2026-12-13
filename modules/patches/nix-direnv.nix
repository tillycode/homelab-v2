{
  # Auto-reload causes issues with multiple terminals open
  # See https://github.com/nix-community/nix-direnv/issues/786.
  nixpkgs.overlays = [
    (final: prev: {
      nix-direnv = prev.nix-direnv.overrideAttrs (oldAttrs: {
        src = oldAttrs.src.overrideAttrs (oldAttrs: {
          patches = (oldAttrs.patches or [ ]) ++ [
            (final.fetchpatch2 {
              url = "https://github.com/nix-community/nix-direnv/commit/94e4fe0c96eb995cc29725e09cd7168b8e7fe886.patch";
              hash = "sha256-nhIKPK3Mw6y3Ef5c0M51Pm1IAyeWPm1qeA++UXUfbY4=";
            })
          ];
        });
      });
    })
  ];
}
