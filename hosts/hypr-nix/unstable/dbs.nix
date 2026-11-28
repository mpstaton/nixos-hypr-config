{ pkgs, inputs, ... }:

# Database tools, on their own nixos-unstable input (`nixpkgs-dbs` in
# flake.nix) so they update as one group: `nix flake update nixpkgs-dbs`,
# rebuild, verify. See context-v/plans/Split-Unstable-into-Update-Groups.md.
#
# surrealist (the GUI) is NOT here: it's on stable, and already matches.

let
  # A separate nixpkgs import, so its config is its own — restated rather
  # than inherited from configuration.nix's allowUnfree.
  dbs = import inputs.nixpkgs-dbs {
    system = pkgs.stdenv.hostPlatform.system;
    config.allowUnfree = true;
  };

  # OFF unless needed. At nixos-unstable 2786a2a (2026-11-21) surrealdb 3.0.0
  # fails to build: the vendored zstd-sys crate probes pkg-config for
  # libzstd, and zstd isn't in the derivation's inputs ("The system library
  # `libzstd` required by crate `zstd-sys` was not found"). Hydra hadn't
  # cached it either, so the rebuild tried — and failed — to compile it here.
  #
  # When bumping nixpkgs-dbs: try with this false first. If the libzstd error
  # comes back, set it true. It is off by default because a patched
  # derivation is never in the binary cache: with it on, every update
  # compiles surrealdb locally (a long Rust build) even after upstream fixes
  # the package. Turn it back off once a bump builds without it.
  surrealdbZstdFix = false;

  surrealdb =
    if surrealdbZstdFix
    then dbs.surrealdb.overrideAttrs (old: {
      buildInputs = (old.buildInputs or [ ]) ++ [ dbs.zstd ];
    })
    else dbs.surrealdb;
in
{
  environment.systemPackages = [
    # MAJOR, taken deliberately: surrealdb 2.6.1 -> 3.0.0.
    #
    # Checked before agreeing to it (2026-10-01): there is NO local SurrealDB
    # data on this machine — no ~/.surrealdb, no *.surql, no surreal systemd
    # unit, no surreal container — so the storage-format migration that makes
    # a database major scary has nothing here to migrate.
    #
    # And `surrealist` (configuration.nix) is ALREADY 3.6.1 on both channels,
    # so the stable 2.6.1 server was the mismatched half. This bump aligns
    # them rather than splitting them.
    surrealdb
    dbs.turso-cli # Turso CLI (`turso`). 1.0.26 -> 1.0.32
  ];
}
