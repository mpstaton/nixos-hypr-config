{ pkgs, inputs, ... }:

# JS toolchain. nodejs_24 stays on stable (same version on both channels).
# Own nixos-unstable input (`nixpkgs-js` in flake.nix), so this group updates on its
# own: `nix flake update nixpkgs-js`, rebuild, verify. Keep every group on the same
# unstable rev within an update round (one shared base), see
# context-v/plans/Split-Unstable-into-Update-Groups.md.

let
  u = import inputs.nixpkgs-js {
    system = pkgs.stdenv.hostPlatform.system;
    config.allowUnfree = true;
  };
in
{
  # MAJOR, taken deliberately: pnpm 11.27.0 -> 12.3.4. Nothing breaks at switch
  # time; a major can rewrite a lockfile on the next `pnpm install`, in a
  # git-tracked tree at a time of your choosing.
  environment.systemPackages = [ u.pnpm ];

  # bun and deno are load-bearing for the sites' own build scripts (see
  # home/mps/dev-tools.nix), where a stale runtime shows up as a confusing
  # build error.
  home-manager.users.mps.home.packages = [
    u.bun  # 1.3.13 -> 1.4.2
    u.deno # 2.8.3 -> 2.9.7
  ];
}
