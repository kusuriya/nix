# ============================================================================
# BEAST HOST-SPECIFIC PACKAGES
# ============================================================================
# Gaming/workhorse desktop packages for beast.
# These are NOT installed on other hosts (framey, pve).
#
# Imported by hosts/beast/default.nix via:
#   imports = [ ... ./packages.nix ... ];
# ============================================================================
{ pkgs, pkgs-stable, ... }:
let
  # virt-manager's native Wayland viewer fails to resize win11 under Sway;
  # the same SPICE display works through virt-viewer on XWayland.
  windowsVm = pkgs.writeShellScriptBin "windows-vm" ''
    exec ${pkgs.coreutils}/bin/env GDK_BACKEND=x11 ${pkgs.virt-viewer}/bin/virt-viewer --connect qemu:///session win11 "$@"
  '';
in
{
  environment = {
    systemPackages = with pkgs; [
      # ====================================================================
      # GAMING
      # ====================================================================
      # proton-ge-bin is in programs.steam.extraCompatPackages instead
      # (installing it globally causes buildEnv man-paths merge to fail)
      scx.full # sched-ext CPU scheduler — scx_lavd as default (runtime-switchable)
      (lutris.override { extraPkgs = p: [ p.mangohud ]; }) # Expose MangoHud inside Lutris's FHS environment
      heroic # Epic Games + GOG launcher (native Linux)
      # 51.15 avoids unstable 64.1's Python 3.14 patool test failure.
      # Its old connectivity endpoint returns 522, blocking first-run downloads.
      # Remove this override when the selected Bottles uses a working check.
      (pkgs-stable.bottles.override {
        bottles-unwrapped = pkgs-stable.bottles-unwrapped.overrideAttrs (old: {
          postPatch = (old.postPatch or "") + ''
            substituteInPlace bottles/backend/utils/connection.py \
              --replace-fail \
              'https://ping.usebottles.com' \
              'https://proxy.usebottles.com/repo/components/'
          '';
        });
      })
      azeron-software-appimage # Azeron keypad configuration (upstream AppImage)
      mcpelauncher-ui-qt # Minecraft Bedrock Edition (unofficial Android launcher)
      gamescope # Steam session compositor — micro-compositor for gaming
      mangohud # Vulkan/OpenGL performance overlay for games
      moonlight-qt # Moonlight game/client stream client — low-latency remote desktop

      # ====================================================================
      # GPU / MONITORING
      # ====================================================================
      amdgpu_top # GPU process monitor (AMD)
      radeontop # AMD GPU utilization (terminal)
      vulkan-tools # Vulkan diagnostics (vulkaninfo)
      mesa-demos # OpenGL info (glxinfo) + demos (glxgears)
      v4l-utils # Video4Linux tools — v4l2-ctl for camera detection
      pipewire.jack # pw-jack wrapper for explicit PipeWire JACK clients
      gst_all_1.gstreamer # GStreamer framework
      gst_all_1.gst-plugins-base # GStreamer base plugins
      gst_all_1.gst-plugins-good # GStreamer good plugins
      gst_all_1.gst-plugins-bad # GStreamer bad plugins — vp8enc, rtpvp8pay

      # ====================================================================
      # VIRTUALIZATION (non-passthrough)
      # ====================================================================
      podman-compose # Provider for `podman compose` (Podman itself is enabled in modules/core)
      virt-manager # libvirt GUI — manage VMs (QEMU/KVM)
      virt-viewer # SPICE/VNC viewer — connect to VM displays
      windowsVm # "windows-vm" command for Wofi's run mode
      (makeDesktopItem {
        name = "windows-vm";
        desktopName = "Windows VM";
        comment = "Open win11 with working SPICE auto-resize under Sway";
        exec = "${windowsVm}/bin/windows-vm";
        icon = "computer";
        categories = [ "System" ];
        terminal = false;
      })
      winboat # Windows apps via a containerized VM; use beast's existing Podman setup
      swtpm # Software TPM — for Windows 11 VMs
      OVMF # UEFI firmware for VMs

      # ====================================================================
      # DESKTOP / GUI
      # ====================================================================
      vscode # VS Code editor
      (chromium.override {
        enableWideVine = true;
      }) # Chromium — daily driver, dev tools (Widevine DRM enabled)
      vivaldi # Browser (primary — matches framey's default)
      firefox # Firefox browser
      floorp-bin # Floorp browser — upstream binary package (Floorp 12+)
      hermes-desktop # Hermes Desktop — nixpkgs electron wrapper
      bitwarden-desktop # Bitwarden vault desktop app
      bitwarden-cli # bw command-line vault client
      orca-slicer-appimage # AppImage runtime avoids Bambu network plug-in ABI crashes on NixOS
      veilamp-appimage # Upstream P2P audio player with a NixOS AppImage runtime
      curseforge-appimage # CurseForge standalone Linux AppImage
      tmog-appimage # TMOG task manager (upstream AppImage)
      inkscape # Vector graphics editor — SVG, logos, diagrams
      gimp # Raster graphics editor — image editing and photo manipulation
      obsidian # Note-taking / knowledge base
      trilium-desktop # Trilium Notes — hierarchical note-taking desktop app
      libreoffice # Office suite — docs, spreadsheets, presentations
      gnucash # Personal and small-business double-entry accounting
      homebank # Household spending, budgets, and financial reports
      actual-client # Actual Budget desktop app; sync server configured separately
      kmymoney # KDE personal finance manager with double-entry accounting
      discord # Communities, dev servers
      element-desktop # Matrix client — encrypted messaging
      fractal # GNOME Matrix client
      signal-desktop # Secure messaging
      nemo # File manager (Cinnamon's — lightweight GTK)
      unzip # Archive extraction (common desktop need)
      dig # DNS lookup tool
      whois # WHOIS client
      iotop # I/O monitoring
      lm_sensors # Hardware sensors (temperatures, fan speeds)
      python3 # Python 3 with pip
      python3Packages.pygobject3 # Python GTK bindings — for tray apps
      libayatana-appindicator # AppIndicator library — tray icons in Sway+Waybar
      uv # Fast Python package manager (Rust)
      lazygit # TUI for git — staging hunks, cherry-pick, interactive rebase
      codex # OpenAI Codex CLI — AI coding agent in the terminal
      entr # Lightweight file watcher — `ls *.py | entr pytest`
      watchexec # File watcher — `watchexec -e py -- pytest`
      gnome-connections # GNOME remote desktop client — RDP and VNC
      remmina # Remote desktop client — RDP, VNC, SSH, SPICE
      tigervnc # Dedicated VNC viewer — connect to macOS Screen Sharing and VNC servers
      # NoMachine 9.5.7 source URL redirects to HTML, not the tarball; defer until upstream fixes it.
      (freerdp.overrideAttrs (old: {
        cmakeFlags = old.cmakeFlags ++ [ (pkgs.lib.cmakeBool "CHANNEL_RDPECAM_CLIENT" true) ];
      })) # xfreerdp with camera redirection (MS-RDPECAM) — RDP, GRD-compatible

      # ====================================================================
      # AUDIO / VOICE RECORDING
      # ====================================================================
      tenacity # Multi-track audio editor/recorder — voiceovers, podcasting

      # ====================================================================
      # AGENTIC ENGINEERING / DEV TOOLCHAIN
      # ====================================================================
      # The agent is only as reliable as the tools it can reach. This block
      # gives AI coding agents (codex, claude-code, opencode) the surface
      # they need to (1) operate the full dev loop — PRs, builds, tests —
      # and (2) self-verify output before handing it back to a human.
      #
      # python3 + uv are already in DESKTOP / GUI above; direnv is wired
      # through home-manager. Not duplicating any of them.
      gh # GitHub CLI — agents open/list/merge PRs without a human handoff
      claude-code # Anthropic's agentic CLI — third AI lane alongside codex + the VS Code ext
      opencode # OpenCode — Go-based, MCP-native agentic CLI; lightweight alt to claude-code
      nodejs_22 # Node 22 LTS — JS/TS runtime; web tasks, MCP servers, npm tooling
      go # Go toolchain — Go projects + Go-based CLIs (opencode, tfsec, etc.)
      rustup # Rust toolchain manager — preferred over rustc/cargo for multi-version projects
      pkgs-stable.pipx # 1.7.1: unstable 1.14.0 tests are incompatible with pytest 9
      actionlint # GitHub Actions workflow linter — catches YAML/syntax bugs before CI does
      tflint # Terraform linter — catches provider/version issues in HCL
      devenv # Per-project dev shells — gives agents a reproducible env per repo (direnv-driven)
      # Unstable's hadolint 2.15.1 pulls language-docker 16.0.0, whose
      # Cabal time bound rejects the bundled GHC dependency. Keep the linter
      # on the existing stable pin until the unstable dependency builds again.
      pkgs-stable.hadolint
      pi-coding-agent # Mario Zechner's pi — minimal, AGENTS.md-aware, skills/extensions-driven CLI
    ];
  };
}
