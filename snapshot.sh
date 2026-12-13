#!/usr/bin/env bash
# Capture an allowlisted, privacy-scrubbed snapshot of live Niri rice configs into this repo.
# Usage:
#   ./snapshot.sh                 # copy + scrub + privacy audit (does not commit)
#   ./snapshot.sh "commit msg"    # copy + scrub + privacy audit + git commit
set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$REPO_DIR"

# Explicit allowlist of ~/.config paths (files only — never wildcard personal dirs)
CONFIG_FILES=(
  "niri/config.kdl"
  "niri/theme.kdl"
  "niri/scripts/calendar-popup.py"
  "niri/scripts/cheatsheet.sh"
  "niri/scripts/lock.sh"
  "niri/scripts/nightlight.sh"
  "niri/scripts/osd.sh"
  "niri/scripts/power-menu.sh"
  "niri/scripts/wallpaper.sh"
  "niri/scripts/waybar-theme.sh"
  "niri/scripts/wifi-menu.sh"
  "waybar/config.jsonc"
  "waybar/style.css"
  "swaync/config.json"
  "swaync/style.css"
  "rofi/config.rasi"
  "rofi/spotlight.rasi"
  "rofi/colors.rasi"
  "wob/wob.ini"
  "swaylock/config"
  "wlogout/layout"
  "wlogout/style.css"
  "wlogout/colors.css"
  "btop/btop.conf"
  "fastfetch/config.jsonc"
  "vicinae/settings.json"
  "systemd/user/skwd-walld.service.d/niri-only.conf"
  "systemd/user/vicinae.service.d/niri-only.conf"
)

copy_scrubbed() {
  local src="$1"
  local dst="$2"
  mkdir -p "$(dirname "$dst")"
  # Scrub absolute $HOME path to portable __HOME__ placeholder while preserving exec permissions
  python3 - "$src" "$dst" "$HOME" <<'PY'
import os, shutil, sys
from pathlib import Path

src, dst, home = Path(sys.argv[1]), Path(sys.argv[2]), sys.argv[3]
data = src.read_text(encoding="utf-8")
data = data.replace(home, "__HOME__")
dst.write_text(data, encoding="utf-8")
shutil.copymode(src, dst)
PY
}

# Clean managed target dirs first so deleted themes/scripts don't linger
rm -rf "$REPO_DIR/config" "$REPO_DIR/bashrc.d" "$REPO_DIR/firefox"

# 1. Allowlisted ~/.config files
for rel in "${CONFIG_FILES[@]}"; do
  src="$HOME/.config/$rel"
  if [[ -f "$src" ]]; then
    copy_scrubbed "$src" "$REPO_DIR/config/$rel"
  fi
done

# 2. Waybar themes directory (*.css only)
if [[ -d "$HOME/.config/waybar/themes" ]]; then
  for f in "$HOME/.config/waybar/themes"/*.css; do
    [[ -f "$f" ]] || continue
    copy_scrubbed "$f" "$REPO_DIR/config/waybar/themes/$(basename "$f")"
  done
fi

# 3. Record currently active theme slug
if [[ -L "$HOME/.config/waybar/colors.css" ]]; then
  basename "$(readlink "$HOME/.config/waybar/colors.css")" .css > "$REPO_DIR/active-theme.txt"
fi

# 4. Shell rice snippet (never touches ~/.bashrc itself)
if [[ -f "$HOME/.bashrc.d/10-rice.sh" ]]; then
  copy_scrubbed "$HOME/.bashrc.d/10-rice.sh" "$REPO_DIR/bashrc.d/10-rice.sh"
fi

# 5. Firefox minimal chrome ONLY (never prefs.js, cookies, bookmarks, or history)
FF_PROFILE=""
for base in "$HOME/.config/mozilla/firefox" "$HOME/.mozilla/firefox"; do
  if [[ -d "$base" ]]; then
    FF_PROFILE="$(find "$base" -maxdepth 1 -type d -name '*.default-release' | head -n 1 || true)"
    [[ -n "$FF_PROFILE" ]] && break
  fi
done

if [[ -n "$FF_PROFILE" ]]; then
  [[ -f "$FF_PROFILE/user.js" ]] && copy_scrubbed "$FF_PROFILE/user.js" "$REPO_DIR/firefox/user.js"
  [[ -f "$FF_PROFILE/chrome/userChrome.css" ]] && copy_scrubbed "$FF_PROFILE/chrome/userChrome.css" "$REPO_DIR/firefox/chrome/userChrome.css"
fi

# 6. Capture current gsettings values
ICON_THEME="$(gsettings get org.gnome.desktop.interface icon-theme 2>/dev/null | tr -d "'")"
CURSOR_THEME="$(gsettings get org.gnome.desktop.interface cursor-theme 2>/dev/null | tr -d "'")"
MONOSPACE_FONT="$(gsettings get org.gnome.desktop.interface monospace-font-name 2>/dev/null | tr -d "'")"
PTYXIS_UUID="$(gsettings get org.gnome.Ptyxis default-profile-uuid 2>/dev/null | tr -d "'" || true)"
PTYXIS_OPACITY="0.86"
if [[ -n "$PTYXIS_UUID" ]]; then
  PTYXIS_OPACITY="$(gsettings get "org.gnome.Ptyxis.Profile:/org/gnome/Ptyxis/Profiles/${PTYXIS_UUID}/" opacity 2>/dev/null || echo "0.86")"
fi

cat > "$REPO_DIR/gsettings.conf" <<EOF
# Declarative desktop appearance settings applied by apply.sh
# (Ptyxis profile UUID is detected dynamically at apply time.)
ICON_THEME="${ICON_THEME}"
CURSOR_THEME="${CURSOR_THEME}"
MONOSPACE_FONT="${MONOSPACE_FONT}"
PTYXIS_OPACITY="${PTYXIS_OPACITY}"
EOF

# 7. Privacy & secret leak audit (aborts if anything sensitive is detected)
echo "Running privacy audit..."
LEAKS=0

check_pattern() {
  local desc="$1"
  local pattern="$2"
  local ignore_re="${3:-}"
  local matches
  matches="$(grep -rnEI "$pattern" \
    "$REPO_DIR/config" "$REPO_DIR/bashrc.d" "$REPO_DIR/firefox" \
    "$REPO_DIR/gsettings.conf" "$REPO_DIR/active-theme.txt" 2>/dev/null || true)"
  if [[ -n "$ignore_re" && -n "$matches" ]]; then
    matches="$(printf '%s\n' "$matches" | grep -vE "$ignore_re" || true)"
  fi
  if [[ -n "$matches" ]]; then
    echo "PRIVACY CHECK FAILED ($desc):" >&2
    echo "$matches" >&2
    LEAKS=1
  fi
}

check_pattern "hardcoded /home/ path" '/home/[a-zA-Z0-9._-]+' '^[^:]+:[0-9]+:#.*/home/user([^a-zA-Z0-9._-]|$)'
check_pattern "private key header" 'BEGIN [A-Z ]*PRIVATE KEY'
check_pattern "API/auth token prefix" '(ghp_[A-Za-z0-9]{20,}|github_pat_[A-Za-z0-9_]{20,}|sk-[A-Za-z0-9]{20,}|AKIA[0-9A-Z]{16}|Bearer [A-Za-z0-9._-]{16,})'
check_pattern "email address" '[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}'
check_pattern "inline secret assignment" '(api[_-]?key|secret|password|passwd|access[_-]?token)[[:space:]]*[:=][[:space:]]*["'\''][^"'\'']{4,}'

if [[ "$LEAKS" -ne 0 ]]; then
  echo "Aborting snapshot: clean up the flagged lines above before committing." >&2
  exit 1
fi

echo "Privacy audit passed (zero secrets, emails, or /home/ paths)."

if [[ -n "${1:-}" ]]; then
  git add -A
  if git diff --cached --quiet; then
    echo "No changes since last snapshot."
  else
    git commit -m "$1"
    echo "Committed snapshot: $1"
  fi
else
  git status -s
fi
