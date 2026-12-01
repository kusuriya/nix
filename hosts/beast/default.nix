{ inputs
, lib
, pkgs
, self
, ...
}:

{
  imports = [
    ./hardware-configuration.nix
    ./disko.nix
    ./packages.nix
    ../../modules/core
    ../../modules/kernel/latest
    ../../modules/desktop/sway

    ../../modules/desktop/sysctl
    ../../modules/desktop/btrfs-snapshots
    ../../modules/desktop/dozer-mounts
    ../../modules/desktop/virtualization
    ../../pkgs/rd560
    inputs.disko.nixosModules.disko
    # Hardware modules are imported via flake.nix extraModules — no duplicate here
  ];

  nixpkgs = {
    config = {
      allowUnfree = true;
      # Lutris's FHS environment still needs GTK 2 for legacy games/runners.
      # Keep the deprecation visible without allowing unrelated broken packages.
      problems.handlers."gtk+".broken = "warn";
      permittedInsecurePackages = [
        "electron-27.3.11"
        "electron-39.8.10"
      ];
    };
    overlays = [
      self.overlays.unstable-packages
      self.overlays.custom-packages
      self.overlays.pi-packages
      (final: prev: {
        # Lutris 0.5.23 includes the RRScreen fallback; reapplying the backport
        # fails patchPhase. Keep it for hosts still on an older local lock.
        lutris-unwrapped =
          if lib.versionOlder prev.lutris-unwrapped.version "0.5.23" then
            prev.lutris-unwrapped.overrideAttrs
              (old: {
                patches = (old.patches or [ ]) ++ [
                  (final.fetchpatch {
                    name = "fix-GnomeDesktop-AttributeError.patch";
                    url = "https://github.com/lutris/lutris/commit/fd91646fbae9b0f7ce90fb5d7dda34e8f13856fe.patch";
                    hash = "sha256-FCIEawp58JR9ImsFod2TMvWdXo2PmBi+4eoJz7rgcMo=";
                  })
                ];
              })
          else prev.lutris-unwrapped;

        # The Rust hook requires system libraries omitted by Codex 0.167.0's recipe.
        codex = prev.codex.overrideAttrs (old: {
          buildInputs = (old.buildInputs or [ ]) ++ [
            final.zstd
            final.aws-lc
            final.oniguruma
            final.sqlite
          ];
        });
      })
    ];
  };

  nix =
    let
      flakeInputs = lib.filterAttrs
        (_: lib.isType "flake")
        inputs;
    in
    {
      settings = {
        allowed-users = [ "kusuriya" "root" ];
        trusted-users = [ "kusuriya" "root" ];
        nix-path = lib.mapAttrsToList (n: _: "${n}=flake:${n}") flakeInputs;

        # pi.cachix.org + nix-community.cachix.org host the pi-coding-agent binary
        # and its Bun toolchain. Without these, the first build pulls 200MB+ of
        # node_modules from source. See inputs.pi.nix `nixConfig` for the public
        # keys (trusted via --accept-flake-config or the lines below).
        extra-substituters = [
          "https://pi.cachix.org"
          "https://nix-community.cachix.org"
        ];
        extra-trusted-public-keys = [
          "pi.cachix.org-1:lGeoGJaZ5ZDabuRzkcD5EBTNnDM4HJ1vqeOxlWk1Flk="
          "nix-community.cachix.org-1:mB9FSh9qf2dCimDSUo8Zy7bkq5CX+/rkCWyvRCYg3Fs="
        ];
      };
      # gc and experimental-features are handled by modules/core/nix.nix
      registry = lib.mapAttrs (_: flake: { inherit flake; }) flakeInputs;
    };

  system = {
    autoUpgrade = {
      enable = true;
      flake = inputs.self.outPath;
      flags = [ "-L" ];
      allowReboot = false;
      dates = "weekly";
      randomizedDelaySec = "45min";
      rebootWindow.lower = "00:01";
      rebootWindow.upper = "05:00";
      persistent = true;
    };
  };

  systemd.settings.Manager = {
    # Wine esync needs a higher file-descriptor limit; see the NixOS Lutris wiki.
    DefaultLimitNOFILE = 524288;
    # Hardware watchdog — auto-reboot if system hangs
    RuntimeWatchdogSec = "30s";
  };

  # The multi-device btrfs pool placed /swapfile across devices, so swapon
  # failed. Use compressed RAM swap instead; no disk-backed swap or hibernation.
  swapDevices = [ ];
  zramSwap = {
    enable = true;
    memoryPercent = 50;
    algorithm = "zstd";
  };

  # Bootloader — plain systemd-boot, no Secure Boot
  boot = {
    loader = {
      systemd-boot = {
        enable = true;
        configurationLimit = 7;
      };
      efi.canTouchEfiVariables = true;
    };
    initrd = {
      compressor = "zstd";
      luks.devices = { };
    };
    kernelParams = [ "quiet" "audit=1" ];
    # TPM disabled in UEFI firmware — fixing boot issues
    # Kernel modules blacklisted as belt-and-suspenders
    extraModprobeConfig = ''
      blacklist tpm_crb
      blacklist tpm_tis
    '';
    plymouth.enable = true;
    binfmt.registrations.appimage = {
      wrapInterpreterInShell = false;
      interpreter = "${pkgs.appimage-run}/bin/appimage-run";
      recognitionType = "magic";
      offset = 0;
      mask = ''\xff\xff\xff\xff\x00\x00\x00\x00\xff\xff\xff'';
      magicOrExtension = ''\x7fELF....AI\x02'';
    };
  };

  # --- AMD Radeon RX 9070 XT (RDNA 4) — primary GPU ---
  hardware = {
    bluetooth.enable = true;
    keyboard.qmk.enable = true;
    enableRedistributableFirmware = true;
    graphics = {
      enable = true;
      enable32Bit = true;
      extraPackages = with pkgs; [
        libva
        libva-vdpau-driver
        libvdpau-va-gl
      ];
    };
  };

  networking = {
    hostName = "beast";
    networkmanager.enable = true;
    firewall = {
      enable = true;
      allowPing = true;
      # PulseAudio TCP tunnel (Ubuntu audio → beast speakers)
      # GStreamer TCP camera stream (beast cam → Ubuntu)
      allowedTCPPorts = [ 4713 5000 ];
      # KDE Connect
      allowedTCPPortRanges = [{ from = 1714; to = 1764; }];
      allowedUDPPortRanges = [{ from = 1714; to = 1764; }];
      # SSH on Tailscale interface only
      interfaces.tailscale0 = {
        allowedTCPPorts = [ 22 ];
      };
    };
  };

  xdg = {
    portal = {
      enable = true;
      wlr.enable = true;
      extraPortals = [ pkgs.xdg-desktop-portal-gtk ];
    };
    mime = {
      enable = true;
      defaultApplications = {
        "text/html" = lib.mkForce "firefox.desktop";
        "x-scheme-handler/http" = lib.mkForce "firefox.desktop";
        "x-scheme-handler/https" = lib.mkForce "firefox.desktop";
        "x-scheme-handler/about" = "firefox.desktop";
        "x-scheme-handler/unknown" = "firefox.desktop";
      };
    };
  };

  security = {
    rtkit.enable = true;
    sudo = {
      wheelNeedsPassword = true;
      extraConfig = ''
        Defaults timestamp_timeout=240
      '';
    };
    audit.enable = true;
    auditd.enable = true;
    apparmor = {
      enable = true;
      killUnconfinedConfinables = true;
    };
    tpm2.enable = false;
    # QEMU security wrapper — cap_net_admin for bridged VM networking
    wrappers.qemu-system-x86_64 = {
      source = "${pkgs.qemu_full}/bin/qemu-system-x86_64";
      owner = "root";
      group = "kvm";
      permissions = "0755";
      capabilities = "cap_net_admin+ep";
    };
    pam = {
      # Match the manager limit for kusuriya's login sessions (Wine esync).
      loginLimits = [{
        domain = "kusuriya";
        type = "hard";
        item = "nofile";
        value = "524288";
      }];
      services = {
        greetd = {
          enableGnomeKeyring = true;
        };
        login = {
          enableGnomeKeyring = true;
          fprintAuth = false;
        };
      };
    };
  };

  services = {
    flatpak.enable = true;
    libinput = {
      enable = true;
      touchpad = {
        tapping = true;
        disableWhileTyping = true;
        clickMethod = "clickfinger";
      };
    };

    # Sway-only — no Plasma6
    xserver = {
      enable = true;
      xkb = {
        layout = "us";
        variant = "";
      };
    };

    openssh.enable = true;

    tailscale = {
      enable = true;
      useRoutingFeatures = "client";
      interfaceName = "tailscale0";
    };

    avahi = {
      enable = true;
      nssmdns4 = true;
      nssmdns6 = true;
      openFirewall = true;
      settings.server = {
        use-ipv6 = true;
        use-ipv4 = true;
        browse-domains = [ "local" ];
      };
    };

    fwupd.enable = true;
    udev = {
      # Active-seat access for the keypad and its firmware-update bootloader.
      packages = [ pkgs.via pkgs.azeron-software-appimage ];
      extraRules = ''
        # Set scheduler for NVMe
        ACTION=="add|change", KERNEL=="nvme[0-9]n[0-9]", ATTR{queue/scheduler}="none"
        # Set scheduler for SSD
        ACTION=="add|change", KERNEL=="sd[a-z]|mmcblk[0-9]*", ATTR{queue/rotational}=="0", ATTR{queue/scheduler}="mq-deadline"
      '';
    };

    printing = {
      enable = true;
      drivers = [
        pkgs.epson-escpr # EcoTank ET-2803 uses the ET-2800 Series ESC/P-R driver
        pkgs.gutenprint
        pkgs.gutenprintBin
        pkgs.hplipWithPlugin
        pkgs.canon-cups-ufr2
      ];
    };

    pipewire = {
      enable = true;
      alsa.enable = true;
      pulse.enable = true;
      # JACK clients use `pw-jack <command>` instead of a global LD_LIBRARY_PATH.
      wireplumber.enable = true;
    };

    # Samba — minimal share config for file sharing
    samba = {
      enable = true;
      openFirewall = true;
      settings = {
        "global" = {
          "workgroup" = "CORRUPTED";
          "server string" = "BEAST";
          "netbios name" = "BEAST";
          "security" = "user";
          "guest account" = "nobody";
        };
        "beast-share" = {
          path = "/home/kusuriya/shared";
          browseable = "yes";
          "read only" = "no";
          "guest ok" = "no";
          "create mask" = "0644";
          "directory mask" = "0755";
        };
      };
    };
  };

  # Auto-load PulseAudio TCP module at startup (Ubuntu audio → beast speakers)
  systemd.user.services.pipewire-pulse-tcp = {
    description = "PulseAudio TCP tunnel listener for remote audio";
    after = [ "pipewire-pulse.service" ];
    wantedBy = [ "default.target" ];
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
      ExecStart = "${pkgs.pulseaudio}/bin/pactl load-module module-native-protocol-tcp listen=0.0.0.0";
      ExecStop = "${pkgs.pulseaudio}/bin/pactl unload-module module-native-protocol-tcp";
    };
  };

  # Create the Samba share directory at boot
  systemd.tmpfiles.settings."10-beast-shared"."/home/kusuriya/shared".d = {
    user = "kusuriya";
    group = "users";
    mode = "0755";
  };

  programs = {
    nix-ld.enable = true;
    corectrl.enable = true;
    _1password-gui = {
      enable = true;
      polkitPolicyOwners = [ "kusuriya" ];
    };
    dconf.enable = true;
    steam = {
      enable = true;
      extraCompatPackages = [ pkgs.proton-ge-bin ];
      remotePlay.openFirewall = true;
      localNetworkGameTransfers.openFirewall = true;
    };
  };

  # sched-ext CPU scheduler — loads scx_lavd BPF scheduler at boot
  systemd.services.scx = {
    description = "sched-ext CPU Scheduler (scx_lavd)";
    wantedBy = [ "multi-user.target" ];
    after = [ "sysinit.target" ];
    serviceConfig = {
      Type = "simple";
      ExecStart = "${pkgs.scx.rustscheds}/bin/scx_lavd";
      Restart = "on-failure";
      RestartSec = 5;
    };
  };

  # Keep browser defaults host-scoped; shared Home Manager defaults serve framey too.
  home-manager.users.kusuriya = {
    home.sessionVariables.BROWSER = "firefox";
    xdg.mimeApps.defaultApplications = {
      "text/html" = lib.mkForce [ "firefox.desktop" ];
      "x-scheme-handler/http" = lib.mkForce [ "firefox.desktop" ];
      "x-scheme-handler/https" = lib.mkForce [ "firefox.desktop" ];
      "x-scheme-handler/about" = [ "firefox.desktop" ];
      "x-scheme-handler/unknown" = [ "firefox.desktop" ];
    };
  };

  environment = {
    etc = {
      "1password/custom_allowed_browsers" = {
        text = ''
          vivaldi-bin
        '';
        mode = "0644";
      };
    };
    sessionVariables = {
      # mkForce: home-manager's neovim module auto-sets VISUAL/EDITOR to nvim.
      # We override: nvim is the TTY/SSH editor, code is the GUI editor.
      NIXOS_OZONE_WL = "1";
      EDITOR = lib.mkForce "nvim";
      VISUAL = lib.mkForce "code";
      BROWSER = "firefox";
    };
  };

  system.stateVersion = "24.05";
}
