# Fedora + Niri 26.04 — Frosted-Glass Dotfiles

A cohesive, frosted-glass **Niri 26.04** Wayland desktop on **Fedora Workstation**, designed to coexist cleanly alongside **GNOME** without touching or cluttering your GNOME session.

> **Using an AI coding agent to replicate this setup?**
> Point your agent to **[`AGENTS.md`](AGENTS.md)**—it contains a complete, hardware-aware runbook (display, backlight, CPU sensor, battery, COPRs, verification, and rollback) so your agent can adapt everything safely to your machine.

---

## Highlights

- **Niri 26.04 Visual Polish**
  - Native Dual-Kawase blur behind Waybar (+ tooltips/popups), SwayNC, Vicinae, Rofi, Wob, `wlogout`, frosted Ptyxis terminals, and floating dialogs.
  - Custom 144Hz-tuned **GLSL window open/close shaders** (soft scale + vertical lift/sink).
  - Airy `gaps 8`, `10px` rounded corners, Overview `workspace-shadow`, live `recent-windows` Alt+Tab previews, auto-hiding cursor, and automatic screencast privacy blocking for password managers.
- **Unified Frosted-Glass Waybar**
  - Morphing pill workspace indicators (dots stretch smoothly into an accent pill when active).
  - Two hover drawers (`` CPU/RAM/temp → click for transparent `btop`; `` tray, Night Light, stay-awake, theme switcher).
  - Built-in `power-profiles-daemon` (`tuned-ppd`), icon-only network with live bandwidth tooltip + frosted Rofi Wi-Fi scanner (`wifi-menu.sh`), styled glass tooltips, and pulsing critical battery indicator.
- **One-Key Whole-Desktop Theme Switcher (`Mod+Shift+T`)**
  - Six curated themes (**Monochrome Glass**, **Tokyo Night**, **Catppuccin Mocha**, **Gruvbox Dark**, **Nord**, **Rosé Pine**).
  - Switching updates **Waybar, Calendar Popup, Niri borders/tabs/overview, SwayNC, Rofi, Wob, Swaylock, Wlogout, and Vicinae** live in one shot.
- **Video Wallpapers + Cached Blurred Lock Screen**
  - Animated/video wallpapers via `skwd-wall-v2` (visible inside Niri’s Overview backdrop).
  - `lock.sh` caches an ImageMagick-blurred copy of your current wallpaper so locking (`Super+Alt+L`) is instant.
- **GNOME-Safe by Design**
  - Every daemon (`swaync`, `wlsunset`, `wob`, `swayidle`, `polkit-mate`, `cliphist`, tray applets) starts inside Niri’s `config.kdl`, and user systemd units (`skwd-walld`, `vicinae`) are gated with `systemd-xdg-autostart-condition "niri" ""`.
- **Privacy-Hardened Dotfiles Workflow**
  - Explicit allowlist in `snapshot.sh`, automatic `$HOME` → `__HOME__` scrubbing, and a pre-commit leak scanner (blocks `/home/` paths, emails, private keys, and tokens).

---

## Component Stack

| Role | Tool | Notes |
| :--- | :--- | :--- |
| **Compositor** | [Niri](https://github.com/YaLTeR/niri) `26.04` | Scrollable tiling, Dual-Kawase blur, GLSL shaders |
| **Status Bar** | Waybar + custom GTK4 `calendar-popup.py` | Unified frosted-glass bar + 6 themes |
| **Launcher** | Vicinae (`Mod+D`) + Rofi (`Mod+Shift+D`) | Vicinae via COPR; Rofi handles menus & clipboard |
| **Notifications** | SwayNC (`Mod+N`) | Synced via `@import "../waybar/colors.css"` |
| **OSD** | Wob | Volume & brightness bar synced to active theme |
| **Wallpaper** | `skwd-wall-v2` (`Mod+Shift+W`) | Video/animated wallpapers (optional COPR; `swaybg` fallback) |
| **Lock / Idle** | `swaylock` + `swayidle` + `lock.sh` | Cached blurred wallpaper + theme-synced ring |
| **Power Menu** | `wlogout` (`Mod+Shift+E`) | Full-screen Dual-Kawase blurred overlay (Rofi fallback) |
| **Night Light** | `wlsunset` + `nightlight.sh` | Sunset schedule + Waybar `` drawer toggle |
| **Terminal & Shell** | Ptyxis (`0.86` opacity), JetBrains Mono, `btop`, `eza`, `fastfetch`, `bat` | Zero-dependency Git-aware Bash prompt in `bashrc.d/10-rice.sh` |
| **Browser Chrome** | Firefox (`userChrome.css` + `user.js`) | Minimal top bar tuned for native vertical tabs |
| **Icons & Cursor** | `Papirus-Dark` + `breeze_cursors` | Applied via `gsettings` + Niri `cursor` block |

---

## Essential Keybindings

| Shortcut | Action |
| :--- | :--- |
| `Mod+T` / `Mod+Return` | Open frosted Ptyxis terminal |
| `Mod+D` / `Mod+Shift+D` | Command Palette (Vicinae) / App Launcher (Rofi) |
| `Mod+E` | Files (Nautilus) |
| `Mod+O` | Toggle Overview |
| `Mod+Q` | Close window |
| `Mod+H/J/K/L` or Arrows | Focus columns & windows (`+Ctrl` to move) |
| `Mod+R` / `Mod+F` / `Mod+W` | Cycle column width / Maximize column / Tabbed column |
| `Mod+Shift+T` | Whole-desktop theme switcher (6 themes) |
| `Mod+Shift+W` | Wallpaper picker (`skwd-wall-v2`) |
| `Mod+N` | Toggle SwayNC notification center |
| `Mod+Alt+V` | Clipboard history (`cliphist` + Rofi) |
| `Mod+Shift+E` | Full-screen frosted power menu (`wlogout`) |
| `Super+Alt+L` | Lock screen (`lock.sh`) |
| `Print` / `Ctrl+Print` / `Alt+Print` | Interactive / screen / window screenshot |
| `Mod+Slash` / `Mod+F1` | Shortcut cheatsheet |

---

## Quick Start (Fedora 44 / 45+)

### Option A — Let an AI Coding Agent Set It Up
Clone the repo and give your agent this prompt:
> *"Read `AGENTS.md` in this repo and replicate this Fedora + Niri setup on my machine, adapting display, backlight, temperature sensor, battery, and location settings to my hardware."*

### Option B — Manual Install

1. **Install official Fedora packages:**
   ```bash
   sudo dnf install $(grep -Ev '^\s*(#|$)' packages.txt)
   ```
2. **Optional COPRs (Vicinae launcher & Skwd video wallpapers):**
   ```bash
   sudo dnf copr enable scottames/vicinae && sudo dnf install vicinae
   sudo dnf copr enable piixini/skwd-wall-v2 && sudo dnf install skwd-wall-v2
   ```
   *(Skip either if you prefer `rofi` alone or static `swaybg` wallpapers.)*
3. **Preview and apply dotfiles:**
   ```bash
   ./apply.sh --dry-run
   ./apply.sh
   ```
   > `apply.sh` automatically backs up any overwritten live files to `~/.cache/dotfiles-backup/<timestamp>/`.
4. **Adapt hardware-specific values** (see [`AGENTS.md`](AGENTS.md#4-adapt-hardware-specific-settings)):
   - Monitor output/mode/scale in `~/.config/niri/config.kdl` (`niri msg outputs`)
   - Backlight device (`intel_backlight`), CPU hwmon (`coretemp.0`), battery (`BAT0`/`AC0`) in `~/.config/waybar/config.jsonc` & `~/.config/swaync/config.json`
   - Optional Night Light solar coordinates: create `~/.config/niri/nightlight.env` with `LAT="..."` and `LON="..."` *(otherwise uses a `07:00`–`19:30` schedule)*
5. **Enable Niri-scoped user services & log into Niri from GDM:**
   ```bash
   systemctl --user enable --now waybar.service
   # If using the optional COPRs:
   systemctl --user enable --now skwd-walld.service vicinae.service
   ```
   Restart Firefox if you want the minimal `userChrome.css` applied.

---

## Daily Snapshot & Rollback Workflow

- **Save a snapshot before experimenting:**
  ```bash
  ./snapshot.sh "before trying new shader" && git push
  ```
- **Revert to any previous commit or tag (e.g. `v1-polished`):**
  ```bash
  git checkout v1-polished && ./apply.sh
  # Return to latest later:
  git checkout main && ./apply.sh
  ```

---

## Repository Structure

```text
.
├── AGENTS.md           # Machine-actionable replication runbook for AI agents
├── README.md           # Overview, stack, shortcuts, and quick start
├── packages.txt        # Fedora DNF package list & optional COPRs
├── gsettings.conf      # Icons, cursor, monospace font, Ptyxis opacity
├── active-theme.txt    # Currently active theme slug
├── snapshot.sh         # Allowlisted capture + __HOME__ scrub + privacy leak scanner
├── apply.sh            # Backup + __HOME__ expand + gsettings + live reload (--dry-run)
├── bashrc.d/           # 10-rice.sh (Git-aware prompt + eza/bat/fastfetch aliases)
├── firefox/            # user.js + chrome/userChrome.css (no personal profile data)
└── config/             # Allowlisted mirror of ~/.config/* (niri, waybar, swaync, etc.)
```
