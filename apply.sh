#!/usr/bin/env bash
# Restore dotfiles & gsettings from the current Git checkout of this repo.
# Automatically backs up existing live files to ~/.cache/dotfiles-backup/<timestamp> first.
# Usage:
#   ./apply.sh            # apply configs + gsettings + live reload
#   ./apply.sh --dry-run  # preview without modifying anything
set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DRY_RUN=0
[[ "${1:-}" == "--dry-run" ]] && DRY_RUN=1

BACKUP_DIR="${XDG_CACHE_HOME:-$HOME/.cache}/dotfiles-backup/$(date +%Y%m%d-%H%M%S)"

install_expanded() {
  local src="$1"
  local dst="$2"
  if [[ "$DRY_RUN" -eq 1 ]]; then
    echo "[dry-run] $src -> $dst"
    return
  fi

  if [[ -f "$dst" ]]; then
    local rel_backup="${dst#"$HOME"/}"
    mkdir -p "$BACKUP_DIR/$(dirname "$rel_backup")"
    cp -a "$dst" "$BACKUP_DIR/$rel_backup"
  fi

  mkdir -p "$(dirname "$dst")"
  python3 - "$src" "$dst" "$HOME" <<'PY'
import shutil, sys
from pathlib import Path

src, dst, home = Path(sys.argv[1]), Path(sys.argv[2]), sys.argv[3]
data = src.read_text(encoding="utf-8")
data = data.replace("__HOME__", home)
dst.write_text(data, encoding="utf-8")
shutil.copymode(src, dst)
PY
}

# 1. Restore ~/.config files
while IFS= read -r -d '' file; do
  rel="${file#"$REPO_DIR/config/"}"
  install_expanded "$file" "$HOME/.config/$rel"
done < <(find "$REPO_DIR/config" -type f -print0 | sort -z)

# 2. Restore ~/.bashrc.d/10-rice.sh
if [[ -f "$REPO_DIR/bashrc.d/10-rice.sh" ]]; then
  install_expanded "$REPO_DIR/bashrc.d/10-rice.sh" "$HOME/.bashrc.d/10-rice.sh"
fi

# 3. Restore Firefox minimal chrome into detected *.default-release profile
FF_PROFILE=""
for base in "$HOME/.config/mozilla/firefox" "$HOME/.mozilla/firefox"; do
  if [[ -d "$base" ]]; then
    FF_PROFILE="$(find "$base" -maxdepth 1 -type d -name '*.default-release' | head -n 1 || true)"
    [[ -n "$FF_PROFILE" ]] && break
  fi
done

if [[ -n "$FF_PROFILE" ]]; then
  [[ -f "$REPO_DIR/firefox/user.js" ]] && install_expanded "$REPO_DIR/firefox/user.js" "$FF_PROFILE/user.js"
  [[ -f "$REPO_DIR/firefox/chrome/userChrome.css" ]] && install_expanded "$REPO_DIR/firefox/chrome/userChrome.css" "$FF_PROFILE/chrome/userChrome.css"
fi

if [[ "$DRY_RUN" -eq 1 ]]; then
  echo "[dry-run] Would apply gsettings from $REPO_DIR/gsettings.conf and reload desktop services."
  exit 0
fi

# 4. Restore active Waybar theme symlink & sync all apps
if [[ -f "$REPO_DIR/active-theme.txt" ]]; then
  THEME_SLUG="$(tr -d '[:space:]' < "$REPO_DIR/active-theme.txt")"
  if [[ -n "$THEME_SLUG" && -f "$HOME/.config/waybar/themes/${THEME_SLUG}.css" ]]; then
    ln -sfn "themes/${THEME_SLUG}.css" "$HOME/.config/waybar/colors.css"
    if [[ -x "$HOME/.config/niri/scripts/waybar-theme.sh" ]]; then
      "$HOME/.config/niri/scripts/waybar-theme.sh" "$THEME_SLUG" || true
    fi
  fi
fi

# 5. Apply gsettings
if [[ -f "$REPO_DIR/gsettings.conf" ]]; then
  # shellcheck disable=SC1091
  source "$REPO_DIR/gsettings.conf"
  [[ -n "${ICON_THEME:-}" ]] && gsettings set org.gnome.desktop.interface icon-theme "$ICON_THEME"
  [[ -n "${CURSOR_THEME:-}" ]] && gsettings set org.gnome.desktop.interface cursor-theme "$CURSOR_THEME"
  [[ -n "${MONOSPACE_FONT:-}" ]] && gsettings set org.gnome.desktop.interface monospace-font-name "$MONOSPACE_FONT"

  PTYXIS_UUID="$(gsettings get org.gnome.Ptyxis default-profile-uuid 2>/dev/null | tr -d "'" || true)"
  if [[ -n "$PTYXIS_UUID" && -n "${PTYXIS_OPACITY:-}" ]]; then
    gsettings set "org.gnome.Ptyxis.Profile:/org/gnome/Ptyxis/Profiles/${PTYXIS_UUID}/" opacity "$PTYXIS_OPACITY"
  fi
fi

# 6. Reload user systemd & desktop daemons
systemctl --user daemon-reload 2>/dev/null || true
if command -v niri >/dev/null 2>&1; then
  niri validate || true
fi
systemctl --user restart waybar.service 2>/dev/null || true
command -v swaync-client >/dev/null 2>&1 && swaync-client -rs >/dev/null 2>&1 || true

echo "Applied dotfiles successfully."
[[ -d "$BACKUP_DIR" ]] && echo "Previous live files backed up to: $BACKUP_DIR"
