#!/usr/bin/env bash
set -euo pipefail

# Prefer hyprlock (native parallel fingerprint + password unlock)
if command -v hyprlock >/dev/null 2>&1; then
  if [[ "${1:-}" == "--prep-only" ]]; then
    exit 0
  fi
  # Avoid spawning duplicate instances (e.g., power-menu + swayidle before-sleep)
  if pgrep -x hyprlock >/dev/null 2>&1; then
    exit 0
  fi
  # Detach like `swaylock -f` so callers like `lock.sh && systemctl suspend`
  # and `swayidle before-sleep` lock immediately and then continue cleanly.
  setsid -f hyprlock --immediate-render </dev/null >/dev/null 2>&1
  sleep 0.4
  exit 0
fi

WALL_LINK="$HOME/.config/niri/current-wallpaper"
CACHE_DIR="${XDG_CACHE_HOME:-$HOME/.cache}/swaylock-blur"
mkdir -p "$CACHE_DIR"

WALL_SRC=""
if [[ -e "$WALL_LINK" ]]; then
  WALL_SRC="$(readlink -f "$WALL_LINK" || true)"
fi

LOCK_IMG=""
if [[ -n "$WALL_SRC" && -f "$WALL_SRC" ]] && command -v magick >/dev/null 2>&1; then
  HASH="$(printf '%s' "$WALL_SRC" | sha256sum | cut -c1-16)"
  CACHE_IMG="$CACHE_DIR/${HASH}.png"
  if [[ ! -f "$CACHE_IMG" ]]; then
    # Clean old cached blurs to keep cache tiny
    rm -f "$CACHE_DIR"/*.png
    magick "$WALL_SRC" -resize 2560x1600^ -gravity center -extent 2560x1600 \
      -blur 0x18 -fill black -colorize 22% "$CACHE_IMG" 2>/dev/null || true
  fi
  if [[ -f "$CACHE_IMG" ]]; then
    LOCK_IMG="$CACHE_IMG"
  fi
fi

# Support --prep-only for pre-warming the blur cache without locking
if [[ "${1:-}" == "--prep-only" ]]; then
  exit 0
fi

if [[ -n "$LOCK_IMG" ]]; then
  exec swaylock -f -i "$LOCK_IMG"
else
  exec swaylock -f
fi
