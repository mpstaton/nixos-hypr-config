{ pkgs, inputs, ... }:

# Terminal tools.
# Own nixos-unstable input (`nixpkgs-terminal` in flake.nix), so this group updates on its
# own: `nix flake update nixpkgs-terminal`, rebuild, verify. Keep every group on the same
# unstable rev within an update round (one shared base), see
# context-v/plans/Split-Unstable-into-Update-Groups.md.

let
  u = import inputs.nixpkgs-terminal {
    system = pkgs.stdenv.hostPlatform.system;
    config.allowUnfree = true;
  };
in
{
  environment.systemPackages = [
    u.jujutsu   # `jj`. 0.41.0 -> 0.45.1 when first overlaid; pre-1.0, moves fast
    u.superfile # `spf` file manager (nixpkgs installs no `spf` alias). 1.3.3 -> 1.6.0
    u.nushell   # `nu`, structured-data shell (not the login shell). 0.112.2 -> 0.115.1
    u.atuin     # shell history (needs shell init). 18.15.2 -> 18.21.0
  ];

  home-manager.users.mps.home.packages = [
    u.yazi    # 26.5.6 -> 26.9.1
    u.lazygit # 0.61.1 -> 0.65.1
    u.ugrep   # 7.5.0 -> 7.8.5 (see dev-tools.nix for why two greps)
    u.just    # task runner
  ];
}
