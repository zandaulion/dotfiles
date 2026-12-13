#!/usr/bin/env bash
set -euo pipefail

if command -v wlogout >/dev/null 2>&1; then
  if pgrep -x wlogout >/dev/null 2>&1; then
    pkill -x wlogout
    exit 0
  fi
  exec wlogout -b 5 -c 24 -L 240 -R 240 -T 410 -B 410 -p layer-shell -n
fi

# Fallback to Rofi menu if wlogout is unavailable
CHOICE=$(printf "Lock\nSuspend\nLog out (Niri)\nReboot\nShut down" | rofi -dmenu -p "" -theme-str 'window { width: 280px; } entry { placeholder: "Power..."; } listview { lines: 5; }')

case "${CHOICE:-}" in
  "Lock")
    __HOME__/.config/niri/scripts/lock.sh
    ;;
  "Suspend")
    __HOME__/.config/niri/scripts/lock.sh && systemctl suspend
    ;;
  "Log out (Niri)")
    niri msg action quit --skip-confirmation
    ;;
  "Reboot")
    systemctl reboot
    ;;
  "Shut down")
    systemctl poweroff
    ;;
esac
