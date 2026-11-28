---
title: "Split Unstable into Update Groups"
lede: "Sixteen fast-moving tools come from nixos-unstable through one flake input, so bumping it swaps all sixteen at once, even the ones whose version didn't change. Giving each group of tools its own input (agent harnesses, terminal tools, JS, Python, cloud CLIs, databases) lets an update move one group at a time."
date_created: 2026-11-27
date_modified: 2026-11-27
authors:
  - mps
augmented_with:
  - Claude Code on Claude Opus 5.5
semantic_version: 0.0.1.0
status: Implemented
tags:
  - Plan
  - NixOS
  - Nix-Flakes
  - Updates
  - Unstable-Overlay
---

# Split Unstable into Update Groups

## Why care?

This machine runs on NixOS stable (26.05) and borrows a short list of
fast-moving tools from the rolling `nixos-unstable` channel: Claude Code, jj,
bun, uv, flyctl, and so on. Today they all come through **one** flake input,
`nixpkgs-unstable`.

That makes updating them all-or-nothing. On 2026-11-27, bumping that input
three weeks (Oct 30 → Nov 21) changed the version of 7 of the 16 tools, but
gave **all 16** new store paths. Unstable's shared base (glibc, compilers) had
moved, so even yazi, pnpm and deno, at identical versions, were rebuilt and
re-downloaded. One `nix flake update nixpkgs-unstable` is one large rebuild
where anything might break.

The fix is to give each *kind* of tool its own input, locked separately, in
its own file. Then `nix flake update nixpkgs-js` moves bun, deno and pnpm and
nothing else, and the update layers in
[[Update-in-Layers-Never-All-at-Once]] get a finer fourth layer.

This document is a plan. Nothing here has been changed. **Start it only after
the in-flight unstable bump (`2786a2a`) and the `doppler` addition have been
switched and committed.**

## Progress

- **`dbs` landed early, 2026-11-27.** In the middle of the 2786a2a unstable
  bump, surrealdb 3.0.0 failed to build (libzstd missing, not in the binary
  cache). `nixpkgs-dbs` was added and locked to the previous rev 1c89083 so
  surrealdb and turso-cli stay on the copies already installed, and
  `hosts/hypr-nix/unstable/dbs.nix` was created. It carries a
  `surrealdbZstdFix` switch, off by default: try the next `nixpkgs-dbs` bump
  without it, and turn it on only if the libzstd error comes back.

- **All groups landed, 2026-11-28.** agent-harnesses, terminal-tools,
  js-chain, python-chain and cloud-clis now have their own inputs, all
  locked to 2786a2a. The `pkgs.unstable` overlay and the `nixpkgs-unstable`
  input are gone. Gate: `nvd diff` showed no version or selection changes
  (closure 3048 → 3048). `just` (missed by the table below) went to
  terminal-tools. doppler stays on stable for now.

## The groups

| Group | File | Input | Packages (today's location) |
|---|---|---|---|
| Agent harnesses | `agent-harnesses.nix` | `nixpkgs-agents` | claude-code (system) |
| Terminal tools | `terminal-tools.nix` | `nixpkgs-terminal` | yazi, lazygit (home.nix); superfile, nushell, atuin, jujutsu (system); ugrep (dev-tools.nix) |
| JS toolchain | `js-chain.nix` | `nixpkgs-js` | pnpm (system); bun, deno (dev-tools.nix) |
| Python toolchain | `python-chain.nix` | `nixpkgs-python` | uv (system) |
| Cloud CLIs | `cloud-clis.nix` | `nixpkgs-cloud` | railway, flyctl (system); doppler (stable, see open questions) |
| Databases | `dbs.nix` | `nixpkgs-dbs` | surrealdb, turso-cli (system) |

Notes on the edges:

- **Agent harnesses** has one member today, but it is the tool most likely to
  need updating on its own (62 patch releases in 25 days, per the comment in
  `configuration.nix`). Other harnesses (Codex, OpenCode, Pi…) go here when
  they arrive. Splitting it out gets the most out of this plan.
- **Python toolchain** is only `uv`. `python3` itself stays on stable and in
  core: its absence fails silently (commit `9f7fc04`).
- **`nodejs_24` stays on stable**, as today: same version on both channels
  as of 2026-10-01, so overlaying it buys nothing.
- **jujutsu** goes in terminal tools, not a separate VCS group. A group of one
  isn't worth it unless that tool needs its own update schedule, like
  claude-code.

## Mechanism

### "Flakes" means inputs, not sub-flakes

Each group needs its own **lock entry**, not its own repository. Six inputs in
the one `flake.nix`, all pointing at the same branch, give that:

```nix
# flake.nix — one block per group; all six track the same branch
nixpkgs-agents.url   = "github:NixOS/nixpkgs/nixos-unstable";
nixpkgs-terminal.url = "github:NixOS/nixpkgs/nixos-unstable";
nixpkgs-js.url       = "github:NixOS/nixpkgs/nixos-unstable";
nixpkgs-python.url   = "github:NixOS/nixpkgs/nixos-unstable";
nixpkgs-cloud.url    = "github:NixOS/nixpkgs/nixos-unstable";
nixpkgs-dbs.url      = "github:NixOS/nixpkgs/nixos-unstable";
```

This is the same trick the kernel already uses (`nixpkgs-kernel` tracks the
same branch as `nixpkgs`, locked separately). Separate sub-flakes under `path:`
would add a second lock file per group and buy nothing more.

### One file per group, no overlay

Each group file is a NixOS module that imports its own input and installs its
packages wherever they live today, system or home. The global
`pkgs.unstable` overlay isn't needed for these:

```nix
# hosts/hypr-nix/unstable/js-chain.nix
{ inputs, pkgs, ... }:
let
  js = import inputs.nixpkgs-js {
    system = pkgs.stdenv.hostPlatform.system;
    config.allowUnfree = true;
  };
in {
  environment.systemPackages = [ js.pnpm ];
  home-manager.users.mps.home.packages = [ js.bun js.deno ];
}
```

The version-delta comments (`# 1.3.13 -> 1.4.2`) move with their packages.
They explain why each tool comes from unstable.

The `pkgs.unstable` overlay stays for anything picked from unstable on the fly
that doesn't fit a group yet. Once nothing references it, delete it and
`nixpkgs-unstable`.

## Updating, after the split

One group per rebuild, the same discipline as the layers:

```bash
nix flake update nixpkgs-agents
sudo nixos-rebuild switch --flake .#hypr-nix
# use it; commit `chore(flake): Bump nixpkgs-agents to <rev>`; next group
```

### Keep the groups on the same rev

Every distinct unstable rev on disk is another copy of unstable's base (glibc
and friends). Six groups on six revs means six bases. To avoid that, pick one
rev at the start of an update round and move each group to *that* rev,
rather than to whatever is newest when its turn comes:

```bash
REV=$(git ls-remote https://github.com/NixOS/nixpkgs refs/heads/nixos-unstable | cut -f1)
nix flake lock --override-input nixpkgs-agents github:NixOS/nixpkgs/$REV
# …rebuild, verify, commit; then the next group with the same $REV
```

The first group in a round downloads the new base. The rest only download
their own packages. At the end of the round all six share one base again,
and `nix-collect-garbage` frees the old one.

Suggested order, riskiest-to-lose first so problems show up early:
agent harnesses → terminal tools → JS → Python → cloud CLIs → databases.

## Implementation steps

Every step is gated by the check from the dendritic plan: **no package
version changes, no added or removed packages.**

```bash
nix build .#nixosConfigurations.hypr-nix.config.system.build.toplevel -o /tmp/before   # on main
nix build .#nixosConfigurations.hypr-nix.config.system.build.toplevel -o /tmp/after    # after the step
nvd diff /tmp/before /tmp/after
```

1. **Add the six inputs, locked to `nixpkgs-unstable`'s current rev**, via
   `nix flake lock --override-input nixpkgs-<group> github:NixOS/nixpkgs/<rev>`
   for each. Every group starts on the rev already on disk, so this step
   downloads nothing. Gate: nothing changes (no file uses them yet).
2. **One commit per group:** create the file, move its packages and their
   comments out of `configuration.nix` / `home.nix` / `dev-tools.nix`, import
   it. Gate: `nvd diff` shows no version or package changes. With the same rev
   and the same package, the store path is identical.
3. **Drop the overlay** if nothing still uses `pkgs.unstable.*`; remove the
   `nixpkgs-unstable` input. Gate: `nvd diff` clean.
4. **Update the docs:** layer 4 in [[Update-in-Layers-Never-All-at-Once]]
   becomes "one unstable group per rebuild, same rev across the round"; README
   layout section; changelog entry.

Every step is a `git revert` away from undone. Steps 1–3 can be switched live
safely, since the system should end up identical.

## How this fits the dendritic plan

[[Migrate-to-the-Dendritic-Pattern]] files the config by feature, and groups
toolkits by *task* ("I'm editing video this week"). This plan groups by
*update channel*: which tools move together. The two don't conflict, and this
plan can land first:

- Under dendritic, each group file becomes a feature module
  (`modules/unstable/js-chain.nix`) with no change in content. The
  `{ inputs, ... }` capture works the same way.
- Some groups are core (agent harnesses and terminal tools are daily use) and
  some match toolkit rows (`dbs` ≈ part of `analysis`; JS/Python ≈ part of
  `dev-tools`). When those toolkits are carved out, a toolkit can simply import
  its group module, so switching off `analysis` also switches off `dbs`.
- This plan also delivers the dendritic plan's step-5 item "`unstable-overlay`
  first", by making the overlay unnecessary.

## Open questions

- **Doppler: stable or `nixpkgs-cloud`?** Added on 2026-11-27 from stable
  (3.76.0; unstable has 3.77.1). Putting it in `cloud-clis.nix` on stable keeps
  it with its neighbours but on the system layer's schedule. Moving it to
  `nixpkgs-cloud` makes the cloud group one update unit. Leaning: move it, since
  it's a CLI for a remote API like railway and flyctl.
- **turso-cli: databases or cloud CLIs?** It is a CLI for a hosted database.
  Placed with `dbs` because it changes alongside the database tools, not the
  deploy CLIs.
- **Where the files live before dendritic.** Proposed
  `hosts/hypr-nix/unstable/<group>.nix`, imported from `configuration.nix`.
  Alternatively, put them straight under `modules/` to anticipate the dendritic
  layout.
