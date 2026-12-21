{ inputs, lib, ... }:
{
  serviceModules.minecraft = { config, ... }: {
    options.ip = lib.mkOption {
      type = lib.types.str;
      description = "The IP address of the minecraft server";
    };
    options.domain = lib.mkOption {
      type = lib.types.str;
      description = ''
        The domain name of the minecraft server.

        Needed if you deployed the gateway.
      '';
    };
    options.mapDomain = lib.mkOption {
      type = lib.types.str;
      default = config.domain;
      description = ''
        The domain name of the minecraft map server.
      '';
    };

    config.assertions = [
      {
        assertion = lib.length config.roles.default.hosts == 1;
        message = "The minecraft service can only be deployed on one host";
      }
    ];
    config.roles.default.nixosModule =
      { pkgs, lib, ... }:
      let
        ## ---------------------------------------------------------------------------
        ## CONFIGURATION
        ## ---------------------------------------------------------------------------
        port = 25565;
        src = ./_modpack;
        modpack = pkgs.fetchPackwizModpack {
          packHash = "sha256-fKr6SVorZTXbpcliaSwJprrhGN4OWafIEJwfZkVyp3g=";
          inherit src;
        };

        mcVersion = modpack.manifest.versions.minecraft;
        fabricVersion = modpack.manifest.versions.fabric;
        serverVersion = lib.replaceStrings [ "." ] [ "_" ] "fabric-${mcVersion}";
      in
      {
        imports = [ inputs.nix-minecraft.nixosModules.minecraft-servers ];
        services.minecraft-servers = {
          enable = true;
          eula = true;
          servers.default = {
            enable = true;
            package = pkgs.fabricServers.${serverVersion}.override { loaderVersion = fabricVersion; };
            serverProperties = {
              difficulty = "hard";
              gamemode = "survival";
              motd = ''\u00A7e\u00A7oZiping Sun's\u00A7r Minecraft Server\u00A7r\n\u00A72\u00A7lHappy \u00A7kCrafting!'';
              white-list = true;
              server-ip = config.ip;
            };
            whitelist = {
              sunziping2016 = "78b7406b-834b-42a7-948a-0a8087b6932e";
              aaaaaaaqie = "fc50c689-79e1-46d1-87b0-63b7234eacb7";
              Forev3rNAlway5 = "cc64d967-bf1f-43a8-bbee-2eaaf4b332e5";
              list17 = "270bac35-7951-4830-8640-5b7fac19e9f5";
              MSRLancern = "6b5d43a7-cddd-4f03-8daf-75f10b8106f2";
              ClSlaid = "e29ceca5-cd6a-4efe-b047-49e7e5b4ffdf";
            };
            symlinks = {
              "mods" = "${modpack}/mods";
              "dynmap/configuration.txt" = (pkgs.formats.yaml { }).generate "configuration.txt" {
                webserver-bindaddress = config.ip;
                deftemplatesuffix = "hires";
                image-format = "jpg-q90";
                smooth-lighting = true;
                use-brightness-table = true;
                renderinterval = 1;
                renderacceleratethreshold = 60;
                tiles-rendered-at-once = 2;
                usenormalthreadpriority = true;
                zoomoutperiod = 30;

                allow-symlinks = true;
                updaterate = 2000;
                defaultworld = "world";
                defaultmap = "flat";
                webmsgformat = "&color;2[WEB] %playername%: &color;f%message%";
                verbose = false;

                components = [
                  { class = "org.dynmap.ClientConfigurationComponent"; }
                  {
                    class = "org.dynmap.InternalClientUpdateComponent";
                    sendhealth = true;
                    allowwebchat = true;
                    webchat-interval = 5;
                    block-banned-player-chat = true;
                  }
                  { class = "org.dynmap.InternalClientUpdateComponent"; }
                  {
                    class = "org.dynmap.SimpleWebChatComponent";
                    allowchat = true;
                  }
                  {
                    class = "org.dynmap.MarkersComponent";
                    type = "markers";
                    showlabel = false;
                    showspawn = true;
                    showworldborder = true;
                  }
                  {
                    class = "org.dynmap.ClientComponent";
                    type = "chat";
                  }
                  {
                    class = "org.dynmap.ClientComponent";
                    type = "chatballoon";
                  }
                  {
                    class = "org.dynmap.ClientComponent";
                    type = "chatbox";
                    showplayerfaces = true;
                    messagettl = 5;
                  }
                  {
                    class = "org.dynmap.ClientComponent";
                    type = "playermarkers";
                    showplayerfaces = true;
                    showplayerhealth = true;
                  }
                  {
                    class = "org.dynmap.ClientComponent";
                    type = "link";
                  }
                  {
                    class = "org.dynmap.ClientComponent";
                    type = "timeofdayclock";
                    showdigitalclock = true;
                  }
                  {
                    class = "org.dynmap.ClientComponent";
                    type = "coord";
                    label = "Location";
                  }
                ];
              };
            };
          };
        };

        ## ---------------------------------------------------------------------------
        ## FIREWALL
        ## ---------------------------------------------------------------------------
        networking.vip = [
          (if lib.hasInfix ":" config.ip then "${config.ip}/128" else "${config.ip}/32")
        ];
        networking.firewall.allowedTCPPorts = [
          port
          # dynmap port
          8123
        ];

        # ---------------------------------------------------------------------------
        # PERSISTENCE
        # ---------------------------------------------------------------------------
        preservation.preserveAt.default.directories = [
          {
            directory = "/srv/minecraft";
            user = "minecraft";
            group = "minecraft";
            mode = "0700";
          }
        ];
      };

    config.roles.gateway.nixosModule = { pkgs, utils, ... }: {
      systemd.services.minecraft-gate = {
        description = "Minecraft Gate";
        wantedBy = [ "multi-user.target" ];
        serviceConfig = {
          Restart = "always";
          RestartSec = 5;
          DynamicUser = true;
          ExecStart = utils.escapeSystemdExecArgs [
            (lib.getExe pkgs.gate)
            "-c"
            ((pkgs.formats.yaml { }).generate "config.yaml" {
              config = {
                bind = "[::]:25565";
                lite = {
                  enabled = true;
                  routes = [
                    {
                      host = config.domain;
                      backend = "${if lib.hasInfix ":" config.ip then "[${config.ip}]" else config.ip}:25565";
                      fallback = {
                        motd = ''
                          §cServer is offline :-(
                          §ePlease contact Ziping Sun.
                        '';
                        version = {
                          name = "§cTry again later!";
                          protocol = -1;
                        };
                      };
                      modifyVirtualHost = true;
                    }
                  ];
                };
              };
            })
          ];
        };
      };

      networking.firewall.allowedTCPPorts = [ 25565 ];
    };

    config.roles.map-gateway.nixosModule = {
      services.caddy.virtualHosts."${config.mapDomain}".extraConfig = ''
        reverse_proxy ${if lib.hasInfix ":" config.ip then "[${config.ip}]" else config.ip}:8123
      '';
    };
  };
}
