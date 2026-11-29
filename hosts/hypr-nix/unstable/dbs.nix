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

  # surrealdb 4.0.1 from upstream's official release binary, because nixpkgs
  # is stuck at 3.0.0 (unstable and master both, checked 2026-11-28) while
  # upstream is at v4.0.1. Owner's bias is to stay on the latest (CLAUDE.md).
  #
  # Why the prebuilt binary, not a source override: building 4.0.1 from source
  # was tried first (2026-11-28). v4 removed RocksDB, so the nixpkgs recipe's
  # feature list breaks, and nixpkgs' cargo hook forces system copies of
  # zstd, aws-lc and a _rjem_-prefixed jemalloc. With all of those fixed, it
  # compiled ~690 crates, then rustc 1.99.1 crashed inside LLVM
  # (LoopSimplifyPass, general protection fault) on the final `surreal`
  # binary. The official binary is the build upstream ships and tests,
  # downloads in seconds, and needs only glibc + libgcc.
  #
  # Drop this once nixpkgs ships >= 4.0.1:
  #   nix eval --raw github:NixOS/nixpkgs/nixos-unstable#surrealdb.version
  # To bump: change version, then
  #   nix store prefetch-file https://github.com/surrealdb/surrealdb/releases/download/v<ver>/surreal-v<ver>.linux-amd64.tgz
  #
  # v4 notes: SurrealKV is the on-disk engine (RocksDB removed). No local
  # SurrealDB data on this machine (checked 2026-11-28), so nothing to
  # migrate. A project pins the JS SDK `surrealdb ^2.0.4`; check it against a
  # 4.x server before pointing it at one.
  surrealdb = dbs.stdenv.mkDerivation (finalAttrs: {
    pname = "surrealdb";
    version = "4.0.1";
    src = dbs.fetchurl {
      url = "https://github.com/surrealdb/surrealdb/releases/download/v${finalAttrs.version}/surreal-v${finalAttrs.version}.linux-amd64.tgz";
      hash = "sha256-nZ0mMTvz8a7/0Gbe+Uk5MseQU/ybyo8bOfg9UR9lV30=";
    };
    sourceRoot = ".";
    nativeBuildInputs = [ dbs.autoPatchelfHook ];
    buildInputs = [ dbs.stdenv.cc.cc.lib ];
    installPhase = ''
      runHook preInstall
      install -Dm755 surreal $out/bin/surreal
      runHook postInstall
    '';
    meta = {
      description = "SurrealDB (official upstream release binary)";
      homepage = "https://surrealdb.com/";
      license = dbs.lib.licenses.bsl11;
      mainProgram = "surreal";
      platforms = [ "x86_64-linux" ];
      sourceProvenance = [ dbs.lib.sourceTypes.binaryNativeCode ];
    };
  });
in
{
  environment.systemPackages = [
    # MAJOR, taken deliberately: surrealdb 3.0.0 -> 4.0.1 (2026-11-28; see the
    # override above). Earlier: 2.6.1 -> 3.0.0.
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
