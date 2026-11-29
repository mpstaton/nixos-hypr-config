# Keyboard backlight: the glow under the keys.
#
# The System76 keyboard light is the LED `system76_acpi::kbd_backlight`
# (0-255). brightnessctl sets it through logind, so no sudo. systemd-backlight
# saves the level at shutdown and restores it at boot, so whatever you leave
# it at sticks.
#
# `kbdlight` steps through a few levels, mostly at the dim end, and
# `kbdlight status` feeds the waybar module (custom/kbdlight in
# nix-hypr-dotfiles/waybar):
#   kbdlight up / down   one step brighter / dimmer (waybar scroll)
#   kbdlight toggle      off <-> the last level it was on (waybar right-click)
#   kbdlight 48          any raw level, 0-255
#   kbdlight get         the current raw level
{ pkgs, ... }:

let
  device = "system76_acpi::kbd_backlight";
  levels = "0 12 24 48 96 160 255";

  kbdlight = pkgs.writeShellScriptBin "kbdlight" ''
    dev='${device}'
    last="''${XDG_RUNTIME_DIR:-/tmp}/kbdlight-last"
    get() { ${pkgs.brightnessctl}/bin/brightnessctl -d "$dev" get; }
    set_level() {
      l=$1
      [ "$l" -lt 0 ] && l=0
      [ "$l" -gt 255 ] && l=255
      ${pkgs.brightnessctl}/bin/brightnessctl -q -d "$dev" set "$l"
      [ "$l" -gt 0 ] && echo "$l" >"$last"
    }
    refresh() { pkill -RTMIN+10 waybar 2>/dev/null || true; }

    case "''${1:-toggle}" in
      up)
        cur=$(get); next=255
        for l in ${levels}; do [ "$l" -gt "$cur" ] && { next=$l; break; }; done
        set_level "$next" ;;
      down)
        cur=$(get); next=0
        for l in ${levels}; do [ "$l" -lt "$cur" ] && next=$l; done
        set_level "$next" ;;
      toggle)
        if [ "$(get)" -gt 0 ]; then
          get >"$last"; set_level 0
        else
          set_level "$(cat "$last" 2>/dev/null || echo 48)"
        fi ;;
      get) get; exit ;;
      status)
        cur=$(get); pct=$(( cur * 100 / 255 ))
        # Nerd Font icons: keyboard-off U+F0310, keyboard U+F030C
        if [ "$cur" -eq 0 ]; then text=$'\U000F0310'; class=off; else text=$'\U000F030C'" ''${pct}%"; class=on; fi
        printf '{"text":"%s","class":"%s","percentage":%d,"tooltip":"%s"}\n' \
          "$text" "$class" "$pct" \
          "Keyboard light: $cur/255\nClick: sliders  ·  Right-click: on / off\nScroll: brighter / dimmer"
        exit ;;
      *[!0-9]*|"")
        echo "usage: kbdlight [up|down|toggle|get|status|<0-255>]" >&2
        exit 1 ;;
      *) set_level "$1" ;;
    esac
    refresh
  '';
in
{
  home.packages = [ kbdlight ];
}
