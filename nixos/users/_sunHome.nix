{
  pkgs,
  profiles,
  config,
  lib,
  ...
}:
{
  imports = with profiles; [
    programs.c-cpp-dev
    programs.fcitx
    programs.desktop-apps
    programs.go-dev
    programs.k8s-dev
    programs.neovim
    programs.nix-dev
    programs.niks3
    programs.podman
    programs.starship
    programs.uv
    programs.zsh
    services.xdg-portal
  ];

  programs.git = {
    enable = true;
    signing = {
      format = "ssh";
      signByDefault = true;
    };
    settings = {
      user.name = "Ziping Sun";
      user.email = "me@szp.io";
      merge.conflictStyle = "zdiff3";
      push.autoSetupRemote = true;
      init.defaultBranch = "main";
      user.signingKey = "key::ssh-mldsa44-ed25519 AAAAE3NzaC1tbGRzYTQ0LWVkMjU1MTkAAAVA9S6OJ/ql2mkmLGBhhNI0tND2+OQaASZs7u+DUQ89p7MM6HS8eJTYMQ7H6WyTkaHuSkbI2F8KLafMQdUBkkCm2KXdYZ1MWNTrIi5BFJW1qbAWpMWSwRpi+bvqK2iMcjHRjUCWLGTOk9Qr0GunNk7B8xsu6RYQ3iFhZmty8O6jUOgwXtScT47OQCtqBT8zuVwuhy+GpFT6JXhZOY2rJDQxepPYDA8+RNihzXUlEfRlv6DKr33rj7ofua0BK1a7vzfUVPHAVnLzZD0ur7yKKmFUaTkQ8qdwLmYzbFWHgLlo3dZBZ3MKqfaBCjYvcBHTRGvBEvXfuvO0DObNSmyLOuyvntV0L7ivRSM+pNv3IedDrIJlg9o4Y+kjx3x8qUi4DnuXVKAH+j87NhW9Fv/rw6Jl/KRAkw2uFjY5ZYkdbD+FGf1EKKiJOydDb8WilwxQuHVLobL0/BbPIEO8azL7DOdpUfgI7ibgv8hi345r+joICtREcyHKgc4jwUV72T3vpqtUSOLCsWG25LjHFcu/m/3ouDGLYRCXNhgJuYCzt7g6rzM+2ilTcnwPxjCnD69sUmpzLgcpK+Eqbu+3oyVE81uc4z1dXDABUv4pclPj7DPLWBJ7h/LpN0pGHcMhERbUs3vjZJdoXBmWzHDu6geYFPiDBvrZDStdqVbwexMSuSzvb9TlIcT3uhIkpEw306OvLk3QHbZaqa15NryVxlwJZDsYmvWw8sH3V8IdovN7SKsWMP7Dozh0KVi+f9Ap9P7OnbLPlsKh4jtJ/P0nFcuAboG8Y4fYrB5PflYfwRulQoeJoefxmSo2Bip8Q7L8lKyoTPnjkRdeBtAcSrj9Y2vSdi/P5Ac+0yw3SXzCROqHI+GqS90riPTDR69gMSkVYtv5Fwi7LvEicAZcfyD57+XSwMH4Fh4IhuVPKcMviJfxCSfAjL8MFNf0es8Wdl8R9yPTbDegIg2cNZSQzK/SAOqLuLo8Zt13W2M7P7D8UD/5PgvcurFsWvTbwAQQMRqqOnu+mCmjO2Gg4fg8DAZiHkMrnXHQYdHRUXivxCZvTmZ2oZD/kg4/1/f1csf3pVHAN6htZCl8fvuuVuUvBty2NMnRWxrkaC2Rm3iQi7EtLPF9xVJg2hIjBdCPXgGLe0XaAj+Z81yywQ5veJ+ERzMXrUssiIVLWZ0XG35VT7sNpXfXCelxkhW7aRP5tyKWZzQ3l0Lv2kh0wnugqlF8J3AvX7pL+WeILA+6QJXWtEYdOFz8RaDfpCGXhgfIkXoELCA6uAiI1dm00HFxTLpbkaDR2cqEEDHl6hSD77Tj31+VWV13CCdI1yYltozHNxOPQ/DYVHCeWayjoCPh3H516fO02vEqyFr0JLJ8jBI6C8fsn0+e5uxLaVY3hO7nybdoYKI86NNOKgootzFNyLnU8Kn9WQTxkWcoTpo2OKJbP3U52JCb2Kv9FbhGFaGldu9oyAmpXKOXCrg5SspoBLjYqG3XEKUY0BtZERYWKdql0Sscic9ZoGIX3dKrA+R5UYdNoQx4iKIm+p5YUsvRd49GTXr8ESqwpzc3eWE89N9lDPwd6GXP0aR527qlk1CniyULiVRLIA4C+5vYHeo+HaVroEh0JLzdZxcEcPOMXgj13C1tI6GT5VQSUPFLObJ2x8LIJyRnSmcOEgxAeufTHgOSnqhlkqR9LGJYNr/yDDFhk1jEeU/tqEeU628QhEjHBTvq7xcStWK2bnPUXZZ/JiU0Xkl+YDmE84XjchvtJP0DaM+evXFv2JyrLynYMFekDoNRkcLvHfTtEwGb";
    };
  };
  programs.direnv = {
    enable = true;
    nix-direnv.enable = true;
  };
  programs.gpg.enable = true;
  programs.gpg.scdaemonSettings = {
    disable-ccid = true;
  };
  # xfce4-session will launch gpg=agent by default.
  # See <https://docs.xfce.org/xfce/xfce4-session/advanced> for details.
  xfconf = {
    enable = true;
    settings = {
      "xfce4-session" = {
        "startup/ssh-agent/enabled" = false;
        "startup/gpg-agent/enabled" = false;
      };
    };
  };

  programs.vscode.enable = true;
  programs.ghostty.enable = true;

  xsession.enable = true;

  xdg = {
    enable = true;
    userDirs.enable = true;
    userDirs.setSessionVariables = false;
  };

  home.sessionVariables = {
    EDITOR = "vi";
    # oh-my-zsh set it defaults to "-R"
    LESS = "-FR";
    CLAUDE_CONFIG_DIR = "${config.xdg.configHome}/claude";
  };
  home.sessionPath = [
    "$HOME/.local/share/mise/shims"
  ];

  home.packages = with pkgs; [
    cilium-cli
    awscli2
    code-cursor
    netease-cloud-music-gtk
    codex
  ];
  home.file.".claude".source = config.lib.file.mkOutOfStoreSymlink "${config.xdg.configHome}/claude";
  home.file.".codex".source = config.lib.file.mkOutOfStoreSymlink "${config.xdg.configHome}/codex";

  programs.mise.enable = true;
  programs.mise.enableZshIntegration = false;

  programs.opencode.enable = true;
  programs.claude-code.enable = true;

  xdg.configFile."Yubico/u2f_keys".text = lib.concatStringsSep ":" [
    "sun"
    # daily key
    "Fj2xHv9d1pQ+HV5oDuqA+l9Owkpa+hLzmEL7Hpb9KBDQcYOnKO9fHMr9mR3BP33/stHXAwlHL9sMTcYs7JPupg==,5I0VSlSmSykuUuFkIr2OV36ROiYIeYgOSsded2HCZuT+73axJZPIZRL8ZYDEZknRRSJUQ4TdHdpJe2cvl+vMlg==,es256,+presence+pin,0S9nVYMP4AUglrjiYVA8APTR7x4mdN4hO4b/qNsrKQ1MPr4gsXglzFXWxdzlvQGqncSRfAzdLw8fqgnwffsAJBu2DkMgdykUQVg3Vx0Ac5E="
    # backup key
    "VzaKoxzWPBMCjWtkQtumecX00xFBBiMjONtRTm9eo8jxDp2G99S56RKx3Ptg0BZyoK6PUM15qV4/x6pEQJjytw==,QVv+bVCin/K9v7CzNfGIzIW29twtndtCxPsCQpzTk9eo9pdHIHLL7uxtM+Zi5bN1aBvBNsj3xSaq1x2qiPB9ag==,es256,+presence+pin,wlb8QpT7t7hRbxgc5XE855xWzjwGpWhtOX+c8/+4XNjgIyo3JyMZSfDJWt8WHiDAJkcL26OzrgzjADQuJV/rbiFFlH0nIHA5vhLQEuarzRw="
  ];

  home.stateVersion = "23.11";
}
