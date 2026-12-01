# lossless-vps: headless, always-on dev box on a Hostinger KVM 4
# (4 vCPU / 16 GB / 200 GB), reached only over Tailscale from the Mac and the
# iPhone (Rex, ssh, mosh). Layered on Hostinger's template (./hostinger.nix),
# which stays untouched.
#
# Shares the laptop's update groups (../hypr-nix/unstable/), so both machines
# move together when one `nixpkgs-<group>` input is bumped. Nothing from the
# desktop side (Hyprland, Plasma, browsers, gaming, System76/NVIDIA) is here.
#
# Rebuild, on the box:
#   sudo nixos-rebuild switch --flake ~/code/nixos-hypr-config#lossless-vps
{ config, lib, pkgs, ... }:

{
  imports = [
    ./hostinger.nix

    # Same update groups as hypr-nix, same flake inputs.
    ../hypr-nix/unstable/agent-harnesses.nix
    ../hypr-nix/unstable/terminal-tools.nix
    ../hypr-nix/unstable/js-chain.nix
    ../hypr-nix/unstable/python-chain.nix
    ../hypr-nix/unstable/cloud-clis.nix
    ../hypr-nix/unstable/dbs.nix
  ];

  nixpkgs.hostPlatform = "x86_64-linux";
  nixpkgs.config.allowUnfree = true;

  networking.hostName = "lossless-vps";
  # cloud-init otherwise renames the box to Hostinger's srv<id> on every boot.
  services.cloud-init.settings.preserve_hostname = true;
  time.timeZone = "America/Chicago";

  ####################################################################
  # Network: Tailscale only
  ####################################################################
  services.tailscale.enable = true;
  networking.firewall = {
    enable = true;
    trustedInterfaces = [ "tailscale0" ];
    allowedUDPPorts = [ config.services.tailscale.port ];
    # No public TCP ports. SSH is reachable only over Tailscale (tailscale0 is
    # trusted). If Tailscale breaks: hPanel's browser console, root password.
    allowedTCPPorts = [ ];
  };

  # Key-only SSH. openFirewall defaults to true and would quietly reopen
  # public port 22 even with allowedTCPPorts = [ ].
  services.openssh.openFirewall = false;
  services.openssh.settings = {
    PasswordAuthentication = false;
    KbdInteractiveAuthentication = false;
    PermitRootLogin = lib.mkForce "prohibit-password";
  };

  ####################################################################
  # Users
  ####################################################################
  users.users.mps = {
    isNormalUser = true;
    description = "mps";
    extraGroups = [ "wheel" ];
    shell = pkgs.fish;
    openssh.authorizedKeys.keys = [
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIJOUpfJlUJQmTTPtv6JH1RJ4c3PZKM+QDicKSwBeCUXQ mps@m4"
    ];
  };
  # Start mps's user services (Rex Server) at boot and keep them running
  # while logged out; otherwise logging out of ssh ends every Rex session.
  users.users.mps.linger = true;

  # Same key for root, so the hPanel-installed key isn't the only way in.
  users.users.root.openssh.authorizedKeys.keys =
    config.users.users.mps.openssh.authorizedKeys.keys;

  # mps has no password (key-only login), so sudo can't ask for one. The only
  # way to reach this account is the SSH key over Tailscale.
  security.sudo.wheelNeedsPassword = false;

  programs.fish.enable = true;
  # Same reason as on hypr-nix: man-page completions are a local build for
  # every package and never come from the cache.
  programs.fish.generateCompletions = false;

  ####################################################################
  # Packages
  ####################################################################
  # Lets ordinary prebuilt Linux binaries (Rex Server, vendor CLIs) run as-is.
  programs.nix-ld.enable = true;
  programs.mosh.enable = true;

  environment.systemPackages = with pkgs; [
    git
    gh
    git-lfs
    stow     # for nix-hypr-dotfiles (starship.toml etc.)
    tmux
    zellij
    htop
    btop
    ripgrep
    jq
    file
    tree
    unzip
    python3
    bc
    doppler
    glow
    pandoc
    nvd
  ];
  environment.variables.EDITOR = "nvim";

  ####################################################################
  # Nix
  ####################################################################
  nix.settings.experimental-features = [ "nix-command" "flakes" ];
  nix.settings.auto-optimise-store = true;
  nix.settings.trusted-users = [ "root" "@wheel" ];
  nix.gc = {
    automatic = true;
    dates = "weekly";
    options = "--delete-older-than 30d";
  };
}
