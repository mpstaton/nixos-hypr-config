{ pkgs, inputs, ... }:

# Browsers, on their own update schedule.
#
# brave, firefox and vivaldi come from `nixpkgs-browsers`: the same
# nixos-26.05 branch as root nixpkgs, locked separately (the trick
# `nixpkgs-kernel` uses). So `nix flake update nixpkgs-browsers` moves the
# browsers and nothing else, and a root nixpkgs bump no longer touches them.
# Zen isn't in nixpkgs. It keeps its own flake input (`zen-browser`), but it
# is declared here so all the browsers live in one file.
#
# Browsers ship security fixes constantly, so keep this input current: bump it
# whenever root nixpkgs moves, or on its own.
#
# The default browser (vivaldi) is set via xdg.mimeApps in home.nix.

let
  b = import inputs.nixpkgs-browsers {
    system = pkgs.stdenv.hostPlatform.system;
    config.allowUnfree = true; # vivaldi is unfree
  };
in
{
  environment.systemPackages = [
    b.brave
    b.firefox
    b.vivaldi
    inputs.zen-browser.packages.${pkgs.stdenv.hostPlatform.system}.default
  ];
}
