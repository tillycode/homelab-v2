{ config, ... }:
{
  nixpkgs.overlays = [
    (final: prev: {
      lugh = final.callPackage ./_package.nix { };
      # age-plugin-yubikey notifies yubikey-agent to release when it is used.
      # This enables the PIN to be cached across age-plugin-yubikey and lugh sessions.
      # However, it isn't compatible with lugh. Therefore we patch it.
      age-plugin-yubikey = prev.age-plugin-yubikey.overrideAttrs (oldAttrs: {
        patches = oldAttrs.patches or [ ] ++ [ ./age-plugin-yubikey-lugh.patch ];
      });
    })
  ];
  perSystem = { pkgs, ... }: {
    packages = { inherit (pkgs) lugh; };
  };

  userModules.lugh.homeModule = { pkgs, ... }: {
    home.packages = [ pkgs.lugh ];

    sshAuthSock = {
      enable = true;
      initialization =
        let
          socketPath = "\${XDG_RUNTIME_DIR:-/run/user/$UID}/lugh/lugh.sock";
        in
        {
          bash = ''export SSH_AUTH_SOCK="${socketPath}"'';
          fish = ''set -x SSH_AUTH_SOCK "${socketPath}"'';
          nushell = ''$env.SSH_AUTH_SOCK = $"($env.XDG_RUNTIME_DIR | default $"/run/user/(id -u)")/lugh/lugh.sock"'';
        };
      systemd.socketProviderUnit = "lugh.service";
    };

    systemd.user.services.lugh = {
      Unit = {
        Description = "Seamless ssh-agent for YubiKeys";
        Documentation = "https://github.com/igloo22225/lugh";
      };

      Service = {
        ExecStart = "${pkgs.lugh}/bin/lugh -l %t/lugh/lugh.sock";
        ExecReload = "${pkgs.coreutils}/bin/kill -HUP $MAINPID";
        Type = "simple";
        Environment = "PATH=${pkgs.pinentry-gnome3}/bin";
        IPAddressDeny = "any";
        RestrictAddressFamilies = "AF_UNIX";
        RestrictNamespaces = true;
        RestrictRealtime = true;
        RestrictSUIDSGID = true;
        LockPersonality = true;
        SystemCallFilter = [
          "@system-service"
          "~@privileged @resources"
        ];
        SystemCallErrorNumber = "EPERM";
        SystemCallArchitectures = "native";
        NoNewPrivileges = true;
        MemorySwapMax = 0;
        KeyringMode = "private";
        UMask = 0177;
      };

      Install = {
        WantedBy = [ "default.target" ];
      };
    };

    programs.git.settings = {
      # use a dedicated ssh key for signing
      gpg.ssh.program = toString (
        pkgs.writeShellScript "gpg-ssh" ''
          export SSH_AUTH_SOCK=''${XDG_RUNTIME_DIR:-/run/user/$UID}/lugh/lugh.sock-signing
          ssh-keygen "$@"
        ''
      );
    };
  };

  userProfiles.lugh = {
    imports = [ config.userModules.lugh ];
    users = [ "sun" ];
  };
}
