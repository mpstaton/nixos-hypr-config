# CLAUDE.md — nixos-hypr-config

NixOS + Hyprland config for one laptop (`hypr-nix`, System76 Serval WS:
Intel iGPU + RTX 4070 in PRIME offload). The README covers the layout and
the procedures; this file covers how to work here.

## The owner's bias: stay on the latest

**Try hard to be on the latest version of everything.** Falling behind is
the failure mode this machine was built to avoid. When an update breaks,
the job is to fix it and keep going, not to pin back and wait:

- A failed build is a problem to solve (patch, override, apply the
  documented workaround), not a reason to revert the whole update.
- Pin something back only as a last resort. When you do, say why, link the
  upstream issue if there is one, and say what unpins it.
- Be assertive. When the next step is clear, take it instead of handing
  the user a list of options.

## …but never all at once

Being current is the goal. **Layers** are how to get there safely. Update
one layer per rebuild, in the order in
`context-v/reminders/Update-in-Layers-Never-All-at-Once.md`:
kernel → system (root nixpkgs) → browsers (`nixpkgs-browsers`) →
home-manager → unstable groups, one at a time, all on the same rev → apps
with their own flakes (zen-browser, hunk, disko).

A layer is a **flake input**, not a package list. Moving a package between
`environment.systemPackages` and `home.packages` doesn't change when it
updates. Giving it its own input does.

- **Never run a bare `nix flake update`.** It moves every input at once.
  Name the input: `nix flake update nixpkgs-kernel`.
- Size each step up cheaply before building. Compare `stdenv.drvPath` and
  `glibc.drvPath` before and after the bump. Don't use slow dry runs.
- Commit each layer's `flake.lock` bump on its own (`chore(flake): Bump <input> to <rev>`).
- `sudo` needs a password. Build and check with `nix build` + `nvd diff`,
  then hand the user the `sudo nixos-rebuild switch` (or `boot` for the
  kernel) command.

## Other things to know

- Browsers live in `hosts/hypr-nix/applications/browsers.nix` on
  `nixpkgs-browsers` (26.05, locked separately).
- Unstable tools live in update groups under `hosts/hypr-nix/unstable/`,
  each on its own `nixpkgs-<group>` input. See
  `context-v/plans/Split-Unstable-into-Update-Groups.md`.
- Crash triage: `hosts/hypr-nix/crash-diagnostics.nix` explains where the
  evidence lands (pstore, journal, `/var/lib/gpu-hangs/`).
- Commits follow the git-conventions skill. Ship notes go in `changelog/`.
