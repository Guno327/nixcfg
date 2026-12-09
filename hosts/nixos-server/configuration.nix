{
  pkgs,
  config,
  ...
}:
{
  imports = [
    ./hardware-configuration.nix
    ./fancontrol.nix
    ../common/srvs
  ];

  # Bootloader.
  boot = {
    supportedFilesystems = [ "zfs" ];
    zfs.forceImportRoot = false;
    loader = {
      efi.canTouchEfiVariables = true;
      grub = {
        enable = true;
        device = "nodev";
        efiSupport = true;
        gfxmodeBios = "auto";
      };
    };
    kernel.sysctl = {
      "fs.aio-max-nr" = 524288;
      "fs.inotify.max_queued_events" = 1048576;
      "fs.inotify.max_user_instances" = 1048576;
      "fs.inotify.max_user_watches" = 1048576;
      "kernel.keys.maxbytes" = 2000000;
      "kernel.keys.maxkeys" = 2000;
      "net.ipv4.neigh.default.gc_thresh3" = 8192;
      "net.ipv6.neigh.default.gc_thresh3" = 8192;
      "vm.max_map_count" = 262144;
    };
  };

  # Networking
  networking = {
    hostName = "nixos-server";
    hostId = "85eef91f";
    useNetworkd = false;
    useDHCP = false;
    firewall.enable = false;
    nftables = {
      enable = true;
      tables = {
        filter = {
          family = "inet";
          content = ''
            chain input {
              type filter hook input priority 0; policy accept;
            }
            chain forward {
              type filter hook forward priority 0; policy accept;
            }
            chain output {
              type filter hook output priority 0; policy accept;
            }
          '';
        };
        nat = {
          family = "ip";
          content = ''
            chain postrouting {
              type nat hook postrouting priority 100;
              ip saddr 192.168.1.0/24 iifname "br-ex" oifname "bond0" masquerade
            }
          '';
        };
      };
    };
  };

  systemd.network = {
    enable = true;
    netdevs = {
      "10-bond0" = {
        netdevConfig = {
          Kind = "bond";
          Name = "bond0";
        };
        bondConfig = {
          Mode = "802.3ad";
          TransmitHashPolicy = "layer3+4";
        };
      };
      "20-br-ex" = {
        netdevConfig = {
          Kind = "bridge";
          Name = "br-ex";
        };
      };
      "20-br-maas" = {
        netdevConfig = {
          Kind = "bridge";
          Name = "br-maas";
          MTUBytes = "9000";
        };
        bridgeConfig = {
          VLANFiltering = true;
        };
      };
    };
    networks = {
      "30-eno1" = {
        matchConfig.Name = "eno1";
        networkConfig.Bond = "bond0";
      };
      "30-eno2" = {
        matchConfig.Name = "eno2";
        networkConfig.Bond = "bond0";
      };
      "40-bond0" = {
        matchConfig.Name = "bond0";
        linkConfig.RequiredForOnline = "routable";
        networkConfig.LinkLocalAddressing = "no";
        address = [ "192.168.1.3/24" ];
        routes = [
          { Gateway = "192.168.1.1/24"; }
        ];
      };
      "50-br-ex" = {
        matchConfig.Name = "br-ex";
        networkConfig.ConfigureWithoutCarrier = true;
        address = [ "10.10.10.1/24" ];
      };
      "50-br-maas" = {
        matchConfig.Name = "br-maas";
        linkConfig.MTUBytes = "9000";
        networkConfig.ConfigureWithoutCarrier = true;
      };
    };
  };

  systemd.services.br-maas-lldp-forward = {
    description = "Allow LLDP forwarding on br-maas";
    after = [ "systemd-networkd.service" ];
    wants = [ "systemd-networkd.service" ];
    wantedBy = [ "multi-user.target" ];
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
      ExecStart = "${pkgs.iproute2}/bin/ip link set br-maas type bridge group_fwd_mask 0x4000";
    };
  };

  # Set your time zone.
  time.timeZone = "America/New_York";

  # Select internationalisation properties.
  i18n = {
    defaultLocale = "en_US.UTF-8";

    extraLocaleSettings = {
      LC_ADDRESS = "en_US.UTF-8";
      LC_IDENTIFICATION = "en_US.UTF-8";
      LC_MEASUREMENT = "en_US.UTF-8";
      LC_MONETARY = "en_US.UTF-8";
      LC_NAME = "en_US.UTF-8";
      LC_NUMERIC = "en_US.UTF-8";
      LC_PAPER = "en_US.UTF-8";
      LC_TELEPHONE = "en_US.UTF-8";
      LC_TIME = "en_US.UTF-8";
    };
  };

  #services
  services = {
    # Enable the OpenSSH daemon.
    fail2ban.enable = true;
    openssh = {
      enable = true;
      settings.PermitRootLogin = "no";
      allowSFTP = true;
      settings = {
        PasswordAuthentication = false;
      };
    };

    # Nebula Mesh
    nebula.networks."mesh" = {
      key = config.sops.secrets."nebula/server.key".path;
      cert = config.sops.secrets."nebula/server.crt".path;
      ca = config.sops.secrets."nebula/ca.crt".path;
    };

    pcscd.enable = true;
    zfs.autoScrub.enable = true;
  };

  # Environment
  environment = {
    variables = {
      "FLAKE_BRANCH" = "nixos-server";
    };

    # Packages
    systemPackages = with pkgs; [
      python315
      mullvad
      tmux
      nh
      rclone
      bash
      dive
      curl
      jq
      openresolv
      wireguard-tools
      wg-netmanager
      git-crypt
      p7zip
      zfs
      ficsit-cli
      juju
      kubectl
      kubectx
      qemu-utils
      thin-provisioning-tools
    ];
  };

  # Allow unfree packages
  nixpkgs.config.allowUnfree = true;

  programs = {
    fish = {
      enable = true;
      shellAliases = {
        "fcst" = "ficsit-cli";
      };
    };
  };

  # Services
  srvs = {
    incus = {
      enable = true;
      webhook.enable = true;
    };
    media.enable = true;
    nvidia.enable = true;
    satisfactory = {
      enable = false;
      saveDir = "/data/satisfactory";
      modded = {
        enable = true;
        mods = [
          "PEP_Mod"
        ];
      };
    };
    traefik.enable = true;
    about.enable = true;
    opencloud.enable = true;
    dns.enable = true;
    authentik.enable = true;
    valheim.enable = false;
    finance.enable = true;
    windrose = {
      enable = false;
      inviteCode = "windroseghov";
      steamLogin.enable = true;
    };
    discmod.enable = false;
    mattermost.enable = true;
    search.enable = true;
    ai.enable = true;
    vanillaplusplus.enable = false;
    palworld = {
      enable = false;
      launchOptions = "-userperfthreads -UseMultithreadForDS -publiclobby -publicip=129.159.121.119 -port=8211";
    };
    obico = {
      enable = true;
      address = "100.100.0.3";
      gpu = true;
    };
    ownfoil = {
      enable = true;
      gamesDir = "/data/switch";
    };
    jdownloader = {
      enable = false;
      downloadDir = "/data/switch";
      vpn.enable = true;
    };
  };

  virtualisation.docker.enable = true;

  system.stateVersion = "24.11"; # DO NOT CHANGE
}
