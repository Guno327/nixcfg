{ config, lib, ... }:

let
  cfg = config.srvs.ownfoil;
in
{
  options.srvs.ownfoil = {
    enable = lib.mkEnableOption "Ownfoil Switch library server";

    domain = lib.mkOption {
      type = lib.types.str;
      default = "foil.ghov.net";
    };

    port = lib.mkOption {
      type = lib.types.port;
      default = 8465;
    };

    image = lib.mkOption {
      type = lib.types.str;
      default = "docker.io/a1ex4/ownfoil:latest"; # pin a tag/digest once it works
    };

    gamesDir = lib.mkOption {
      type = lib.types.path;
      description = "Host directory holding your NSP/NSZ/XCI dumps.";
    };

    stateDir = lib.mkOption {
      type = lib.types.path;
      default = "/var/lib/ownfoil";
    };

    uid = lib.mkOption {
      type = lib.types.int;
      default = 8465;
    };

    gid = lib.mkOption {
      type = lib.types.int;
      default = 8465;
    };
  };

  config = lib.mkIf cfg.enable {
    users.groups.ownfoil.gid = cfg.gid;
    users.users.ownfoil = {
      isSystemUser = true;
      uid = cfg.uid;
      group = "ownfoil";
      openssh.authorizedKeys.keyFiles = [ ../keys/ownfoil.pub ];
    };

    # sops.yaml entry, dotenv style:
    #   ownfoil-env: |
    #     USER_ADMIN_NAME=...
    #     USER_ADMIN_PASSWORD=...
    sops.secrets.ownfoil-env = {
      restartUnits = [ "podman-ownfoil.service" ];
    };

    services.openssh.extraConfig = ''
      Match User ownfoil
        ForceCommand internal-sftp
        AllowTcpForwarding no
        X11Forwarding no
    '';

    systemd.tmpfiles.rules = [
      "d ${cfg.stateDir}        0750 ownfoil ownfoil -"
      "d ${cfg.stateDir}/config 0750 ownfoil ownfoil -"
      "d ${cfg.stateDir}/data   0750 ownfoil ownfoil -"
    ];

    virtualisation.oci-containers.containers.ownfoil = {
      image = cfg.image;
      ports = [ "127.0.0.1:${toString cfg.port}:8465" ];
      environment = {
        PUID = toString cfg.uid;
        PGID = toString cfg.gid;
      };
      environmentFiles = [ config.sops.secrets.ownfoil-env.path ];
      volumes = [
        "${cfg.gamesDir}:/games"
        "${cfg.stateDir}/config:/app/config"
        "${cfg.stateDir}/data:/app/data"
      ];
      extraOptions = [ "--dns=9.9.9.9" ];
    };

    # No Authentik forward-auth here: Sphaira/Tinfoil clients authenticate
    # with Ownfoil's own basic auth and can't follow an OIDC redirect.
    services.traefik.dynamicConfigOptions.http = {
      routers.ownfoil = {
        rule = "Host(`${cfg.domain}`)";
        entryPoints = [ "websecure" ];
        service = "ownfoil";
        tls.certResolver = "letsencrypt";
      };
      services.ownfoil.loadBalancer.servers = [
        { url = "http://127.0.0.1:${toString cfg.port}"; }
      ];
    };
  };
}
