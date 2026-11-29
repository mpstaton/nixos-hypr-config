# Bedtime mode: less blue light at night.
#
# hyprsunset (the Hypr ecosystem's blue-light filter) warms the screen in
# steps through the evening and goes back to normal in the morning. It
# applies the step for the current time at login, so a late login still
# comes up warm.
#
# `bedtime` overrides the schedule, and `bedtime status` feeds the waybar
# module (custom/bedtime in nix-hypr-dotfiles/waybar):
#   bedtime on          amber now (2600K, slightly dimmer)
#   bedtime off         normal colors (color-sensitive work, a game)
#   bedtime auto        back to the schedule
#   bedtime 3800        any color temperature in Kelvin
#   bedtime warmer      250K warmer; `cooler` is 250K cooler
#   bedtime cycle       auto -> on -> off -> auto (waybar right-click)
#
# hyprsunset can't report whether it's in identity (normal) mode: after
# `identity` it still reports the last temperature. So `bedtime` keeps its
# own mode in $XDG_RUNTIME_DIR/bedtime-mode, and in auto mode the status
# comes from the same schedule hyprsunset uses (below).
{ pkgs, lib, ... }:

let
  # The schedule, one entry per step. kelvin = null means normal colors.
  schedule = [
    { hour = 7;  kelvin = null; label = "day"; }
    { hour = 20; kelvin = 4500; label = "evening"; }
    { hour = 22; kelvin = 3400; label = "late"; }
    { hour = 0;  kelvin = 2600; gamma = 0.9; label = "bedtime"; }
  ];

  toProfile = s:
    { time = "${toString s.hour}:00"; }
    // (if s.kelvin == null then { identity = true; } else { temperature = s.kelvin; })
    // lib.optionalAttrs (s ? gamma) { inherit (s) gamma; };

  # The step in force at hour $h is the latest one that started at or
  # before it. Every hour is >= 0, so the 0:00 step catches the rest.
  byHourDesc = lib.sort (a: b: a.hour > b.hour) schedule;
  autoLookup = lib.concatMapStringsSep "\n  el" (s: ''
    if [ "$h" -ge ${toString s.hour} ]; then label=${s.label}; kelvin=${if s.kelvin == null then "" else toString s.kelvin}
  '') byHourDesc + "  fi";

  bedtime = pkgs.writeShellScriptBin "bedtime" ''
    state="''${XDG_RUNTIME_DIR:-/tmp}/bedtime-mode"
    hs() { hyprctl hyprsunset "$@" >/dev/null; }
    mode() { cat "$state" 2>/dev/null || echo auto; }
    refresh() { pkill -RTMIN+9 waybar 2>/dev/null || true; }

    set_kelvin() {
      k=$1
      [ "$k" -lt 1000 ] && k=1000
      [ "$k" -gt 6500 ] && k=6500
      hs temperature "$k" && echo "$k" >"$state"
    }

    status() {
      h=$(date +%-H)
      m=$(mode)
      case "$m" in
        off)
          text=" off"; class=off
          tip="Bedtime mode off: normal colors" ;;
        auto)
          ${autoLookup}
          if [ -z "$kelvin" ]; then
            text=""; class=day; tip="Schedule: $label, normal colors"
          else
            text=" ''${kelvin}K"; class=warm; tip="Schedule: $label, ''${kelvin}K"
          fi ;;
        *)
          text=" ''${m}K"; class=manual
          tip="Manual: ''${m}K (Schedule button in the sliders returns to it)" ;;
      esac
      tip="$tip\nClick: sliders  ·  Right-click: auto → on → off\nScroll: warmer / cooler"
      printf '{"text":"%s","class":"%s","alt":"%s","tooltip":"%s"}\n' \
        "$text" "$class" "$m" "$tip"
    }

    case "''${1:-on}" in
      on)     set_kelvin 2600 && hs gamma 90 ;;
      off)    hs identity && hs gamma 100 && echo off >"$state" ;;
      auto)   rm -f "$state"; systemctl --user restart hyprsunset.service ;;
      cycle)
        case "$(mode)" in
          auto) "$0" on ;;
          off)  "$0" auto ;;
          *)    "$0" off ;;
        esac
        exit ;;
      warmer|cooler)
        cur=$(hyprctl hyprsunset temperature 2>/dev/null)
        [ "$(mode)" = off ] && cur=6500
        case "$cur" in ""|*[!0-9]*) cur=6500 ;; esac
        if [ "$1" = warmer ]; then set_kelvin $((cur - 250)); else set_kelvin $((cur + 250)); fi ;;
      status) status; exit ;;
      *[!0-9]*|"")
        echo "usage: bedtime [on|off|auto|cycle|warmer|cooler|status|<kelvin>]" >&2
        exit 1 ;;
      *)      set_kelvin "$1" ;;
    esac
    refresh
  '';
in
{
  services.hyprsunset = {
    enable = true;
    settings.profile = map toProfile schedule;
  };

  home.packages = [ bedtime ];
}
