{ pkgs, inputs, ... }:

# Agent harnesses. Other harnesses (Codex, OpenCode, ...) go here too.
# Own nixos-unstable input (`nixpkgs-agents` in flake.nix), so this group updates on its
# own: `nix flake update nixpkgs-agents`, rebuild, verify. Keep every group on the same
# unstable rev within an update round (one shared base), see
# context-v/plans/Split-Unstable-into-Update-Groups.md.

let
  u = import inputs.nixpkgs-agents {
    system = pkgs.stdenv.hostPlatform.system;
    config.allowUnfree = true;
  };
in
{
  environment.systemPackages = [
    # 2.1.223 -> 2.1.285 when first overlaid. Ships several times a week, the
    # clearest case for running ahead of stable.
    u.claude-code
    # OpenAI's Codex CLI. On headless hosts sign in with `codex login --device-auth`.
    u.codex
  ];
}
