{ pkgs, inputs, ... }:

# Cloud CLIs.
# Own nixos-unstable input (`nixpkgs-cloud` in flake.nix), so this group updates on its
# own: `nix flake update nixpkgs-cloud`, rebuild, verify. Keep every group on the same
# unstable rev within an update round (one shared base), see
# context-v/plans/Split-Unstable-into-Update-Groups.md.

let
  u = import inputs.nixpkgs-cloud {
    system = pkgs.stdenv.hostPlatform.system;
    config.allowUnfree = true;
  };
in
{
  environment.systemPackages = [
    # MAJOR, taken deliberately: railway 4.36.1 -> 5.30.4. Talks to a remote
    # API whose server half has already moved on.
    u.railway
    # 0.4.52 -> 0.4.108 when first overlaid. A deploy CLI far behind its own
    # server API fails confusingly.
    u.flyctl
  ];
}
