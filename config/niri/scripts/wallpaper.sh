#!/usr/bin/env bash
set -euo pipefail

WALL_DIR="$HOME/Pictures/wallpapers"
LINK="$HOME/.config/niri/current-wallpaper"

if [[ ! -d "$WALL_DIR" ]]; then
  notify-send "Wallpaper Picker" "Folder not found: $WALL_DIR"
  exit 1
fi

mapfile -d '' FILES < <(find "$WALL_DIR" -maxdepth 2 -type f \( -iname '*.png' -o -iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.webp' \) -print0 | sort -z)

if [[ ${#FILES[@]} -eq 0 ]]; then
  notify-send "Wallpaper Picker" "No images found in $WALL_DIR"
  exit 1
fi

CHOICE=$(
  for f in "${FILES[@]}"; do
    printf '%s\0icon\x1f%s\n' "$(basename "$f")" "$f"
  done | rofi -dmenu -i -p "" \
    -theme-str 'window { width: 640px; } entry { placeholder: "Pick a wallpaper..."; } listview { lines: 5; } element-icon { size: 72px; } element { padding: 6px 10px; }'
)

[[ -z "${CHOICE:-}" ]] && exit 0

TARGET=""
for f in "${FILES[@]}"; do
  if [[ "$(basename "$f")" == "$CHOICE" ]]; then
    TARGET="$f"
    break
  fi
done

[[ -z "$TARGET" ]] && exit 1

ln -sfn "$TARGET" "$LINK"
pkill -x swaybg || true
niri msg action spawn -- swaybg -m fill -i "$LINK"
