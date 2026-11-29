---
title: "Update in Layers, Never All at Once"
lede: "Updates on this machine go one layer at a time, firmware, kernel, system, packages, apps, so no single update takes hours or fails with everything changed at once. Bumping root nixpkgs is not a kernel update. It rebuilds the whole system."
date_created: 2026-11-27
date_modified: 2026-11-28
authors:
  - mps
augmented_with:
  - Claude Code on Claude Opus 5.5
semantic_version: 0.0.1.0
status: Active
tags:
  - Reminder
  - NixOS
  - Updates
  - Nix-Flakes
---

# Update in Layers, Never All at Once

## The rule

Update this machine one layer at a time, in this order, and verify each layer
before starting the next:

1. **Firmware**: `sudo system76-firmware-cli schedule` (BIOS/EC; System76
   doesn't publish these through fwupd) and `fwupdmgr get-updates`. Reboot.
2. **Kernel**: kernel, NVIDIA driver, microcode. `nixos-rebuild boot`, then
   reboot.
3. **System**: root `nixpkgs` (systemd, glibc, everything else from stable).
4. **Browsers**: `nixpkgs-browsers` (brave, firefox, vivaldi; 26.05 locked
   separately, `hosts/hypr-nix/applications/browsers.nix`). Since 2026-11-28.
5. **home-manager**.
6. **Unstable groups**: one `nixpkgs-<group>` input per rebuild
   (`hosts/hypr-nix/unstable/`), every group on the same rev within a round.
   Replaced the single `nixpkgs-unstable` overlay on 2026-11-28.
7. **Apps with their own flakes**: `zen-browser`, `hunk`, `disko`.

Each step should be small enough to finish in one sitting. If one fails, the
cause is that layer and nothing else.

## What went wrong on 2026-11-27

The machine was crashing in Civ VII (NVIDIA Xid 69 errors, kernel panics in
pstore). The agent called the fix a "kernel + system" step and ran
`nix flake update nixpkgs`, which moved root nixpkgs from `fa13731`
(2026-10-31) to `5b31ff9` (2026-11-24). The result was **2,191 packages
rebuilding at once.**

Root `nixpkgs` is not the kernel layer. It supplies the kernel, the NVIDIA
driver, and **every** stable package, including home-manager's, because
`useGlobalPkgs = true`. A 26.05 backport that touches glibc, gcc or stdenv
rebuilds nearly everything. So bumping root nixpkgs is layers 2 and 3
together, and often most of the closure.

The agent also never measured the size of the update before handing the
user the commands.

## How to avoid it

- **Size it up cheaply before running anything. A full dry run is not the
  default.** `nix build --dry-run` on the toplevel has to evaluate the whole
  system, so it costs real time on its own. Only use it when it finishes
  quickly. The fast check takes seconds: compare
  `stdenv.drvPath` and `glibc.drvPath` before and after the lock bump
  (`nix eval --raw .#nixosConfigurations.hypr-nix.pkgs.stdenv.drvPath`). If
  either changed, nearly everything rebuilds, so tell the user before any
  rebuild.
- **The kernel can't be updated on its own yet, and the fix is in the
  config.** Today the kernel comes from root `nixpkgs`, so layer 2 can't move
  by itself. The fix is a separate `nixpkgs-kernel` flake input that is used
  only for `boot.kernelPackages`. The NVIDIA driver and its modules follow
  `config.boot.kernelPackages` (`hardware-sys76.nix`), so they move with it.
  Then `nix flake update nixpkgs-kernel` is the kernel layer and nothing else.
  **Done 2026-11-27** (generation 38): `nixpkgs-kernel` exists, locked at the
  same revision as root nixpkgs, verified byte-identical.
- **Never describe a layer by what you meant to change.** Describe it by what
  the lock bump actually changes, and check that with `nvd diff` against the
  current system.
- The README's two-step section ("Keeping it up to date") is the older,
  coarser version of this rule. Where they disagree, this file wins.
