{
  inputs,
  self,
  lib,
  ...
}@args:
let
  profiles = (self.lib.listModules ../nixos).extend (
    final: prev: with final; {
      suites.base = [
        config.bbr
        config.ca
        config.home-manager
        config.nix-cache
        config.preservation
        config.sops
        config.sshd-ca
        config.sudo
        networking.firewall
        networking.networkd
        programs.nix
        programs.tools
        services.nix-gc
        services.nix-optimise
        services.sshd
        system.nixos-init
        system.zram
      ];
      suites.server = suites.base ++ [
        programs.minimal
      ];
      suites.hasee = suites.server ++ [
        hosts.hasee
        config.cn-dns
        networking.net-svc
        programs.stress-cli
        services.bird
        services.ntp-home
        services.spire-agent-tpm
        system.disko
        system.systemd-boot
      ];
      suites.desktop = suites.base ++ [
        config.fonts
        config.locale-zh
        config.timezone
        programs."1password"
        programs.nix-ld
        programs.steam
        services.bluetooth
        services.gnome-keyring
        services.incus
        services.iwd
        services.pcscd
        services.pipewire
        services.printing
        services.xfce
        system.userborn-subs
        users.sun
        virtualization.podman
      ];

      nixos.hasee01 = suites.hasee;
      nixos.hasee02 = suites.hasee;
      nixos.hasee03 = suites.hasee;
      nixos.router = suites.server ++ [
        hosts.router
        config.cn-dns
        networking.discard-routes
        networking.forwarding
        services.bind
        services.bird
        services.chrony
        services.cloudflare-ddns
        services.fail2ban
        services.ipsec
        services.openbao
        services.sing-box
        services.spire-agent-tpm
        services.spire-server
        services.tpm2-pkcs11
        services.unbound
        system.disko
        system.systemd-boot
      ];
      nixos.desktop = suites.desktop ++ [
        hosts.desktop
        config.cn-dns
        networking.net-svc
        services.bird
        services.spire-agent-tpm
        system.systemd-boot
      ];
      nixos.laptop = suites.desktop ++ [
        hosts.laptop
        config.cn-dns
        services.bird
        services.ipsec
        services.sing-box
        services.spire-agent-tpm
        services.unbound
        system.disko
        system.systemd-boot
      ];

      nixos.hgh0 = suites.server ++ [
        hosts.hgh0
        config.cn-dns
        networking.discard-routes
        networking.forwarding
        services.bind
        services.bird
        services.blog
        services.caddy
        services.haproxy
        services.ipsec
        services.sing-box
        services.spire-agent-ssh
        services.unbound
        system.disko
        system.systemd-boot
      ];

      nixos.sjc1 = suites.server ++ [
        hosts.sjc1
        config.global-dns
        networking.forwarding
        services.bind
        services.bird
        services.caddy
        services.ipsec
        services.niks3
        services.postgresql
        services.spire-agent-ssh
        system.disko
      ];
      nixos.lax0 = suites.server ++ [
        # hosts.lax0
        networking.forwarding
        config.global-dns
        services.bird
        services.caddy
        services.ipsec
        services.spire-agent-ssh
        services.xray-server
        system.disko
      ];
      nixos.hkg0 = suites.server ++ [
        hosts.hkg0
        config.global-dns
        networking.forwarding
        services.bird
        services.caddy
        services.ipsec
        services.spire-agent-ssh
        services.xray-server
        system.disko
      ];
      nixos.hkg1 = suites.server ++ [
        # hosts.hkg1
        config.global-dns
        networking.forwarding
        services.bird
        services.caddy
        services.ipsec
        services.spire-agent-ssh
        services.xray-server
        system.disko
      ];
    }
  );

  homeProfiles = (self.lib.listModules ../home);

  nixosModules = lib.attrValues self.nixosModules ++ [
    inputs.preservation.nixosModules.default
    inputs.disko.nixosModules.default
    inputs.home-manager.nixosModules.default
    inputs.sops-nix.nixosModules.default
    inputs.niks3.nixosModules.default
  ];
  nixosSpecialArgs = {
    inherit
      self
      inputs
      profiles
      homeProfiles
      ;
    flakeConfig = args.config;
  };
in
{
  perHostModule = lib.mapAttrs (name: host: {
    imports = nixosModules ++ self.lib.mkImports profiles.nixos.${name};
  }) (lib.filterAttrs (name: host: host.class == "nixos") args.config.inventory.hosts);

  nixosSpecialArgs = nixosSpecialArgs;
}
