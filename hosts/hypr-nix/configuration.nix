{ config, lib, pkgs, inputs, ... }:

{
  imports = [
    ./hardware-configuration.nix

    # MACHINE-SPECIFIC — remove this line on a different computer.
    # Everything unique to "sys76" (System76 Serval WS: NVIDIA/Intel hybrid
    # graphics, System76 vendor support, Raptor Lake microcode, VA-API) is
    # quarantined in this one file so the rest of this config stays portable.
    # A new machine gets its own hardware-<name>.nix; nothing else changes.
    ./hardware-sys76.nix

    # Crash capture. Arms the hard lockup detector, panics (and so writes
    # to pstore) instead of freezing silently, and uses the hardware
    # watchdog to auto-reboot a wedged machine. Added after the unexplained
    # hard freeze of 2026-08-17, which left no evidence because nothing was
    # configured to record one. Portable — nothing in it is sys76-specific
    # except the iTCO watchdog, which is present on any Intel platform.
    ./crash-diagnostics.nix

    # Steam + the 32-bit graphics/audio stack it needs, plus gamemode and
    # gamescope. Self-contained: delete this line and the desktop is
    # untouched. Portable — the only machine-specific concern (PRIME offload
    # means games need `nvidia-offload %command%` in their launch options) is
    # documented in prose there, not configured.
    ./gaming.nix

    # Unstable update groups — each on its own nixos-unstable input, so one
    # group updates without moving the rest. This replaced the global
    # `pkgs.unstable` overlay; see
    # context-v/plans/Split-Unstable-into-Update-Groups.md.
    ./unstable/agent-harnesses.nix
    ./unstable/terminal-tools.nix
    ./unstable/js-chain.nix
    ./unstable/python-chain.nix
    ./unstable/cloud-clis.nix
    ./unstable/dbs.nix

    # Applications on their own update schedule (own flake input each).
    ./applications/browsers.nix
  ];

  ####################################################################
  # Boot / bootloader
  ####################################################################
  boot.loader.systemd-boot.enable = true;
  boot.loader.efi.canTouchEfiVariables = true;
  # Keep enough generations in the boot menu to roll back after a bad
  # update — this is the actual fix for "the machine rotted because I
  # didn't update it often enough": every switch is a new, bootable,
  # rollback-able generation instead of an in-place mutation.
  boot.loader.systemd-boot.configurationLimit = 15;

  # Memtest86+ as a systemd-boot menu entry — no USB stick needed.
  #
  # 2026-11-28 18:15: kernel oops in i915_gem_do_execbuffer+0x194. The
  # code bytes in the oops read `b9 09 00 00 10` (mov $0x10000009,%ecx);
  # the same instruction in i915.ko on disk is `b9 09 00 00 00`
  # (mov $0x9,%ecx). One bit flipped in read-only kernel text sitting in
  # RAM, which turned a 72-byte memset into a 2 GiB one that ran off the
  # end of the kernel stack. Four minutes earlier rustc took a GPF inside
  # libLLVM under the same load. That is hardware (RAM, or the
  # i9-14900HX's memory path), not a software regression. Run this
  # entry overnight to separate DIMM from CPU.
  boot.loader.systemd-boot.memtest86.enable = true;

  # Intel iGPU (Raptor Lake, i915) — Panel Self Refresh OFF.
  #
  # 2026-11-28: the iGPU's GuC died ("GUC: Crash dump notification" ->
  # "GPU HANG: ecode 12:0:00000000" -> "Resetting chip for dead GuC") and the
  # reset aborted Hyprland mid-frame (hyprlandCrashReport2525.txt; the Nov 3
  # report has the identical stack). The earlier hard freeze that night left
  # no record at all, likely the same hang going further.
  #
  # PSR is the most common trigger for these i915 hangs on laptop panels, and
  # this is the smallest, most reversible first step. Cost: slightly higher
  # idle power draw. If hangs continue, the next step is moving the iGPU to the
  # `xe` driver (i915.force_probe=!a788 xe.force_probe=a788). Lists merge, so
  # this sits alongside nmi_watchdog=1 from ./crash-diagnostics.nix.
  #
  # GuC submission OFF (i915.enable_guc=2: load HuC, schedule with execlists).
  #
  # 2026-11-28 16:54 and 23:07: the same dead-GuC hang twice more with PSR
  # already off, both while Civ7 ran on the NVIDIA card. Hyprland runs on the
  # iGPU, and every offloaded frame is copied through it, so a GuC reset
  # takes the whole session down (Hyprland aborts in
  # CGLFramebuffer::internalAlloc). It isn't load-related: a fresh, tiny
  # game hit it too.
  #
  # i915 turns GuC submission on by default for Raptor Lake-S (this chip,
  # 8086:a788) but leaves its near-twin Alder Lake-S on execlists with HuC
  # only. enable_guc=2 puts this chip on that execlist path, so a GuC crash
  # can't take the desktop down. HuC still loads, so video decode is
  # unaffected. To undo: drop the parameter. If hangs continue anyway, the
  # xe driver above is next.
  boot.kernelParams = [ "i915.enable_psr=0" "i915.enable_guc=2" ];

  ####################################################################
  # Networking
  ####################################################################
  networking.hostName = "hypr-nix"; # CHANGE ME if you want a different hostname
  networking.networkmanager.enable = true;

  # Broad firmware coverage (Wi-Fi/Bluetooth chipsets on laptops frequently
  # need non-free firmware blobs to be recognized as a device at all —
  # this is almost certainly why Wi-Fi disappeared on the vanilla install).
  hardware.enableAllFirmware = true;
  hardware.enableRedistributableFirmware = true;

  # CHANGE ME — pick your real time zone (`timedatectl list-timezones`).
  time.timeZone = "America/Chicago";
  i18n.defaultLocale = "en_US.UTF-8";
  console.keyMap = "us";

  ####################################################################
  # Users
  ####################################################################
  users.users.mps = {
    isNormalUser = true;
    description = "mps";
    # "gamemode" is the one that isn't obvious. GameMode's polkit rule grants
    # the cpugovctl/gpuclockctl helpers to `subject.isInGroup("gamemode")` and
    # nobody else; the NixOS module creates that group but deliberately leaves
    # it empty, so membership is opt-in and this line is the opt-in. Without
    # it gamemoded registers the game, sets I/O priority, then asks polkit to
    # switch the CPU governor to performance and is told "Not authorized" —
    # which it logs and nothing else surfaces. The governor stays on powersave
    # for the whole session. See gaming.nix; that file supplies the library,
    # this line supplies the permission, and both are needed.
    extraGroups = [ "networkmanager" "wheel" "video" "input" "audio" "docker" "gamemode" ];
    # fish, not bash. Everything in home.nix's shell config — the starship
    # prompt, and the ls/cat/upd/gc/rollback aliases — is written for fish
    # only, so a bash login silently got none of it. The starship prompt also
    # needs fish for `right_format`; bash has no right-hand prompt, so the
    # git block would just not render there.
    shell = pkgs.fish;
  };
  # Must stay enabled at system level, not just in home-manager: this is what
  # registers fish in /etc/shells (a login shell missing from that list is
  # rejected) and installs the system-wide completions.
  programs.fish.enable = true;

  # The single largest source of local compilation on this machine. Fish
  # generates a completion derivation from man pages for EVERY package in the
  # system path — measured at 349 of the 575 derivations (61%) a nixpkgs bump
  # rebuilds. They can never be substituted from cache.nixos.org because they
  # are a function of this machine's specific package set, so Hydra has never
  # built them and never will.
  #
  # What is lost: man-page-derived completions for tools that ship no native
  # fish completions. Fish's own built-in completions, and completions shipped
  # by packages themselves, are unaffected. Flip back to true if a command you
  # use often stops completing its flags.
  programs.fish.generateCompletions = false;

  ####################################################################
  # Docker — enabled as a SERVICE, not just a package. This one line sets up
  # the daemon, the `docker` CLI, containerd (bundled — no separate install),
  # the socket + systemd units, and the `docker compose` plugin. The `docker`
  # group added to the user above lets you run docker without sudo.
  # (docker-desktop is NOT in nixpkgs and is redundant on Linux — the engine is
  # native here, no VM. Use `lazydocker`/`portainer` if you want a GUI later.)
  ####################################################################
  virtualisation.docker.enable = true;

  # Portainer isn't a package — it's a container. Run it declaratively as a
  # systemd-managed OCI container (starts on boot). Web UI at https://localhost:9443
  # (first visit: create an admin user). It mounts the docker socket to manage
  # the local engine, and a named volume for its own data.
  virtualisation.oci-containers = {
    backend = "docker";
    containers.portainer = {
      image = "portainer/portainer-ce:latest";
      autoStart = true;
      ports = [ "9443:9443" ];
      volumes = [
        "/var/run/docker.sock:/var/run/docker.sock"
        "portainer_data:/data"
      ];
    };
  };

  ####################################################################
  # Hyprland — the whole point of this machine
  ####################################################################
  programs.hyprland = {
    enable = true;
    withUWSM = true; # recommended launch path; integrates with systemd/greetd
    xwayland.enable = true;
  };

  # Electron apps (Obsidian, VS Code/Windsurf, Discord, etc.) render via
  # native Wayland instead of falling back to XWayland.
  environment.sessionVariables.NIXOS_OZONE_WL = "1";

  # Screensharing (matches xdg-desktop-portal-hyprland from the Hyprland
  # NixOS module) + a GTK portal for file pickers in non-GTK apps.
  xdg.portal = {
    enable = true;
    extraPortals = [ pkgs.xdg-desktop-portal-gtk ];
  };

  # Login manager: SDDM (graphical), shared by both desktops. SDDM lists every
  # installed session at login, so you choose KDE Plasma *or* Hyprland on a
  # per-login basis — this is what makes the dual-desktop setup switchable.
  # (Swapped in for the original greetd+tuigreet, which was hardcoded to launch
  # only Hyprland; NixOS permits just one display manager at a time.)
  services.xserver.enable = true;
  services.displayManager.sddm.enable = true;

  # This panel is 4K (3840x2160). SDDM's greeter has no scaling by default, so
  # the session picker renders at ~half the size you can comfortably read — the
  # reason Hyprland "wasn't offered" (it was listed, just microscopic). Doubling
  # the Qt font DPI (96 -> 192, i.e. 2x) makes the greeter legible on HiDPI.
  # Bump/lower this one number to taste (144 = 1.5x, 168 = 1.75x).
  systemd.services.display-manager.environment.QT_FONT_DPI = "192";

  # Land in Hyprland by default instead of Plasma. You can still switch to
  # "Plasma" at the (now-readable) SDDM session picker on any given login.
  # "hyprland-uwsm" matches withUWSM = true above (the recommended launch path);
  # use "hyprland" for the plain session.
  services.displayManager.defaultSession = "hyprland-uwsm";

  # KDE Plasma 6 — kept alongside Hyprland as a full fallback desktop. If
  # Hyprland ever misbehaves, log out and pick "Plasma" at the SDDM screen: no
  # reboot or rollback required. The Hyprland home-manager config (waybar,
  # wofi, mako, etc.) simply stays idle while you're in a Plasma session.
  services.desktopManager.plasma6.enable = true;

  # Needed so the home-manager dconf "prefer-dark" setting (and gsettings in
  # general) applies in the Hyprland session too, not only under Plasma.
  programs.dconf.enable = true;

  # 1Password — dedicated modules (not just the plain package) so the GUI's
  # polkit unlock prompt and browser-integration socket actually work.
  programs._1password.enable = true;
  programs._1password-gui = {
    enable = true;
    polkitPolicyOwners = [ "mps" ];
  };

  security.polkit.enable = true;
  # hyprpolkitagent — the actively-maintained Qt/QML polkit agent from the Hypr
  # ecosystem (garuda-hyprland-config used polkit-gnome, unmaintained upstream),
  # started from Hyprland's exec-once in home.nix. Installed via the single
  # environment.systemPackages list below (defining that option twice in one
  # module is an evaluation error, so it lives with the rest of the packages).

  ####################################################################
  # Graphics
  ####################################################################
  # NOTHING below this comment is required to install or boot. This one
  # line is the entire hardware-specific graphics requirement:
  hardware.graphics.enable = true;
  #
  # It gets you a working desktop on ANY GPU vendor with zero branching:
  #   - Intel/AMD: mesa handles it directly.
  #   - NVIDIA: the in-kernel `nouveau` driver (open-source, ships in the
  #     kernel already) drives the display with no extra config.
  # This is why you don't need to know your GPU before installing — the
  # generic path just works. `nixos-generate-config` also auto-detects an
  # NVIDIA card via lspci during install and drops a commented hint into
  # hardware-configuration.nix if it finds one, as a second confirmation.
  #
  # The blocks below are a purely OPTIONAL later upgrade — proprietary
  # NVIDIA driver for better 3D/power performance than nouveau. Nothing
  # forces this decision now: get to a first successful boot, then run
  #   lspci -k | grep -A2 -E "(VGA|3D)"
  # on the running system (or from the live USB before you ever touch the
  # disk — see README "Identify hardware" step) and uncomment if relevant.

  # -- Confirmed: Intel + NVIDIA hybrid laptop (Optimus-style). Nouveau will
  # drive the display out of the box with zero config below — this block is
  # the optional upgrade to the proprietary driver + PRIME offload (iGPU
  # drives the internal panel full-time; NVIDIA wakes up only for apps you
  # explicitly launch on it — better battery life than discrete-only mode).
  #
  # Two bus IDs are the only genuinely hardware-specific values left, and
  # the SAME `lspci -k | grep -A2 -E "(VGA|3D)"` from the README gives you
  # both in one shot, e.g.:
  #   00:02.0 VGA compatible controller: Intel Corporation ...   -> PCI:0:2:0
  #   01:00.0 3D controller: NVIDIA Corporation ...              -> PCI:1:0:0
  # (bus:device.function in lspci -> "PCI:bus:device:function", each in decimal)
  #
  # services.xserver.videoDrivers = [ "nvidia" ];
  # hardware.nvidia = {
  #   modesetting.enable = true; # also enables early KMS (nixpkgs default post-535)
  #   open = true; # open kernel module — required on 50-series, recommended Turing+
  #   nvidiaSettings = true;
  #   powerManagement.enable = true; # correct suspend/resume on hybrid laptops
  #   package = config.boot.kernelPackages.nvidiaPackages.stable;
  #   prime = {
  #     offload.enable = true;
  #     offload.enableOffloadCmd = true; # adds a `nvidia-offload <cmd>` wrapper
  #     intelBusId = "PCI:CHANGE:ME:0";
  #     nvidiaBusId = "PCI:CHANGE:ME:0";
  #   };
  # };
  #
  # NOTE: an earlier version of this comment said to add "LIBVA_DRIVER_NAME,
  # nvidia" and "__GLX_VENDOR_LIBRARY_NAME,nvidia" to home/mps/home.nix's
  # hyprland `env` list. Both halves of that were wrong:
  #   - home.nix's `wayland.windowManager.hyprland` is DISABLED (dead
  #     reference). The live config is hyprland.conf in the Stow repo
  #     ~/nix-hypr-dotfiles, edited via the ~/.config/hypr symlink.
  #   - Those two vars are wrong for PRIME *offload* anyway — they would
  #     break Intel VA-API and force every app onto the dGPU. See the long
  #     explanation in hardware-sys76.nix.

  ####################################################################
  # Audio / Bluetooth
  ####################################################################
  security.rtkit.enable = true;
  services.pipewire = {
    enable = true;
    alsa.enable = true;
    # alsa.support32Bit is NOT set here — it is turned on by gaming.nix, which
    # is where the thing that needs it (Steam/Proton, whose client and many
    # games are 32-bit) is declared. The cost noted when this was first left
    # off still stands and is restated there: it drags i686 builds of the
    # audio stack into every update, and Hydra's thin i686 coverage means some
    # of those miss the binary cache and compile locally. Removing ./gaming.nix
    # from the imports above reverts this to off with no edit needed here.
    pulse.enable = true;
    wireplumber.enable = true;
  };
  hardware.bluetooth.enable = true;
  hardware.bluetooth.powerOnBoot = true;
  services.blueman.enable = true;

  ####################################################################
  # Filesystem services / peripherals
  ####################################################################
  services.gvfs.enable = true; # Thunar network/trash/mtp support
  services.udisks2.enable = true;
  services.fwupd.enable = true; # firmware updates — useful on laptops
  services.printing.enable = true;

  ####################################################################
  # Fonts (nerd fonts feed waybar/wofi glyphs + the custom/* icon modules)
  ####################################################################
  fonts.packages = with pkgs; [
    noto-fonts
    noto-fonts-color-emoji
    nerd-fonts.jetbrains-mono
    nerd-fonts.symbols-only
  ];

  ####################################################################
  # System-wide packages
  # (User-facing app *configuration* — hyprland.conf, waybar, wofi, mako,
  # fish, starship — lives in home/mps/home.nix. This list is base
  # binaries + the handful of GUI apps that were bound to function keys
  # in the old hyprland.conf.)
  ####################################################################
  nixpkgs.config.allowUnfree = true; # needed for warp-terminal, vscode, etc.

  # Packages from nixos-unstable come from the update groups in ./unstable/
  # (imported above), each on its own flake input. They replaced the global
  # `pkgs.unstable` overlay on 2026-11-28. Stable still owns everything that
  # boots the machine (kernel, NVIDIA driver, 32-bit Steam stack).

  environment.systemPackages = with pkgs; [
    git
    gh
    curl
    wget
    killall
    unzip
    # claude-code: ./unstable/agent-harnesses.nix (own update group).
    stow            # GNU Stow — manages the ~/nix-hypr-dotfiles symlink farm

    # Container tooling / GUIs (Docker engine itself is the service above)
    lazydocker      # terminal UI for docker
    podman-desktop  # desktop GUI (manages the docker socket too)

    # Dev tools (were `nix profile install`-ed; now declarative)
    # jujutsu, superfile, nushell, atuin: ./unstable/terminal-tools.nix
    helix           # `hx` — modal terminal editor
    nvd             # nix closure diff (used by the update-preview ritual)
    vscode          # VS Code (unfree; allowUnfree is set below)
    # pnpm: ./unstable/js-chain.nix.  uv: ./unstable/python-chain.nix.
    python3         # interpreter + stdlib. `uv` above manages project envs and
                    # can even fetch its own interpreters, but neither of those
                    # puts a plain `python3` on PATH — which is what an ad-hoc
                    # script (or an agent writing one) assumes exists. Stdlib
                    # only by design; anything needing deps should go through
                    # `uv run`, which keeps this out of the system closure.
    bc              # arbitrary-precision calculator. Same reason as python3
                    # above: shell snippets reach for it by reflex for float
                    # arithmetic. gawk covers the same ground and IS guaranteed
                    # (NixOS requiredPackages), but `bc` is what gets typed.
    file            # type identification. Its absence is worse than an error:
                    # `find ... -exec file {} \; | grep -v text` silently yields
                    # nothing when file is missing, which reads as "no binary
                    # files here" rather than as a failure.
    kdePackages.kdenlive   # KDE video editor
    switcheroo      # image converter / resizer GUI
    resources       # modern system monitor GUI
    onlyoffice-desktopeditors   # office suite (docs/sheets/slides)
    curtail         # image compressor GUI

    # CLI tools & media utilities (ported from the Mac)
    ffmpeg
    imagemagick
    tesseract       # OCR
    ghostscript
    fontforge
    ripgrep         # `rg`
    tree
    zoxide          # smarter `cd` (needs shell init to fully work)
    # railway, flyctl: ./unstable/cloud-clis.nix (own update group).
    doppler         # Doppler secrets CLI — kay-os (lossless-monorepo) reads
                    # its secrets through `doppler run` / `doppler secrets get`
                    # and ships no dev shell of its own.
    glow            # markdown pager
    git-lfs
    pandoc
    # surrealdb + turso-cli: see ./unstable/dbs.nix (own update group).
    surrealist      # SurrealDB GUI / query explorer
    tldr
    tmux
    zellij          # terminal multiplexer
    # note: fish + starship already configured in home/mps/home.nix (not duplicated here)
    # NB: `pkgs.stdenv.hostPlatform.system`, not `pkgs.system` — the latter is
    # deprecated and makes every evaluation print
    #   evaluation warning: 'system' has been renamed to/replaced by
    #   'stdenv.hostPlatform.system'
    inputs.hunk.packages.${pkgs.stdenv.hostPlatform.system}.default # `hunk` — terminal diff viewer

    # Wayland / desktop tools (were `nix profile install`-ed; now declarative)
    hyprshot        # screenshots (Print binds)
    satty           # screenshot annotator

    # Wayland session utilities used directly by hyprland.conf binds
    hyprpolkitagent # polkit agent (see security.polkit above)
    brightnessctl
    pamixer
    pavucontrol # GUI volume mixer — waybar audio module, right-click
    alsa-utils # alsamixer — waybar audio module, left-click
    libnotify # notify-send, used by the volume/brightness/screenshot binds
    playerctl
    grim
    slurp
    swappy
    wl-clipboard
    cliphist
    jq # used by the ported screenshot scripts

    wpaperd # wallpaper daemon
    networkmanagerapplet # nm-applet in the tray

    # Launcher / menus / bar
    waybar          # status bar (exec-once in hyprland.conf); HM's
                    # programs.waybar is disabled so the bar isn't installed
                    # by that module — declare the package explicitly here.
    wofi
    nwg-launchers # nwgbar (power menu)
    nwg-drawer

    # File managers
    thunar
    thunar-volman
    ranger

    # Terminals (Warp is the daily driver; kitty/foot are bound directly
    # in hyprland.conf)
    warp-terminal
    kitty
    foot
    alacritty
    ghostty

    # Function-key app row from the old Garuda config (Garuda-only tools
    # — garuda-welcome, snapper-tools, calamares, garuda-*-manager — are
    # dropped: NixOS generations/rollback replace snapper's job here, and
    # the rest have no NixOS equivalent).
    # firefox, vivaldi, brave, zen: ./applications/browsers.nix
    thunderbird
    geany
    gitkraken # replaces github-desktop (not packaged); swap freely
    gparted
    inkscape
    blender
    meld
    joplin-desktop
    galculator

    btop
    htop
  ];

  # Default $EDITOR (both neovim and helix are installed via home.nix;
  # neovim wins as the default).
  environment.variables.EDITOR = "nvim";

  ####################################################################
  # Nix itself
  ####################################################################
  # Declared here rather than passed as nixosSystem's `system` argument —
  # see the comment in flake.nix.
  nixpkgs.hostPlatform = "x86_64-linux";

  nix.settings.experimental-features = [ "nix-command" "flakes" ];
  nix.settings.auto-optimise-store = true;
  nix.gc = {
    automatic = true;
    dates = "weekly";
    options = "--delete-older-than 30d";
  };
  # Optional: pull the flake's own update onto a schedule instead of
  # relying on remembering to do it by hand (the exact failure mode that
  # took down the Garuda box). Off by default so you stay in control of
  # *when* a rebuild happens; flip to true once you trust the flow.
  system.autoUpgrade.enable = false;
  # system.autoUpgrade.flake = "git+file:///home/mps/code/nixos-hypr-config";
  # system.autoUpgrade.flags = [ "--update-input" "nixpkgs" "-L" ];
  # system.autoUpgrade.dates = "weekly";

  # Stamp each generation with the commit it was built from, so
  # `nixos-rebuild list-generations` shows a revision instead of "Unknown".
  # Without this a generation is only identifiable by its nixpkgs version,
  # which says nothing about what *this* repo looked like at build time —
  # unhelpful when bisecting a regression across generations.
  #
  # A build from an uncommitted tree reports its dirtyRev (the commit plus a
  # "-dirty" suffix), so a generation built from unsaved edits is visibly
  # marked as such rather than silently claiming to be its parent commit.
  system.configurationRevision = inputs.self.rev or inputs.self.dirtyRev or "dirty";

  system.stateVersion = "26.05";
}
