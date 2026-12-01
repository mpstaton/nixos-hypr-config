# home/mps/shell.nix
#
# fish + starship + git: the shell setup every host shares. Moved out of
# home.nix unchanged so the headless lossless-vps can import it without
# pulling in Hyprland, Plasma, mako and the rest of the desktop. The laptop
# still gets it through home.nix's imports, so its build is identical.
{ pkgs, ... }:

{
  ####################################################################
  # Shell — fish + starship
  # (Arch/Garuda-only aliases dropped: pacman/paru/reflector/garuda-update/
  # meld-pacdiff. NixOS equivalents added where one makes sense.)
  ####################################################################
  programs.fish = {
    enable = true;
    interactiveShellInit = ''
      set fish_greeting
      set VIRTUAL_ENV_DISABLE_PROMPT "1"
      set -xU MANPAGER "sh -c 'col -bx | bat -l man -p'"
      set -xU MANROFFOPT "-c"
      set -U __done_min_cmd_duration 10000
      set -U __done_notification_urgency_level low
    '';
    shellAliases = {
      ls = "eza -al --color=always --group-directories-first --icons";
      lsz = "eza -al --color=always --total-size --group-directories-first --icons";
      la = "eza -a --color=always --group-directories-first --icons";
      ll = "eza -l --color=always --group-directories-first --icons";
      lt = "eza -aT --color=always --group-directories-first --icons";
      cat = "bat --style header --style snip --style changes --style header";
      ".." = "cd ..";
      "..." = "cd ../..";
      "...." = "cd ../../..";
      grep = "ugrep --color=auto";
      # superfile's docs call it `spf`, but the nixpkgs build only installs
      # `superfile`.
      spf = "superfile";
      # NixOS equivalents of the old Garuda maintenance aliases
      upd = "sudo nixos-rebuild switch --flake ~/code/nixos-hypr-config#hypr-nix";
      updflake = "nix flake update --flake ~/code/nixos-hypr-config";
      gc = "sudo nix-collect-garbage --delete-older-than 30d";
      rollback = "sudo nixos-rebuild switch --rollback";
    };
    functions = {
      backup = "cp $argv[1] $argv[1].bak";
    };
  };

  # Starship is enabled here for the fish integration only — the prompt
  # itself lives in the nix-hypr-dotfiles stow repo, at
  # starship/.config/starship.toml.
  #
  # Deliberately no `settings`. Home Manager only writes
  # ~/.config/starship.toml when settings != {} (see the module's
  # `hasGeneratedConfig`), so leaving it empty frees that path for stow to
  # own. Add a single setting here and HM reclaims the file, which makes
  # `stow starship` fail on a conflict.
  #
  # This follows the same rule as hypr/waybar/wofi/ghostty: config that gets
  # tuned often belongs in the stow repo, where an edit takes effect on the
  # next prompt instead of on the next rebuild.
  programs.starship.enable = true;

  programs.git = {
    enable = true;
    # CHANGE ME
    settings.user.name = "mpstaton";
    settings.user.email = "mpstaton@gmail.com";
  };
}
