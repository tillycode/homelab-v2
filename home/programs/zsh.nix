{
  config,
  lib,
  pkgs,
  ...
}:
{
  programs.zsh = {
    enable = true;
    autosuggestion.enable = true;
    syntaxHighlighting.enable = true;
    oh-my-zsh.enable = true;
    history.path = "${config.xdg.dataHome}/zsh/zsh_history";
    dotDir = "${config.xdg.configHome}/zsh";
    initContent = lib.mkOrder 1500 ''
      source ${pkgs.zsh-completion-sync}/share/zsh-completion-sync/zsh-completion-sync.plugin.zsh
    '';
  };
  programs.zoxide.enable = true;
}
