{ lib, config, ... }:
{
  services.router-pppd = {
    imports = [ config.serviceModules.pppd ];
    username = "ad87182800";
    passwordRef = "ppp/password";
    wanIface = "wan";
    roles.default.hosts = [ "router" ];
  };

  perSystem.secrets.secrets."ppp/password" = { };

  serviceModules.pppd =
    { config, ... }:
    let
      serviceConfig = config;
    in
    {
      options.username = lib.mkOption {
        type = lib.types.str;
        description = "The username for PPPoE authentication.";
      };
      options.passwordRef = lib.mkOption {
        type = lib.types.str;
        description = "The password for PPPoE authentication.";
      };

      options.wanIface = lib.mkOption {
        type = lib.types.str;
        description = "The WAN interface name.";
      };
      options.pppIface = lib.mkOption {
        type = lib.types.str;
        description = "The PPP interface name.";
        default = "ppp0";
      };

      config.roles.default.nixosModule = { pkgs, config, ... }: {
        services.pppd = {
          enable = true;
          peers.dialer = {
            autostart = true;
            config = ''
              plugin pppoe.so

              nic-${serviceConfig.wanIface}
              ifname ${serviceConfig.pppIface}

              mru 1492
              mtu 1492
              usepeerdns
              name ${serviceConfig.username}
              pap-secrets ${config.sops.templates."ppp/pap-secrets".path}

              persist
              maxfail 0
              holdoff 5

              defaultroute
            '';
          };
        };

        systemd.services.pppd-dialer = {
          preStart = ''
            ${pkgs.systemd}/lib/systemd/systemd-networkd-wait-online \
              -i ${lib.escapeShellArg "${serviceConfig.wanIface}:carrier"} \
              --timeout=30
          '';

          before = lib.mkForce [ ];
          wants = lib.mkForce [ ];
          after = lib.mkForce [ "network.target" ];
        };

        systemd.network.networks."40-${serviceConfig.pppIface}" = {
          matchConfig.Name = serviceConfig.pppIface;
          DHCP = "ipv6";
          networkConfig = {
            # Preserve the IPv4 default route installed by pppd.
            KeepConfiguration = "yes";
            IPv6AcceptRA = true;
          };
          dhcpV6Config = {
            PrefixDelegationHint = "::/60";
            UseDelegatedPrefix = true;
            WithoutRA = "solicit";
            # China Telecom's DNS servers have unreliable EDNS support.
            UseDNS = false;
          };
        };

        systemd.network.wait-online.extraArgs = [
          "-i"
          serviceConfig.pppIface
        ];

        sops.secrets.${serviceConfig.passwordRef} = { };
        sops.templates."ppp/pap-secrets".content = ''
          ${serviceConfig.username} * ${config.sops.placeholder.${serviceConfig.passwordRef}}
        '';
      };
    };
}
