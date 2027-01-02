{
  pkgs,
  config,
  lib,
  ...
}:
let
  domain = "${config.system.name}.eh578599.xyz";
  port = config.ports.xray-upstream;
  ipsec = {
    ip = config.systemd.network.networks."40-ipsec-vip".address or [ ];
    network = "udp";
    port = 4500;
  };
  # Freedom blocks private IPs by default, even when routed to direct.
  ipsecOutbound = lib.optional (ipsec.ip != [ ]) {
    protocol = "freedom";
    tag = "ipsec";
    settings.finalRules = [ (ipsec // { action = "allow"; }) ];
  };
  ipsecRule = lib.optional (ipsec.ip != [ ]) {
    inherit (ipsec) ip network port;
    user = "me";
    outboundTag = "ipsec";
  };
  inherit (config.system) name;
in
{
  services.caddy = {
    httpsPort = port;
    globalConfig = ''
      default_bind ::1
      auto_https disable_redirects
      cert_issuer acme {
        disable_tlsalpn_challenge
      }
      servers {
        protocols h1 h2
      }
    '';
    virtualHosts = {
      "http://".extraConfig = ''
        bind ""
        redir https://{host}{uri} permanent
      '';
      ${domain}.extraConfig = "respond 404";
    };
  };

  ## ---------------------------------------------------------------------------
  ## CONFIGURATION
  ## ---------------------------------------------------------------------------
  services.xray = {
    enable = true;
    settings = {
      log.logLevel = "warning";
      inbounds = [

      ];
      # inbounds are added via sops
      outbounds = [
        {
          protocol = "freedom";
          tag = "direct";
        }
        {
          protocol = "blackhole";
          tag = "blocked";
        }
      ]
      ++ ipsecOutbound;
      routing.rules = ipsecRule ++ [
        {
          user = "me";
          outboundTag = "direct";
        }
        {
          ip = [ "geoip:private" ];
          outboundTag = "blocked";
        }
      ];

    };
  };
  systemd.services.xray = {
    serviceConfig = {
      ExecStart = lib.mkForce "${config.services.xray.package}/bin/xray -confdir \"\${CREDENTIALS_DIRECTORY}\"";
      LoadCredential = [
        "zinbounds.json:${config.sops.secrets."xray/${name}/inbounds.json".path}"
      ];
    };
  };

  # ---------------------------------------------------------------------------
  # SECRETS
  # ---------------------------------------------------------------------------
  sops.genSecrets."xray/${name}/inbounds.json" = {
    script = [
      "${pkgs.devPackages.scripts.editable}/bin/proxy-keydrv"
      "gen-server"
      "--format"
      "xray"
      "--name"
      config.system.name
      "--port"
      (toString port)
    ];
    input = "proxy/settings.yaml";
  };
  sops.secrets."xray/${name}/inbounds.json" = {
    reloadUnits = [ "xray.service" ];
  };
}
