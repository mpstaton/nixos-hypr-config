---
title: "Migrate to the Dendritic Pattern"
lede: "Today this config is filed by where each setting goes — system or home. The dendritic pattern files it by what each feature is, so a daily core is always there and toolkits like media, design, or analysis are switched on only when the work calls for them — and updates only pay for what's switched on."
date_created: 2026-10-01
date_modified: 2026-11-22
authors:
  - mps
augmented_with:
  - Claude Code on Claude Opus 5.5
semantic_version: 0.1.2.0
status: Draft
tags:
  - Plan
  - NixOS
  - Nix-Flakes
  - Flake-Parts
  - Dendritic-Pattern
  - Toolkits
  - Refactor
---

# Migrate to the Dendritic Pattern

## Why care?

A NixOS config with home-manager has two kinds of settings: those that
configure the **machine** (NixOS) and those that configure the **user**
(home-manager). This repo is filed along that line — `hosts/` for one, `home/`
for the other. That's the conventional layout, and it works.

The cost shows up when one *feature* needs both. Hyprland is a system service
(`programs.hyprland`, the portals, SDDM's default session) *and* a user setup
(hypridle, hyprlock, mako). Fish is enabled system-wide so it can be a login
shell, *and* configured in home-manager for aliases and init. To understand or
remove "Hyprland," you read two files in two directories and hope you found
every piece.

The **dendritic pattern** files the config by feature instead. Each file is one
aspect of the system and carries every class of config that aspect needs —
NixOS, home-manager, and later nix-darwin if a Mac appears. A machine is then
nothing more than a list of the features it has.

This document is a plan, not an implementation. Nothing here has been changed.

## What "dendritic" means, concretely

It is a convention, not a tool. Described by mightyiam
(<https://github.com/mightyiam/dendritic>); it rests on two pieces of
infrastructure:

- **[flake-parts](https://flake.parts)** — makes the flake itself a module
  system. Its `flakeModules.modules` provides the `flake.modules.<class>.<name>`
  option that the pattern publishes into. *(Verified present in flake-parts,
  2026-10-01.)*
- **[import-tree](https://github.com/vic/import-tree)** — imports every `.nix`
  file under a directory. *(Verified, last modified 2026-09-03.)*

Four rules follow:

1. **Every `.nix` file is a flake-parts module**, and all of them are loaded
   automatically. There are no `imports = [ ./foo.nix ]` lists to keep in sync;
   adding a file is enough to add it.
2. **Each file publishes named modules by class**:
   `flake.modules.nixos.<feature>`, `flake.modules.homeManager.<feature>`. One
   file may publish to several classes — that's the point.
3. **Hosts compose features.** A host's file is a list of feature names.
4. **No `specialArgs` / `extraSpecialArgs`.** Every file is a top-level
   flake-parts module and already sees `inputs` and the shared config; nothing
   is hand-threaded downward.

### A feature file

```nix
# modules/dev-tools.nix
{
  flake.modules.nixos.dev-tools = { pkgs, ... }: {
    environment.systemPackages = with pkgs; [ unstable.pnpm unstable.uv python3 file ];
  };

  flake.modules.homeManager.dev-tools = { pkgs, ... }: {
    home.packages = with pkgs; [ ripgrep unstable.ugrep unstable.bun unstable.deno ];
    programs.direnv.enable = true;
  };
}
```

### A host file

```nix
# modules/hosts/hypr-nix.nix
{ inputs, config, ... }:
let m = config.flake.modules; in {
  flake.nixosConfigurations.hypr-nix = inputs.nixpkgs.lib.nixosSystem {
    modules = with m.nixos; [
      hypr-nix-hardware sys76 base unstable-overlay
      hyprland plasma gaming crash-diagnostics
      shell dev-tools user-mps
    ];
  };
}
```

### The whole of `outputs`

```nix
outputs = inputs: inputs.flake-parts.lib.mkFlake { inherit inputs; }
  (inputs.import-tree ./modules);
```

## Is it worth it here? (honest read)

**Moderately, today.** The pattern's headline benefit — features shared cleanly
across several hosts — doesn't apply to a repo with one machine and one user.

What it *does* buy right now:

- **One feature, one file.** The concrete splits listed below stop being split.
- **The `unstable` overlay stops leaning on `useGlobalPkgs`.** It's declared in
  `configuration.nix` today and consumed by three files; home-manager only sees
  it because `useGlobalPkgs = true`. As its own module it's explicit.
- **No `specialArgs`, no import lists.**

**It clearly pays** the day a second machine shows up — another NixOS box, a
server, or a Mac under nix-darwin. That host's file is a different list of the
same features, and anything that isn't shared simply isn't in its list.

**Update 2026-11-22 — the real goal is toolkits, and that pays on one host
too.** The aim isn't only tidier files; it's to stop every update from
downloading and building things that aren't in use this week. Re-filing alone
doesn't do that — a host that lists every feature updates exactly as slowly as
today. What does it is the next section: a small always-on core, plus toolkits
added to the host list only when the work needs them.

## Core vs. toolkits

Two kinds of feature module. The difference is only whether the host list
includes them by default — they're written identically.

### Core — always on, never switched

The day-to-day setup. Switching setups to do ordinary work is the thing this
plan is meant to avoid, so anything used daily is core, **even if it's
heavy.** A toolkit is only worth having when its absence costs nothing most
days.

| Core module | What's in it (from today's config) |
|---|---|
| `base`, `hardware`, `sys76`, `crash-diagnostics` | boot, networking, audio, NVIDIA/PRIME, crash capture |
| `hyprland` | Hyprland + portals, waybar, wofi, nwg-*, screenshot stack (hyprshot, satty, grim, slurp, swappy), cliphist, wpaperd, brightnessctl, pamixer, playerctl, jq, libnotify |
| `plasma` | Plasma 6 + plasma-manager dark theme |
| `terminals` | **Ghostty**, kitty, foot, alacritty, warp-terminal, (+ **Rex**, pending — see below) |
| `shell` | fish (both halves), starship, atuin, zoxide, aliases |
| `cli-tools` | git, gh, curl, wget, ripgrep, fd, fzf, bat, eza, yazi, lazygit, superfile, tmux, zellij, btop, htop, glow, tldr, stow, nvd, **pandoc, imagemagick**, **file, bc, python3** |
| `editors` | neovim, helix, vscode, geany, unstable.claude-code |
| `browsers-comms` | vivaldi (default), firefox, brave, zen, thunderbird, joplin |
| `gaming` | **Steam**, Proton, the 32-bit stack, gamemode |
| `user-mps` | the account and home-manager wiring |

Notes on the two named explicitly:

- **Steam stays.** It's the single heaviest closure in the config (the whole
  32-bit graphics/audio stack), so it's the biggest update-time cost being
  kept on purpose. That's fine — it's daily use. `gaming.nix` is already
  written as one deletable module, so if that ever changes it's a one-line
  removal.
- **Ghostty stays.** Only the *package* is in Nix (today in
  `configuration.nix`'s package list). Its config lives in the Stow repo
  `~/nix-hypr-dotfiles` and is untouched by this plan.
- **"Home" vs. "system" stops being the question.** Steam has to be a NixOS
  option (it needs the FHS wrapper, udev rules, and 32-bit libs), and Ghostty
  is a system package today — neither is in home-manager. Under this pattern
  that doesn't matter: "always on" means *in the core list of the host file*,
  whichever class the module uses.
- **`file`, `bc`, `python3` are core on purpose.** Their absence fails
  silently (see `dev-tools.nix` and commit `9f7fc04`), so they must not
  disappear when a toolkit is switched off.

### Rex (Superlogical) — wanted in core, waiting on Linux

Asked for 2026-11-22: Rex, the terminal multiplexer from Superlogical, already
in daily use on the Mac. It goes in `terminals` (core) once it can actually
run here. As of 2026-11-22:

- **No official Linux release.** Superlogical's public testing (announced
  2026-10-05) is macOS-only. Their post says Linux servers and clients exist
  "at varying stages of readiness" but "aren't part of testing yet," with no
  date. Rex is free, but no open-source release has been announced.
- **An unofficial Linux client exists:**
  [rex-rune](https://github.com/shuv1337/rex-rune) (MIT, Rust, v0.10.1 from
  2026-11-15, pre-1.0). It is client-only. It attaches to an existing Rex
  server over a Unix socket, HTTPS/WSS or SSH, and never installs a server.
  The repo ships a `flake.nix`, so it could be a flake input like `hunk`. It
  is not affiliated with Superlogical.
- **So today the only working setup is a client of the Mac.** rex-rune on
  this machine would attach to the Rex server running on the Mac. It would
  not be a standalone multiplexer here.

Decision pending: wait for Superlogical's Linux build, or add rex-rune now as
a Mac-attached client. Until then the `terminals` module has no Rex line.

### Toolkits — switched on per task

Each is one file, `modules/toolkits/<name>.nix`, publishing whichever classes
it needs. Grouped by *the task*, not by the kind of software, so "I'm editing
video this week" is one line to add.

| Toolkit | Today's packages that move into it | Why opt-in |
|---|---|---|
| `media` | kdenlive, ffmpeg, switcheroo, curtail, (+ artcraft media app) | kdenlive pulls large KDE/MLT/codec closures |
| `design` | inkscape, blender, fontforge, (+ artcraft design app) | blender is one of the biggest single packages in the config |
| `analysis` | tesseract, ghostscript, surrealdb, surrealist, turso-cli, (+ artcraft analysis app) | rarely used together with the others; several are on `unstable` |
| `office` | onlyoffice (docs, sheets, slides) | opened rarely, only for Office files people send; confirmed toolkit 2026-11-22 |
| `dev-tools` | pnpm, uv, bun, deno, nodejs_24, jujutsu, hunk, meld, gitkraken | already its own file; `hunk` brings its own nixpkgs |
| `containers` | docker service, lazydocker, podman-desktop | the docker daemon runs whenever it's installed |
| `deploy` | railway, flyctl | small; separate only because it's a distinct task |

These placements are a first proposal, to be confirmed one toolkit at a time
in step 6. `pandoc` and `imagemagick` were confirmed daily-use on 2026-11-22
and are core (`cli-tools`), not toolkit.

### Switching a toolkit on or off

```nix
# modules/hosts/hypr-nix.nix
modules = with m.nixos; [
  # core — always
  hypr-nix-hardware sys76 base unstable-overlay crash-diagnostics
  hyprland plasma terminals shell cli-tools editors browsers-comms gaming
  user-mps

  # toolkits — add a line when the work needs it, delete it when done
  dev-tools
  # media
  # design
  # analysis
  # office
];
```

Turning one on is a rebuild like any other. Turning one off removes its
packages from the next generation; the store paths stay until `nix.gc` (weekly,
30 days) collects them, so switching back within a month is fast.

**What this does and doesn't speed up.** It cuts what an update has to
download and build, and the size of each `nvd diff` to read. It does not
change `nix flake update` itself — every input in `flake.nix` is still locked
and fetched. If a toolkit is the only user of an input (`hunk` today), that
input could move to a toolkit later, but that's a separate, later step.

### `artcraft` — parked

Asked for 2026-11-22: the right artcraft app inside each of `media`, `design`,
and `analysis`. **Parked** — not blocking the migration; the toolkits ship
without it and it's added later (step 7).

What's known:

- **Not in nixpkgs** — checked 2026-11-22 against both the 26.05 pin and
  `nixos-unstable` (no `artcraft` / `art-craft` attribute).
- **Written in Rust.** So the likely routes are its own flake if upstream
  ships one (add as an input, like `hunk` and `zen-browser`), otherwise a local
  `rustPlatform.buildRustPackage` derivation, which needs a `cargoHash` that
  changes on every upstream bump. Check for release binaries / an AppImage
  too — wrapping one is less upkeep than building from source.

Still needed when it's picked back up:

- the upstream source (repo or download page) and which app(s) map to which
  task;
- whether the apps share one package (then one module, referenced from three
  toolkits) or are separate binaries.

## Where the current config is split across files

These are the features that live in both `hosts/` and `home/` today — the
concrete wins, and the best order to split in:

| Feature | System side (today) | Home side (today) |
|---|---|---|
| `unstable-overlay` | `nixpkgs.overlays` in `configuration.nix` | consumed in `home.nix`, `dev-tools.nix` |
| `dev-tools` | pnpm, uv, python3, file… in `configuration.nix` | `home/mps/dev-tools.nix` |
| `shell` | `programs.fish.enable`, `generateCompletions` | `programs.fish`, aliases, starship |
| `hyprland` | `programs.hyprland`, portals, SDDM default session | hypridle, hyprlock, mako |
| `plasma` | `services.desktopManager.plasma6` | `programs.plasma` (plasma-manager) |
| `user-mps` | `users.users.mps` | `home.username`, stateVersion, home-manager wiring in `flake.nix` |

Single-class files that just move: `hardware-configuration.nix` +
`disko-config.nix` (→ `hardware/hypr-nix.nix`), `hardware-sys76.nix`,
`gaming.nix`, `crash-diagnostics.nix`.

## Target layout

```
modules/
  flake-parts.nix          # imports flake-parts' `modules` flakeModule; sets systems
  hosts/hypr-nix.nix       # the feature list
  hardware/hypr-nix.nix    # hardware-configuration + disko
  hardware/sys76.nix       # PRIME offload, NVIDIA
  base.nix                 # boot, networking, locale, audio, bluetooth, firmware
  unstable-overlay.nix     # `pkgs.unstable`, stated once
  hyprland.nix             # system + home halves
  plasma.nix               # system + home halves
  gaming.nix
  crash-diagnostics.nix
  shell.nix                # fish (both halves), starship, aliases
  terminals.nix            # Ghostty, kitty, foot, alacritty, warp
  cli-tools.nix            # eza, zoxide, yazi, lazygit, atuin…
  editors.nix
  browsers-comms.nix
  user-mps.nix             # account + home-manager wiring
  toolkits/
    dev-tools.nix          # system + home halves
    media.nix
    design.nix
    analysis.nix
    office.nix
    containers.nix
    deploy.nix
```

`gaming.nix` stays at the top level, not under `toolkits/`: it's core.

Roughly 1,660 lines across 9 files today; expect a similar total across ~14
files, each smaller and single-purpose.

## The migration, step by step

Every step lands on a branch and is gated by the same check: **the new build
must produce no package difference from the old one.**

```bash
# before starting, on main:
nix build .#nixosConfigurations.hypr-nix.config.system.build.toplevel -o /tmp/before
# after each step, on the branch:
nix build .#nixosConfigurations.hypr-nix.config.system.build.toplevel -o /tmp/after
nvd diff /tmp/before /tmp/after   # expect: no version changes, no added/removed packages
```

(The top-level store path itself may still differ — `system.configurationRevision`
embeds the git rev. `nvd` comparing package sets is the meaningful test.)

1. **Add inputs.** `flake-parts` and `import-tree`, with
   `inputs.nixpkgs-lib.follows = "nixpkgs"` on flake-parts.
2. **Swap `outputs` to `mkFlake` + `import-tree ./modules`.** Create
   `modules/flake-parts.nix` importing `inputs.flake-parts.flakeModules.modules`
   and setting `systems = [ "x86_64-linux" ];`.
3. **Wrap, don't split.** Move each existing file into `modules/` with the
   minimum edit: its current body becomes the value of one
   `flake.modules.nixos.<name>` (or `.homeManager.<name>`). `configuration.nix`
   becomes `base` wholesale; `home.nix` becomes `homeManager.mps` wholesale.
   Write the host file. Replace `specialArgs` / `extraSpecialArgs` uses of
   `inputs` with the outer module's `inputs` (captured by closure).
   **Gate: `nvd diff` clean.** This is the riskiest step and changes nothing
   the machine runs.
4. **Switch to the branch build once**, live, and use it for a day. Merge.
5. **Split by feature, one commit each,** in the table's order —
   `unstable-overlay` first because everything else depends on it, then
   `dev-tools`, `shell`, `hyprland`, `plasma`, `user-mps`. **Gate each with
   `nvd diff`.**
6. **Carve out the toolkits**, one commit each: move packages from
   `base`/`cli-tools` into `toolkits/<name>.nix` and list every toolkit in the
   host file. **Gate: `nvd diff` clean** — with everything still listed, the
   package set must be identical. Only then comment out the toolkits not in
   use; that one commit is the only one that should change the `nvd diff`.
7. **Add artcraft** to the toolkits once the open questions above are answered.
8. **Update the README** layout section — including "how to switch a toolkit
   on" — and write a changelog entry.

**Timing.** Every gated step needs a `nix build`, and steps 4 and 6 a live
switch. Pick a time when no long-running work is open in another session.

Every step is reversible with `git revert` and, if switched, the systemd-boot
menu.

## Risks & gotchas

- **Two `config`s in one file.** Inside a feature file, the outer
  `{ config, ... }:` is the *flake-parts* config; the inner
  `{ config, pkgs, ... }:` is the *NixOS/home-manager* config. Confusing them is
  the most common mistake. Name the outer one by what you take from it
  (`let hm = config.flake.modules.homeManager; in …`).
- **The overlay's infinite-recursion guard.** The comment in
  `configuration.nix` about reading the platform from `prev.stdenv` (not
  `final`, not module config) must survive the move verbatim.
- **`hunk` and its bun2nix build** take `inputs.hunk.packages.${system}` — keep
  using `pkgs.stdenv.hostPlatform.system`, not `pkgs.system`.
- **Live switches can take down the session.** The 2026-10-01 switch logged
  the Hyprland session out mid-activation. Step 3's whole point is that the
  switch it produces should be a no-op; still, save work first.
- **Long comments are this repo's institutional memory.** Move them with the
  code they explain; don't drop them in the shuffle.

## Open questions

- **Is a second host actually coming?** If yes (server, Mac), the payoff jumps
  and nix-darwin's class should be designed for from step 5. If no, steps 1–4
  alone may be enough.
- **Keep the stow dotfiles separate?** `~/nix-hypr-dotfiles` (hypr, waybar,
  wofi, foot, ghostty…) is deliberately outside Nix so it can be edited live.
  The dendritic `hyprland.nix` could own those via home-manager, at the cost of
  a rebuild per tweak. Default: leave them alone.
- **Granularity of `cli-tools`.** One module, or one per tool? Start coarse.
- **Toolkit placement.** The table above is a proposal. Confirm each row when
  its commit lands. Settled 2026-11-22: `pandoc` and `imagemagick` are core;
  `onlyoffice` is its own `office` toolkit.
- **Rex.** Wait for the official Linux build, or add the unofficial rex-rune
  client now to attach to the Mac's server? See the Rex section.
- **artcraft (parked).** Source, packaging route, and app-to-toolkit mapping —
  see the artcraft section.
