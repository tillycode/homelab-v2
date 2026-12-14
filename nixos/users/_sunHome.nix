{
  pkgs,
  profiles,
  config,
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

  xdg.configFile."Yubico/u2f_keys".text = ''
    sun:8MWEJYQ4qQ873TcXt51mmIHcRezLxrbLQTZQ3btnudaeclkLzppByyEbJhGjOmQcvQlLeSQJWFolSGGpyqSngQ==,6r6qzzHfuFJXxMe2MiEP2JbKwTC1IMQpYhtUWhA2ERcEmYcdOp3Efn0NV4CnrAb6MTEBIZy9d/tqbg5wdl18wg==,es256,+presence+pin
  '';

  home.stateVersion = "23.11";
}
