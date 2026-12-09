{
  pkgs,
  config,
  lib,
  ...
}:
{
  imports = [
    ./hardware-configuration.nix
    ../common/orangebox.nix
    ../common/scanner.nix
  ];

  # Boot.
  boot = {
    loader = {
      efi.canTouchEfiVariables = true;
      limine = {
        enable = true;
        efiSupport = true;
        maxGenerations = 10;
        secureBoot.enable = true;
        extraEntries = ''
          /Work
          comment: Ubuntu LTS
          protocol: efi
          path: fslabel(UBUNTUBOOT):/EFI/ubuntu/shimx64.efi
        '';
      };
    };
  };

  # Networking
  networking = {
    hostName = "nixos-desktop";
    nftables.enable = true;
    useNetworkd = false;
    useDHCP = false;
    firewall.enable = false;
  };

  systemd.network = {
    enable = true;
    networks = {
      "10-eno1" = {
        matchConfig.Name = "eno1";
        linkConfig.RequiredForOnline = "routable";
        networkConfig.LinkLocalAddressing = "no";
        address = [ "192.168.1.4/24" ];
        routes = [
          { Gateway = "192.168.1.1"; }
        ];
      };
    };
  };

  hardware = {
    xpadneo.enable = true;

    # Bluetooth
    bluetooth = {
      enable = true;
      powerOnBoot = true;
    };

    # Tablet Drivers
    opentabletdriver = {
      enable = true;
      daemon.enable = true;
      blacklistedKernelModules = [
        "hid-uclogic"
        "wacom"
      ];
    };

    # Graphics
    graphics = {
      enable = true;
      enable32Bit = true;
    };
  };

  # xdg
  xdg.portal = {
    enable = true;
    wlr.enable = true;
    config.common.default = "*";
  };

  # Services
  services = {
    flatpak.enable = true;
    dbus.enable = true;
    gnome.gnome-keyring.enable = true;
    fstrim.enable = true;

    # Time
    geoclue2.enable = true;
    timesyncd.enable = true;
    automatic-timezoned.enable = true;

    # Auto login
    getty = {
      autologinUser = "gunnar";
      autologinOnce = true;
    };

    # Pipewire
    pipewire = {
      enable = true;
      alsa.enable = true;
      alsa.support32Bit = true;
      pulse.enable = true;
    };

    # Enable the OpenSSH daemon.
    openssh = {
      enable = true;
      settings.PermitRootLogin = "no";
      allowSFTP = true;
    };

    # Printing
    avahi = {
      enable = true;
      nssmdns4 = true;
    };

    printing = {
      enable = true;
      drivers = [
        pkgs.hplip
        pkgs.gutenprint
      ];
    };

    # Nebula Mesh
    nebula.networks."mesh" = {
      key = config.sops.secrets."nebula/desktop.key".path;
      cert = config.sops.secrets."nebula/desktop.crt".path;
      ca = config.sops.secrets."nebula/ca.crt".path;
    };

    blueman.enable = true;
  };

  # Udev
  boot.initrd.services.udev.rules = ''
    ATTRS{idVendor}=="6964", ATTRS{idProduct}=="0080", MODE="0660", GROUP="users", TAG+="uaccess", TAG+="udev-acl"
  '';
  services.udev = {
    packages = [
      (pkgs.writeTextDir "lib/udev/rules.d/70-switch-rcm.rules" ''
        SUBSYSTEM=="usb", ATTRS{idVendor}=="0955", ATTRS{idProduct}=="7321", MODE="0660", TAG+="uaccess"
      '')
    ];
    extraRules = ''
      ACTION=="add|change", KERNEL=="nvme[0-9]*n[0-9]*", ATTR{queue/scheduler}="bfq"
    '';
  };

  # Security
  security = {
    polkit.enable = true;
    rtkit.enable = true;

    pam.services = {
      swaylock.enableGnomeKeyring = true;
    };

    tpm2 = {
      enable = true;
      pkcs11.enable = true;
      tctiEnvironment.enable = true;
    };
  };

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

  # Programs
  programs = {
    # Enable AppImage support
    appimage = {
      enable = true;
      binfmt = true;
      package = pkgs.appimage-run;
    };

    # Steam
    steam = {
      enable = true;
      extraCompatPackages = with pkgs; [ proton-ge-bin ];
    };

    wireshark.enable = true;
    fish = {
      enable = true;
      interactiveShellInit = ''
        setenv GEMINI_API_KEY $(cat ${config.sops.secrets."gemini".path})
      '';
    };
  };

  # Environment
  environment = {
    loginShellInit = ''[[ "$(tty)" == /dev/tty1 ]] && exec sway'';

    sessionVariables = {
      XDG_SESSION_TYPE = "wayland";
      XDG_CURRENT_DESKTOP = "sway";
      MOZ_ENABLE_WAYLAND = 1;
    };

    systemPackages = with pkgs; [
      pavucontrol
      nh
      tpm2-tss
      nvtopPackages.amd
      android-tools
      sbctl
      python315
      pulseaudio
      easyeffects
      deepfilternet
    ];
  };

  # Systemd
  systemd.user.services = {
    easyeffects = {
      description = "EasyEffects daemon";
      wantedBy = [ "default.target" ];
      after = [ "pipewire.service" ];
      serviceConfig = {
        ExecStart = "${pkgs.easyeffects}/bin/easyeffects --gapplication-service";
        Restart = "on-failure";
      };
    };
  };

  # Allow unfree packages
  nixpkgs.config.allowUnfree = true;

  system.stateVersion = "24.11"; # DO NOT CHANGE
}
