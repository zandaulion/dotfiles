# AGENTS.md — Replication Runbook for AI Coding Agents

This document instructs AI coding agents (Antigravity, Claude Code, Codex, Cursor, etc.) on how to safely replicate this **Fedora + Niri 26.04** desktop setup on another user’s machine.

---

## Core Guardrails

1. **Never overwrite user files without a backup.** `apply.sh` backs up existing files to `~/.cache/dotfiles-backup/<timestamp>/`, and supports `--dry-run` first.
2. **Never break an existing GNOME (or KDE) session.** Keep all Niri daemons inside `~/.config/niri/config.kdl` and keep `niri-only.conf` systemd drop-ins (`systemd-xdg-autostart-condition "niri" ""`) on services like `skwd-walld` and `vicinae`.
3. **Never copy hardware settings blindly.** Monitor connectors, refresh rates, scaling, backlight devices, CPU temperature sensors, batteries, and Night Light coordinates vary per machine—detect and adapt every one in Step 4.
4. **Never commit personal data back into the repo.** If the user forks or uses `snapshot.sh`, verify the built-in privacy audit passes (no `/home/<user>` paths, emails, tokens, keys, or Firefox `prefs.js`/bookmarks/cookies).
5. **Confirm before enabling third-party COPRs or running `sudo dnf`.** Ask the user if they want the optional COPRs (`vicinae`, `skwd-wall-v2`) or prefer official-repo-only fallbacks (`rofi`, `swaybg`).

---

## 1. Preflight & Hardware Discovery

Run read-only checks first to inspect the target machine:

```bash
cat /etc/os-release | head -n 6
echo "DESKTOP=$XDG_CURRENT_DESKTOP SESSION=$XDG_SESSION_TYPE"
niri --version 2>/dev/null || echo "niri not installed yet"
ls /sys/class/backlight/ 2>/dev/null || echo "no backlight (desktop?)"
ls /sys/class/power_supply/ 2>/dev/null || echo "no battery (desktop?)"
grep -H "" /sys/class/hwmon/hwmon*/name 2>/dev/null || true
ls -d ~/.config/mozilla/firefox/*.default-release ~/.mozilla/firefox/*.default-release 2>/dev/null || true
```

Also ask the user briefly:
- Do they want the optional COPRs: **`vicinae`** (Raycast-style launcher) and **`skwd-wall-v2`** (animated/video wallpapers), or official-repo-only fallbacks (`rofi` + `swaybg`)?
- What is their approximate **city or lat/lon** for `wlsunset` Night Light (or do they want Night Light disabled)?
- Do they want the **minimal Firefox `userChrome.css`** (designed for native vertical tabs `sidebar.verticalTabs = true`)?
- Which of the 6 themes would they like to start on (`monochrome-glass`, `tokyo-night`, `catppuccin-mocha`, `gruvbox-dark`, `nord`, `rose-pine`)?

---

## 2. Install Packages

### Official Fedora Packages (from `packages.txt`)
Check Fedora version compatibility (built and verified on **Fedora 45** with **Niri 26.04**; Niri `< 26.04` does not support the `blur { ... }` and `background-effect { ... }` blocks—if the user has an older Niri release, comment out `blur` and `background-effect` blocks before running `niri validate`).

```bash
sudo dnf install $(grep -Ev '^\s*(#|$)' packages.txt)
```

*(Note: On some Fedora versions `rofi-wayland` may be packaged simply as `rofi`—verify with `dnf info rofi-wayland rofi` if `dnf` reports a missing package name.)*

### Optional COPRs (only if user opted in)
```bash
sudo dnf copr enable scottames/vicinae && sudo dnf install vicinae
sudo dnf copr enable piixini/skwd-wall-v2 && sudo dnf install skwd-wall-v2
```

If the user **declined** a COPR:
- **No `vicinae`:** After applying, update `Mod+D` in `~/.config/niri/config.kdl` to `{ spawn "rofi" "-show" "drun"; }` and remove `~/.config/systemd/user/vicinae.service.d/`.
- **No `skwd-wall-v2`:** Uncomment the `swaybg` startup line in `~/.config/niri/config.kdl`, point `~/.config/niri/current-wallpaper` at an image of their choice, and remove `~/.config/systemd/user/skwd-walld.service.d/`.

---

## 3. Dry-Run & Apply Configs

```bash
./apply.sh --dry-run
./apply.sh
```

What `apply.sh` does automatically:
- Backs up overwritten live files to `~/.cache/dotfiles-backup/<YYYYMMDD-HHMMSS>/`.
- Expands `__HOME__` placeholders to the target user’s `$HOME`.
- Detects the user’s `*.default-release` Firefox profile and installs `user.js` + `chrome/userChrome.css` (skipping cleanly if Firefox isn’t present; remove those two files if the user declined Firefox chrome).
- Detects the user’s Ptyxis `default-profile-uuid` dynamically via `gsettings` and sets `opacity` to `0.86`, plus `Papirus-Dark` icons, `breeze_cursors`, and `JetBrains Mono 11`.
- Restores the Waybar theme symlink and runs `waybar-theme.sh` to sync all components.

> **Important:** `apply.sh` does **not** touch `~/.bashrc`; it installs `~/.bashrc.d/10-rice.sh`. Verify that `~/.bashrc` sources `~/.bashrc.d/*` (standard on Fedora). If not, append a standard `~/.bashrc.d` loop with the user’s permission.

---

## 4. Adapt Hardware-Specific Settings

Update these live files under `~/.config/` based on Step 1 discovery:

| Target File | Setting to Adapt | How to Detect / Replace |
| :--- | :--- | :--- |
| `~/.config/niri/config.kdl` | `output "eDP-1" { mode "2560x1600@144.000"; scale 1.25; ... }` | Run `niri msg outputs` (once inside Niri) or comment out the hardcoded `output` block on first boot so Niri auto-detects monitors cleanly, then tune mode/scale/VRR. |
| `~/.config/niri/config.kdl` | `xkb` keyboard layout comment / defaults | Empty `xkb {}` inherits `localectl` automatically—leave empty unless user asks for multi-layout switching. |
| `~/.config/niri/scripts/lock.sh` | `-resize 2560x1600^ -extent 2560x1600` | Replace with target primary monitor resolution (e.g. `1920x1080` or `3840x2160`). |
| `~/.config/waybar/config.jsonc` & `~/.config/swaync/config.json` | `"device": "intel_backlight"` | Replace with directory name from `ls /sys/class/backlight/` (e.g. `amdgpu_bl0`), or remove `backlight` module on desktops. |
| `~/.config/waybar/config.jsonc` | `"hwmon-path-abs": "/sys/devices/platform/coretemp.0/hwmon"` | Check `grep -H "" /sys/class/hwmon/hwmon*/name`. On AMD CPUs (`k10temp`), find the `Tctl` `temp*_input` path under `/sys/devices/pci*/.../hwmon` (or remove `hwmon-path-abs` to let Waybar auto-detect). |
| `~/.config/waybar/config.jsonc` | `"bat": "BAT0"`, `"adapter": "AC0"` | Replace with names from `ls /sys/class/power_supply/`, or remove `battery` & `power-profiles-daemon` on desktops if unsupported. |
| `~/.config/niri/nightlight.env` *(create locally — untracked)* | Optional `LAT` / `LON` for solar sunset | By default `nightlight.sh` uses a `07:00`–`19:30` schedule. To use exact solar sunrise/sunset, create `~/.config/niri/nightlight.env` with `LAT="..."` and `LON="..."`. |
| `~/.config/niri/scripts/calendar-popup.py` | `application_id="dev.zandaulion.WaybarCalendar"` | Optional: leave as-is (functional GTK4 app ID) or rename. |

If the user wants native Firefox vertical tabs (matching `userChrome.css`), remind them to toggle **Settings → General → Browser Layout → Vertical tabs** (or add `user_pref("sidebar.verticalTabs", true);` to `user.js`) and restart Firefox.

---

## 5. Enable Services & Verify

```bash
systemctl --user daemon-reload
systemctl --user enable waybar.service

# Only if installed:
systemctl --user enable skwd-walld.service 2>/dev/null || true
systemctl --user enable vicinae.service 2>/dev/null || true
```

### Verification Checklist (run inside a Niri session)
1. **Niri config & GLSL shaders:**
   ```bash
   niri validate
   journalctl --user -u niri.service --since "2 minutes ago" --no-pager | grep -iE "warn|error|shader" || echo "Niri clean"
   ```
2. **Waybar height, modules & CSS:**
   ```bash
   systemctl --user restart waybar.service && sleep 1
   systemctl --user is-active waybar.service
   journalctl --user -u waybar.service --since "15 seconds ago" --no-pager | grep -iE "warn|error|minimum height" || echo "Waybar clean"
   ```
3. **Theme sync across all apps:**
   ```bash
   ~/.config/niri/scripts/waybar-theme.sh <chosen-theme-slug>
   swaync-client -rs
   ```
4. **Lock blur cache & shell syntax:**
   ```bash
   ~/.config/niri/scripts/lock.sh --prep-only
   bash -n ~/.bashrc.d/10-rice.sh
   ```
5. **Confirm GNOME stays untouched:** Verify `skwd-walld.service.d/niri-only.conf` and `vicinae.service.d/niri-only.conf` contain `ExecCondition=/usr/lib/systemd/systemd-xdg-autostart-condition "niri" ""`, and `waybar.service` skips GNOME (`systemctl --user cat waybar.service`).

---

## 6. Rollback

If the user wants to undo everything:
1. Restore their pre-apply files from `~/.cache/dotfiles-backup/<timestamp>/`.
2. Reset `gsettings`:
   ```bash
   gsettings reset org.gnome.desktop.interface icon-theme
   gsettings reset org.gnome.desktop.interface cursor-theme
   gsettings reset org.gnome.desktop.interface monospace-font-name
   PTYXIS_UUID="$(gsettings get org.gnome.Ptyxis default-profile-uuid | tr -d "'")"
   gsettings reset "org.gnome.Ptyxis.Profile:/org/gnome/Ptyxis/Profiles/${PTYXIS_UUID}/" opacity
   ```
3. Remove `~/.bashrc.d/10-rice.sh` and Firefox’s `user.js` + `chrome/userChrome.css`, then `systemctl --user disable --now waybar.service`.
