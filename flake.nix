{
  description = "mps NixOS + Hyprland system config (successor to garuda-hyprland-config)";

  inputs = {
    # Pin to the current NixOS stable release (26.05, per nixos.org/download).
    # 26.05 IS the newest release — checked 2026-10-01, nixpkgs has no
    # nixos-26.11 branch yet (releases are cut on a May/November cadence, so
    # 26.11 lands ~end of November). Bumping this input is therefore a
    # backport bump, not a version upgrade.
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.05";

    # The same branch, locked separately, used ONLY for boot.kernelPackages
    # (hardware-sys76.nix). The NVIDIA driver is built against
    # config.boot.kernelPackages, so it moves with this input too. This makes
    # the kernel its own update layer: `nix flake update nixpkgs-kernel`
    # changes the kernel + NVIDIA modules and nothing else, while
    # `nix flake update nixpkgs` no longer touches the kernel at all. See
    # context-v/reminders/Update-in-Layers-Never-All-at-Once.md.
    nixpkgs-kernel.url = "github:NixOS/nixpkgs/nixos-26.05";

    # Browsers (hosts/hypr-nix/applications/browsers.nix): the 26.05 branch
    # again, locked separately, so `nix flake update nixpkgs-browsers` moves
    # brave/firefox/vivaldi and nothing else.
    nixpkgs-browsers.url = "github:NixOS/nixpkgs/nixos-26.05";

    # nixos-unstable, one input per update group (hosts/hypr-nix/unstable/).
    # All track the same branch, each locked separately, so
    # `nix flake update nixpkgs-js` moves bun/deno/pnpm and nothing else.
    # Keep them on one rev per update round so they share one unstable base
    # (glibc etc.). See context-v/plans/Split-Unstable-into-Update-Groups.md.
    nixpkgs-agents.url   = "github:NixOS/nixpkgs/nixos-unstable";
    nixpkgs-terminal.url = "github:NixOS/nixpkgs/nixos-unstable";
    nixpkgs-js.url       = "github:NixOS/nixpkgs/nixos-unstable";
    nixpkgs-python.url   = "github:NixOS/nixpkgs/nixos-unstable";
    nixpkgs-cloud.url    = "github:NixOS/nixpkgs/nixos-unstable";

    # The same rolling branch, locked separately, for the database tools only
    # (hosts/hypr-nix/unstable/dbs.nix). First of the update groups planned in
    # context-v/plans/Split-Unstable-into-Update-Groups.md: bumping it moves
    # surrealdb + turso-cli and nothing else. Locked on 2026-11-27 to 1c89083,
    # the last rev whose surrealdb 3.0.0 builds — at 2786a2a it fails on
    # libzstd and isn't in the binary cache.
    nixpkgs-dbs.url = "github:NixOS/nixpkgs/nixos-unstable";

    home-manager = {
      url = "github:nix-community/home-manager/release-26.05";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # Declarative disk partitioning, used only at install time.
    disko = {
      url = "github:nix-community/disko";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # Zen Browser isn't in nixpkgs proper yet; this community flake is the
    # one linked from the official NixOS wiki's Zen Browser page.
    zen-browser = {
      url = "github:youwen5/zen-browser-flake";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # Declarative KDE Plasma settings — used here to default Plasma to a dark
    # color scheme. Home-Manager module, wired via sharedModules below.
    plasma-manager = {
      url = "github:nix-community/plasma-manager";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.home-manager.follows = "home-manager";
    };

    # Hunk — terminal diff viewer. Not in nixpkgs; ships its own flake. NOT
    # following our nixpkgs (its bun2nix build wants its own pin), which just
    # means a second nixpkgs entry in flake.lock — harmless.
    hunk.url = "github:modem-dev/hunk";

    # Rex (Superlogical's terminal multiplexer) — prebuilt release binary plus
    # NixOS/home-manager modules, published by Superlogical. Preview channel:
    # there is no stable release yet. Its own update layer:
    # `nix flake update rex`. Used by lossless-vps (home/mps/server.nix) only.
    rex = {
      url = "https://pkgs.superlogical.com/rex/nix/preview.tar.gz";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs = { self, nixpkgs, home-manager, disko, ... }@inputs:
    {
      # No `system` argument here on purpose: the platform is declared by the
      # host itself, as `nixpkgs.hostPlatform` in configuration.nix. Passing
      # `system` to nixosSystem is the older idiom and is what populates the
      # deprecated `pkgs.system`, the warning silenced in c8e9073. Keeping the
      # platform next to the hardware it describes also means a second host
      # can differ without touching this file.
      nixosConfigurations.hypr-nix = nixpkgs.lib.nixosSystem {
        specialArgs = { inherit inputs; };
        modules = [
          # disko.nixosModules.disko and disko-config.nix are deliberately
          # NOT imported here: the laptop's disk is already partitioned
          # (vanilla installer already ran), and its real
          # hardware-configuration.nix already declares the correct
          # fileSystems — importing disko's own guess on top would
          # conflict with that. Re-add both if this host is ever
          # reinstalled from scratch onto a blank disk.
          ./hosts/hypr-nix/configuration.nix

          home-manager.nixosModules.home-manager
          {
            home-manager.useGlobalPkgs = true;
            home-manager.useUserPackages = true;
            # Make the plasma-manager module available inside home.nix.
            home-manager.sharedModules = [ inputs.plasma-manager.homeModules.plasma-manager ];
            home-manager.users.mps = import ./home/mps/home.nix;
            home-manager.extraSpecialArgs = { inherit inputs; };
          }
        ];
      };

      # Headless dev box on Hostinger, reached over Tailscale only. Shares the
      # unstable update groups and the shell/dev-tools half of the home config
      # with hypr-nix; none of the desktop. See hosts/lossless-vps/.
      nixosConfigurations.lossless-vps = nixpkgs.lib.nixosSystem {
        specialArgs = { inherit inputs; };
        modules = [
          ./hosts/lossless-vps/configuration.nix

          home-manager.nixosModules.home-manager
          {
            home-manager.useGlobalPkgs = true;
            home-manager.useUserPackages = true;
            home-manager.users.mps = import ./home/mps/server.nix;
            home-manager.extraSpecialArgs = { inherit inputs; };
          }
        ];
      };
    };
}
