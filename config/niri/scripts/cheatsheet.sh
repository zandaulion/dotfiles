#!/usr/bin/env bash
set -euo pipefail

CONFIG="$HOME/.config/niri/config.kdl"

generate_rows() {
  python3 - "$CONFIG" <<'PY'
import html
import re
import sys

path = sys.argv[1]
text = open(path, encoding="utf-8").read()

m = re.search(r"\nbinds\s*\{", text)
if not m:
    sys.exit(0)

start = m.end()
depth = 1
i = start
while i < len(text) and depth > 0:
    if text[i] == "{":
        depth += 1
    elif text[i] == "}":
        depth -= 1
    i += 1
block = text[start : i - 1]

DESC = {
    "show-hotkey-overlay": "Show Niri built-in hotkey overlay",
    "toggle-overview": "Toggle Overview (all workspaces & strips)",
    "close-window": "Close focused window",
    "focus-column-left": "Focus column left",
    "focus-column-right": "Focus column right",
    "focus-window-down": "Focus window down",
    "focus-window-up": "Focus window up",
    "focus-column-first": "Focus first column",
    "focus-column-last": "Focus last column",
    "move-column-left": "Move column left",
    "move-column-right": "Move column right",
    "move-window-down": "Move window down",
    "move-window-up": "Move window up",
    "move-column-to-first": "Move column to first",
    "move-column-to-last": "Move column to last",
    "focus-monitor-left": "Focus monitor left",
    "focus-monitor-right": "Focus monitor right",
    "focus-monitor-up": "Focus monitor up",
    "focus-monitor-down": "Focus monitor down",
    "move-column-to-monitor-left": "Move column to monitor left",
    "move-column-to-monitor-right": "Move column to monitor right",
    "move-column-to-monitor-up": "Move column to monitor up",
    "move-column-to-monitor-down": "Move column to monitor down",
    "focus-workspace-down": "Switch to next workspace (down)",
    "focus-workspace-up": "Switch to previous workspace (up)",
    "focus-workspace-previous": "Switch to last active workspace",
    "move-column-to-workspace-down": "Move column to next workspace",
    "move-column-to-workspace-up": "Move column to previous workspace",
    "move-workspace-down": "Reorder workspace down",
    "move-workspace-up": "Reorder workspace up",
    "consume-or-expel-window-left": "Stack / unstack window left",
    "consume-or-expel-window-right": "Stack / unstack window right",
    "consume-window-into-column": "Consume window below into column",
    "expel-window-from-column": "Expel bottom window from column",
    "toggle-column-tabbed-display": "Toggle tabbed column mode",
    "switch-preset-column-width": "Cycle preset width (1/3, 1/2, 2/3)",
    "switch-preset-column-width-back": "Cycle preset width backward",
    "reset-window-height": "Reset window height",
    "switch-preset-window-height": "Cycle preset window height",
    "maximize-column": "Maximize column width",
    "fullscreen-window": "Fullscreen window",
    "maximize-window-to-edges": "Maximize window to screen edges",
    "expand-column-to-available-width": "Expand column to fill remaining width",
    "center-column": "Center focused column",
    "center-visible-columns": "Center all visible columns",
    "toggle-window-floating": "Toggle floating / tiled",
    "switch-focus-between-floating-and-tiling": "Switch focus between floating & tiled",
    "screenshot": "Interactive screenshot",
    "screenshot-screen": "Screenshot entire screen",
    "screenshot-window": "Screenshot focused window",
    "toggle-keyboard-shortcuts-inhibit": "Toggle shortcut inhibit (VMs / remote)",
    "quit": "Quit Niri session",
    "power-off-monitors": "Turn off monitors",
}

def pretty_key(k: str) -> str:
    rep = {
        "Mod+": "Super+",
        "Slash": "/",
        "BracketLeft": "[",
        "BracketRight": "]",
        "Comma": ",",
        "Period": ".",
        "Equal": "=",
        "Minus": "-",
        "Return": "Enter",
        "Escape": "Esc",
        "Page_Down": "PgDn",
        "Page_Up": "PgUp",
    }
    for a, b in rep.items():
        k = k.replace(a, b)
    return k

rows = []
line_re = re.compile(r"^\s*([A-Za-z0-9_+]+)\s+(.*?)\{\s*(.+?)\s*\}\s*$")
for raw in block.splitlines():
    s = raw.strip()
    if not s or s.startswith("//"):
        continue
    lm = line_re.match(s)
    if not lm:
        continue
    key, props, body = lm.groups()
    title_m = re.search(r'hotkey-overlay-title="([^"]+)"', props)
    action = body.rstrip(";").strip()
    if title_m:
        desc = title_m.group(1)
    elif action.startswith("focus-workspace "):
        desc = f"Jump to workspace {action.split()[1]}"
    elif action.startswith("move-column-to-workspace "):
        desc = f"Move column to workspace {action.split()[1]}"
    elif action.startswith("set-column-width "):
        desc = f"Adjust column width ({action.split()[1].strip('\"')})"
    elif action.startswith("set-window-height "):
        desc = f"Adjust window height ({action.split()[1].strip('\"')})"
    else:
        act_name = action.split()[0]
        desc = DESC.get(act_name, action)
    rows.append((pretty_key(key), desc))

rows.extend([
    ("Alt+Tab / Alt+~", "Recent windows switcher (all / same app)"),
    ("Super+Right-drag", "Resize window width/height with mouse"),
])

for k, d in rows:
    print(f"<span foreground='#7aa2f7' weight='bold'>{html.escape(k):<22}</span>  {html.escape(d)}")
PY
}

generate_rows | rofi -dmenu -i -markup-rows -p "" \
  -theme-str 'window { width: 760px; } entry { placeholder: "Search shortcuts (e.g. width, monitor, float, tab)..."; } listview { lines: 12; }' >/dev/null || true
