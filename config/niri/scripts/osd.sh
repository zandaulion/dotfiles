#!/usr/bin/env bash
set -euo pipefail

WOB_SOCK="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}/wob.sock"

send_wob() {
  local val="$1"
  local style="${2:-}"
  if [[ -p "$WOB_SOCK" ]] && pgrep -x wob >/dev/null 2>&1; then
    if [[ -n "$style" ]]; then
      printf '%s %s\n' "$val" "$style" > "$WOB_SOCK" &
    else
      printf '%s\n' "$val" > "$WOB_SOCK" &
    fi
  fi
}

case "${1:-}" in
  vol-up)
    wpctl set-volume @DEFAULT_AUDIO_SINK@ 0.05+ -l 1.0
    vol=$(wpctl get-volume @DEFAULT_AUDIO_SINK@ | awk '{printf "%d", $2 * 100}')
    send_wob "$vol"
    ;;
  vol-down)
    wpctl set-volume @DEFAULT_AUDIO_SINK@ 0.05-
    vol=$(wpctl get-volume @DEFAULT_AUDIO_SINK@ | awk '{printf "%d", $2 * 100}')
    send_wob "$vol"
    ;;
  vol-mute)
    wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle
    if wpctl get-volume @DEFAULT_AUDIO_SINK@ | grep -q MUTED; then
      send_wob 0 muted
    else
      vol=$(wpctl get-volume @DEFAULT_AUDIO_SINK@ | awk '{printf "%d", $2 * 100}')
      send_wob "$vol"
    fi
    ;;
  bright-up)
    brightnessctl --class=backlight set +5% >/dev/null
    pct=$(brightnessctl --class=backlight -m | awk -F, '{gsub(/%/,"",$4); print $4}')
    send_wob "$pct" bright
    ;;
  bright-down)
    brightnessctl --class=backlight set 5%- >/dev/null
    pct=$(brightnessctl --class=backlight -m | awk -F, '{gsub(/%/,"",$4); print $4}')
    send_wob "$pct" bright
    ;;
esac
