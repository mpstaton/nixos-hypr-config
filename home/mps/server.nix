# home/mps/server.nix
#
# Home Manager for mps on headless hosts (lossless-vps). The portable half of
# home.nix: shell, git, CLI tools. No Hyprland, Plasma, mako, GTK or the
# bedtime/kbdlight/nightlights desktop modules.
{ lib, pkgs, inputs, ... }:

{
  imports = [
    ./dev-tools.nix
    ./shell.nix
    inputs.rex.homeManagerModules.default
  ];

  # Rex Server, so Rex on the Mac and iPhone can open sessions here. It runs
  # its own Tailscale node (not the system tailscaled), reached at
  # https://rex-vps.<tailnet>.ts.net. First start prints a sign-in link in
  # `rex server status`; only the account that enrolls it can connect.
  # Kept running while logged out by users.users.mps.linger (host config).
  programs.rex.enable = true;
  services.rex = {
    enable = true;
    tailscale = {
      enable = true;
      hostname = "rex-vps"; # the Mac's Rex node is already "rex"
    };
  };
  # programs.rex adds its xterm-rex -> xterm-256color SSH fallback to
  # ~/.ssh/config, which home-manager only writes when this is on.
  programs.ssh.enable = true;

  home.username = "mps";
  home.homeDirectory = "/home/mps";
  home.stateVersion = "26.05";
  programs.home-manager.enable = true;

  # shell.nix's maintenance aliases point at the laptop host.
  programs.fish.shellAliases = {
    upd = lib.mkForce "sudo nixos-rebuild switch --flake ~/code/nixos-hypr-config#lossless-vps";
  };

  # git over HTTPS authenticates through gh's login (`gh auth login` once on
  # the box). Declared here because home-manager owns ~/.config/git/config,
  # so `gh auth setup-git` can't write it.
  programs.git.settings.credential."https://github.com".helper = [
    ""
    "!${pkgs.gh}/bin/gh auth git-credential"
  ];
  programs.git.settings.credential."https://gist.github.com".helper = [
    ""
    "!${pkgs.gh}/bin/gh auth git-credential"
  ];

  # The same CLI set as home.nix.
  home.packages = with pkgs; [
    neovim
    helix
    fd
    fzf
    bat
    eza
    zoxide
    tealdeer
    nodejs_24
  ];
}
