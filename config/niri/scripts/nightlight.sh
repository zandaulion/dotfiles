#!/usr/bin/env bash
set -euo pipefail

# Optional local overrides (LAT, LON, SUNRISE, SUNSET, TEMP_NIGHT, TEMP_DAY, TEMP_WARM)
# Stored outside dotfiles repo in ~/.config/niri/nightlight.env
ENV_FILE="$HOME/.config/niri/nightlight.env"
LAT=""
LON=""
SUNRISE="07:00"
SUNSET="19:30"
TEMP_NIGHT="4200"
TEMP_DAY="6500"
TEMP_WARM="4000"

if [[ -f "$ENV_FILE" ]]; then
  # shellcheck disable=SC1090
  source "$ENV_FILE"
fi

notify_waybar() {
  pkill -RTMIN+8 waybar 2>/dev/null || true
}

start_auto() {
  pkill -x wlsunset 2>/dev/null || true
  if [[ -n "$LAT" && -n "$LON" ]]; then
    setsid -f wlsunset -l "$LAT" -L "$LON" -t "$TEMP_NIGHT" -T "$TEMP_DAY" </dev/null >/dev/null 2>&1
  else
    setsid -f wlsunset -S "$SUNRISE" -s "$SUNSET" -t "$TEMP_NIGHT" -T "$TEMP_DAY" </dev/null >/dev/null 2>&1
  fi
}

start_warm() {
  pkill -x wlsunset 2>/dev/null || true
  setsid -f wlsunset -t "$TEMP_WARM" -T "$((TEMP_WARM + 1))" </dev/null >/dev/null 2>&1
}

case "${1:-status}" in
  autostart)
    if ! pgrep -x wlsunset >/dev/null 2>&1; then
      start_auto
    fi
    ;;
  toggle)
    if pgrep -x wlsunset >/dev/null 2>&1; then
      pkill -x wlsunset 2>/dev/null || true
    else
      start_auto
    fi
    sleep 0.1
    notify_waybar
    ;;
  warm)
    if pgrep -af "wlsunset -t $TEMP_WARM" >/dev/null 2>&1; then
      start_auto
    else
      start_warm
    fi
    sleep 0.1
    notify_waybar
    ;;
  status)
    if pgrep -af "wlsunset -t $TEMP_WARM" >/dev/null 2>&1; then
      printf '{"text":"","class":"warm","tooltip":"Night Light: Forced Warm (%sK)\\nLeft-click: turn off · Right-click: auto schedule"}\n' "$TEMP_WARM"
    elif pgrep -x wlsunset >/dev/null 2>&1; then
      printf '{"text":"","class":"on","tooltip":"Night Light: Auto (%sK after sunset)\\nLeft-click: turn off · Right-click: force warm now"}\n' "$TEMP_NIGHT"
    else
      printf '{"text":"","class":"off","tooltip":"Night Light: Off\\nLeft-click: enable auto · Right-click: force warm now"}\n'
    fi
    ;;
esac
