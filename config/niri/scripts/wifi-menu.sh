#!/usr/bin/env bash
# Frosted, theme-synced Rofi Wi-Fi scanner & connection manager (NetworkManager / nmcli)
set -euo pipefail

notify() {
  local urgency="${1:-low}"
  local title="$2"
  local body="$3"
  notify-send -u "$urgency" -t 3500 \
    -h string:x-canonical-private-synchronous:wifi-menu \
    "$title" "$body" 2>/dev/null || true
}

rofi_menu() {
  local prompt="$1"
  local placeholder="$2"
  local lines="${3:-10}"
  rofi -dmenu -i -p "$prompt" \
    -theme-str "window { width: 440px; } entry { placeholder: \"${placeholder}\"; } listview { lines: ${lines}; }"
}

rofi_password() {
  local ssid="$1"
  rofi -dmenu -password -p "" \
    -theme-str "window { width: 400px; } entry { placeholder: \"Password for ${ssid}...\"; } listview { lines: 0; }"
}

connect_ssid() {
  local ssid="$1"
  local security="$2"
  local hidden="${3:-no}"

  # If a saved profile already exists (and not explicitly hidden), bring it up directly
  if [[ "$hidden" == "no" ]] && nmcli -t -f NAME,TYPE connection show | grep -Fxq "${ssid}:802-11-wireless"; then
    notify low "Wi-Fi" "Connecting to ${ssid}..."
    if nmcli connection up id "$ssid" >/dev/null 2>&1; then
      notify low "Wi-Fi" "Connected to ${ssid}"
      return 0
    fi
    # Saved credentials may be stale; fall through to prompt if secured
  fi

  local pass=""
  if [[ -n "$security" && "$security" != "--" ]]; then
    pass="$(printf '' | rofi_password "$ssid" || true)"
    [[ -z "$pass" ]] && return 0
  fi

  notify low "Wi-Fi" "Connecting to ${ssid}..."
  local err=""
  if [[ "$hidden" == "yes" ]]; then
    if [[ -n "$pass" ]]; then
      err="$(nmcli device wifi connect "$ssid" password "$pass" hidden yes 2>&1 >/dev/null || true)"
    else
      err="$(nmcli device wifi connect "$ssid" hidden yes 2>&1 >/dev/null || true)"
    fi
  else
    if [[ -n "$pass" ]]; then
      err="$(nmcli device wifi connect "$ssid" password "$pass" 2>&1 >/dev/null || true)"
    else
      err="$(nmcli device wifi connect "$ssid" 2>&1 >/dev/null || true)"
    fi
  fi

  if [[ -z "$err" ]]; then
    notify low "Wi-Fi" "Connected to ${ssid}"
  else
    # Clean up failed half-created profile if we aren't connected to it
    if ! nmcli -t -f NAME connection show --active | grep -Fxq "$ssid"; then
      nmcli connection delete id "$ssid" >/dev/null 2>&1 || true
    fi
    notify critical "Wi-Fi Error" "${err}"
  fi
}

show_menu() {
  local force_rescan="${1:-0}"
  local wifi_state
  wifi_state="$(nmcli radio wifi)"

  if [[ "$wifi_state" != "enabled" ]]; then
    local choice
    choice="$(printf '  Enable Wi-Fi\n  Connection Editor\n' | rofi_menu "" "Wi-Fi is off..." 2 || true)"
    case "${choice:-}" in
      "  Enable Wi-Fi")
        nmcli radio wifi on
        notify low "Wi-Fi" "Wi-Fi enabled — scanning..."
        sleep 1.5
        show_menu 1
        ;;
      "  Connection Editor")
        setsid -f nm-connection-editor </dev/null >/dev/null 2>&1
        ;;
    esac
    return 0
  fi

  if [[ "$force_rescan" -eq 1 ]]; then
    notify low "Wi-Fi" "Scanning nearby networks..."
    nmcli device wifi rescan >/dev/null 2>&1 || true
    sleep 1.2
  fi

  # Build deduplicated SSID list (strongest signal per SSID; active network first)
  local menu_data
  menu_data="$(python3 - <<'PY'
import subprocess

raw = subprocess.check_output(
    ["nmcli", "-t", "-f", "IN-USE,SIGNAL,SECURITY,SSID", "device", "wifi", "list", "--rescan", "auto"],
    text=True,
    stderr=subprocess.DEVNULL,
)

def split_escaped(line):
    parts, buf, esc = [], [], False
    for ch in line:
        if esc:
            buf.append(ch)
            esc = False
        elif ch == "\\":
            esc = True
        elif ch == ":":
            parts.append("".join(buf))
            buf = []
        else:
            buf.append(ch)
    parts.append("".join(buf))
    return parts

nets = {}
for line in raw.splitlines():
    parts = split_escaped(line)
    if len(parts) < 4:
        continue
    in_use = parts[0].strip() == "*"
    try:
        sig = int(parts[1].strip() or "0")
    except ValueError:
        sig = 0
    sec = parts[2].strip()
    ssid = ":".join(parts[3:]).strip()
    if not ssid:
        continue
    prev = nets.get(ssid)
    if prev is None or (in_use and not prev[0]) or (in_use == prev[0] and sig > prev[1]):
        nets[ssid] = (in_use, sig, sec)

ordered = sorted(nets.items(), key=lambda kv: (not kv[1][0], -kv[1][1], kv[0].lower()))
for ssid, (in_use, sig, sec) in ordered:
    if in_use:
        icon = ""
    elif sec and sec != "--":
        icon = ""
    else:
        icon = ""
    print(f"{icon}  {ssid}  ({sig}%)\t{ssid}\t{sec}\t{'1' if in_use else '0'}")
PY
)"

  local display_lines=""
  display_lines+="  Rescan Networks"$'\n'
  if [[ -n "$menu_data" ]]; then
    display_lines+="$(printf '%s\n' "$menu_data" | cut -f1)"$'\n'
  fi
  display_lines+="  Hidden Network"$'\n'
  display_lines+="  Connection Editor"$'\n'
  display_lines+="  Disable Wi-Fi"

  local chosen
  chosen="$(printf '%s\n' "$display_lines" | rofi_menu "" "Search Wi-Fi networks..." 10 || true)"
  [[ -z "${chosen:-}" ]] && return 0

  case "$chosen" in
    "  Rescan Networks")
      show_menu 1
      ;;
    "  Hidden Network")
      local h_ssid
      h_ssid="$(printf '' | rofi_menu "" "Hidden network SSID..." 0 || true)"
      [[ -z "${h_ssid:-}" ]] && return 0
      connect_ssid "$h_ssid" "WPA" "yes"
      ;;
    "  Connection Editor")
      setsid -f nm-connection-editor </dev/null >/dev/null 2>&1
      ;;
    "  Disable Wi-Fi")
      nmcli radio wifi off
      notify low "Wi-Fi" "Wi-Fi disabled"
      ;;
    *)
      local row ssid sec in_use
      row="$(printf '%s\n' "$menu_data" | awk -F'\t' -v c="$chosen" '$1 == c { print; exit }')"
      [[ -z "$row" ]] && return 0
      IFS=$'\t' read -r _ ssid sec in_use <<< "$row"

      if [[ "$in_use" == "1" ]]; then
        local act
        act="$(printf '  Disconnect %s\n  Forget %s\n' "$ssid" "$ssid" | rofi_menu "" "Connected to ${ssid}" 2 || true)"
        case "${act:-}" in
          "  Disconnect "*)
            nmcli connection down id "$ssid" >/dev/null 2>&1 || true
            notify low "Wi-Fi" "Disconnected from ${ssid}"
            ;;
          "  Forget "*)
            nmcli connection delete id "$ssid" >/dev/null 2>&1 || true
            notify low "Wi-Fi" "Forgot ${ssid}"
            ;;
        esac
      else
        connect_ssid "$ssid" "$sec" "no"
      fi
      ;;
  esac
}

show_menu 0
