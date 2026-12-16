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
    settings = {
      user.name = "Ziping Sun";
      user.email = "me@szp.io";
      commit.gpgSign = true;
      tag.gpgSign = true;
      merge.conflictStyle = "zdiff3";
      push.autoSetupRemote = true;
      init.defaultBranch = "main";
      gpg.format = "ssh";
      user.signingKey = "~/.ssh/id_ed25519_sk.pub";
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
