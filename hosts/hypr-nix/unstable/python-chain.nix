{ pkgs, inputs, ... }:

# Python toolchain.
# Own nixos-unstable input (`nixpkgs-python` in flake.nix), so this group updates on its
# own: `nix flake update nixpkgs-python`, rebuild, verify. Keep every group on the same
# unstable rev within an update round (one shared base), see
# context-v/plans/Split-Unstable-into-Update-Groups.md.

let
  u = import inputs.nixpkgs-python {
    system = pkgs.stdenv.hostPlatform.system;
    config.allowUnfree = true;
  };
in
{
  # python3 itself stays on stable in configuration.nix.
  environment.systemPackages = [
    u.uv # Astral's Python package/project manager. 0.11.21 -> 0.12.17
  ];
}
