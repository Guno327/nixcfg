{ config, lib, ... }:
let
  cfg = config.srvs.jdownloader;
  backend = config.virtualisation.oci-containers.backend;
  gluetunName = "gluetun-jdownloader";
  bind = "127.0.0.1:${toString cfg.port}:5800";
in
{
  options.srvs.jdownloader = with lib; {
    enable = mkEnableOption "JDownloader 2";

    domain = mkOption {
      type = types.str;
      default = "jd.ghov.net";
    };

    port = mkOption {
      type = types.port;
      default = 5800;
      description = "Host port (localhost only) for the web GUI.";
    };

    downloadDir = mkOption {
      type = types.str;
      default = "/srv/media/downloads";
      description = "Host path mounted at /output (default download location).";
    };

    configDir = mkOption {
      type = types.str;
      default = "/var/lib/jdownloader";
    };

    extraVolumes = mkOption {
      type = types.listOf types.str;
      default = [ ];
      example = [ "/srv/isos:/isos" ];
      description = "Additional host:container mounts selectable as download targets.";
    };

    uid = mkOption {
      type = types.int;
      default = 1000;
    };

    gid = mkOption {
      type = types.int;
      default = 100;
    };

    authMiddleware = mkOption {
      type = types.nullOr types.str;
      default = "authentik";
      description = "Traefik middleware for auth; null to disable.";
    };

    vpn = {
      enable = mkEnableOption "routing all JDownloader traffic through a gluetun VPN container (with kill switch)";

      provider = mkOption {
        type = types.str;
        default = "mullvad";
        description = "gluetun VPN_SERVICE_PROVIDER.";
      };

      type = mkOption {
        type = types.enum [
          "wireguard"
          "openvpn"
        ];
        default = "wireguard";
      };

      serverCities = mkOption {
        type = types.listOf types.str;
        default = [ ];
        example = [ "New York NY" ];
      };

      sopsSecret = mkOption {
        type = types.str;
        default = "jdownloader_vpn_env";
        description = ''
          sops key containing an env file with VPN credentials, e.g.
            WIREGUARD_PRIVATE_KEY=...
            WIREGUARD_ADDRESSES=10.x.x.x/32
        '';
      };

      extraEnvironment = mkOption {
        type = types.attrsOf types.str;
        default = { };
        description = "Extra non-secret gluetun env vars.";
      };
    };
  };

  config = lib.mkIf cfg.enable (
    lib.mkMerge [
      {
        systemd.tmpfiles.rules = [
          "d ${cfg.configDir} 0750 ${toString cfg.uid} ${toString cfg.gid} -"
          "d ${cfg.downloadDir} 0775 ${toString cfg.uid} ${toString cfg.gid} -"
        ];

        virtualisation.oci-containers.containers.jdownloader = {
          image = "docker.io/jlesage/jdownloader-2:latest";
          # With VPN on, the GUI port is published by the gluetun container instead
          ports = lib.optionals (!cfg.vpn.enable) [ bind ];
          volumes = [
            "${cfg.configDir}:/config:rw"
            "${cfg.downloadDir}:/output:rw"
          ]
          ++ cfg.extraVolumes;
          environment = {
            USER_ID = toString cfg.uid;
            GROUP_ID = toString cfg.gid;
            TZ = config.time.timeZone or "UTC";
            KEEP_APP_RUNNING = "1";
          };
          extraOptions = lib.optionals (!cfg.vpn.enable) [ "--dns=9.9.9.9" ];
        };

        services.traefik.dynamicConfigOptions.http = {
          routers.jdownloader = {
            rule = "Host(`${cfg.domain}`)";
            service = "jdownloader";
            middlewares = lib.optional (cfg.authMiddleware != null) cfg.authMiddleware;
            tls = { };
          };
          services.jdownloader.loadBalancer.servers = [
            { url = "http://127.0.0.1:${toString cfg.port}"; }
          ];
        };
      }

      (lib.mkIf cfg.vpn.enable {
        sops.secrets.${cfg.vpn.sopsSecret} = { };

        virtualisation.oci-containers.containers.${gluetunName} = {
          image = "docker.io/qmcgaw/gluetun:latest";
          ports = [ bind ];
          environmentFiles = [ config.sops.secrets.${cfg.vpn.sopsSecret}.path ];
          environment = {
            VPN_SERVICE_PROVIDER = cfg.vpn.provider;
            VPN_TYPE = cfg.vpn.type;
            TZ = config.time.timeZone or "UTC";
          }
          // lib.optionalAttrs (cfg.vpn.serverCities != [ ]) {
            SERVER_CITIES = lib.concatStringsSep "," cfg.vpn.serverCities;
          }
          // cfg.vpn.extraEnvironment;
          extraOptions = [
            "--cap-add=NET_ADMIN"
            "--device=/dev/net/tun:/dev/net/tun"
          ];
        };

        virtualisation.oci-containers.containers.jdownloader = {
          dependsOn = [ gluetunName ];
          extraOptions = [ "--network=container:${gluetunName}" ];
        };

        # JDownloader loses its netns if gluetun restarts; restart together
        systemd.services."${backend}-jdownloader".partOf = [ "${backend}-${gluetunName}.service" ];
      })
    ]
  );
}
