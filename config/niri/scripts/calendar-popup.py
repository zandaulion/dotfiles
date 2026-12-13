#!/usr/bin/env python3
"""Drop-down calendar popup for Waybar on Niri (GTK4 + gtk4-layer-shell + EDS)."""

from __future__ import annotations

import calendar
import datetime
import html
import json
import os
import signal
import subprocess
import sys
import threading
import time
from concurrent.futures import ThreadPoolExecutor
from ctypes import CDLL
from dataclasses import dataclass
from pathlib import Path

RUNTIME_DIR = Path(os.environ.get("XDG_RUNTIME_DIR", "/tmp"))
PID_FILE = RUNTIME_DIR / "waybar-calendar.pid"
CLOSED_FILE = RUNTIME_DIR / "waybar-calendar.closed"
WAYBAR_DIR = Path.home() / ".config" / "waybar"
COLORS_CSS = WAYBAR_DIR / "colors.css"
PREFS_FILE = WAYBAR_DIR / "calendar-prefs.json"
DEBOUNCE_SECONDS = 0.25


def _is_our_process(pid: int) -> bool:
    try:
        os.kill(pid, 0)
    except OSError:
        return False
    try:
        cmdline = Path(f"/proc/{pid}/cmdline").read_text(errors="ignore")
        return "calendar-popup.py" in cmdline
    except OSError:
        return False


def _toggle_existing() -> bool:
    """If an instance is already running, terminate it and return True."""
    if PID_FILE.exists():
        try:
            pid = int(PID_FILE.read_text().strip())
        except (ValueError, OSError):
            pid = -1
        if pid > 0 and pid != os.getpid() and _is_our_process(pid):
            try:
                os.kill(pid, signal.SIGTERM)
            except OSError:
                pass
            PID_FILE.unlink(missing_ok=True)
            return True
        PID_FILE.unlink(missing_ok=True)

    # Guard against focus-loss closing the popup right as the Waybar clock is clicked.
    if CLOSED_FILE.exists():
        try:
            closed_at = float(CLOSED_FILE.read_text().strip())
        except (ValueError, OSError):
            closed_at = 0.0
        CLOSED_FILE.unlink(missing_ok=True)
        if time.monotonic() - closed_at < DEBOUNCE_SECONDS:
            return True

    return False


if _toggle_existing():
    sys.exit(0)

# gtk4-layer-shell must be loaded before GTK initializes.
CDLL("libgtk4-layer-shell.so.0")

import gi  # noqa: E402

gi.require_version("Gtk", "4.0")
gi.require_version("Gdk", "4.0")
gi.require_version("Gtk4LayerShell", "1.0")
from gi.repository import Gdk, GLib, Gtk, Gtk4LayerShell, Pango  # noqa: E402

try:
    from gi.repository import GLibUnix  # noqa: E402

    _unix_signal_add = GLibUnix.signal_add
except ImportError:
    _unix_signal_add = GLib.unix_signal_add

# Optional GNOME Calendar / Evolution Data Server integration.
try:
    gi.require_version("EDataServer", "1.2")
    gi.require_version("ECal", "2.0")
    gi.require_version("ICalGLib", "3.0")
    from gi.repository import ECal, EDataServer, ICalGLib  # noqa: E402

    HAS_EDS = True
except (ValueError, ImportError):
    HAS_EDS = False


FALLBACK_COLORS = """
@define-color bg_bar      rgba(29, 32, 33, 0.78);
@define-color bg_card     rgba(29, 32, 33, 0.88);
@define-color bg_pill     rgba(60, 56, 54, 0.72);
@define-color border_col  rgba(250, 189, 47, 0.26);
@define-color fg_bright   #fbf1c7;
@define-color fg          #ebdbb2;
@define-color fg_dim      #bdae93;
@define-color fg_muted    #928374;
@define-color fg_subtle   #665c54;
@define-color accent      #fabd2f;
@define-color accent_fg   #1d2021;
@define-color accent_alt  #fe8019;
@define-color yellow      #fabd2f;
@define-color orange      #fe8019;
@define-color green       #b8bb26;
@define-color aqua        #8ec07c;
@define-color purple      #d3869b;
@define-color red         #fb4934;
"""

CSS = """
window.calendar-window {
    background-color: transparent;
}

.calendar-card {
    background-color: @bg_card;
    border: 1px solid @border_col;
    border-radius: 16px;
    padding: 16px 18px 14px 18px;
    color: @fg;
    font-family: "Inter", "Font Awesome 7 Free", "Adwaita Sans", sans-serif;
    min-width: 318px;
}

.header-bar {
    margin-bottom: 10px;
}

.month-title {
    font-size: 15px;
    font-weight: 700;
    color: @fg_bright;
    padding: 4px 10px;
    border-radius: 8px;
    background: transparent;
    border: none;
    box-shadow: none;
    min-height: 0;
}

.month-title:hover {
    background-color: alpha(@accent, 0.14);
    color: @accent;
}

.nav-btn {
    background-color: @bg_pill;
    color: @fg_dim;
    border: none;
    border-radius: 8px;
    min-width: 28px;
    min-height: 28px;
    padding: 0 6px;
    font-size: 13px;
    font-weight: 600;
    box-shadow: none;
}

.nav-btn:hover {
    background-color: alpha(@accent, 0.22);
    color: @fg_bright;
}

.nav-btn:active {
    background-color: alpha(@accent, 0.34);
}

.weekday-label {
    font-size: 11px;
    font-weight: 700;
    color: @fg_muted;
    padding: 4px 0 6px 0;
}

.weekday-label.weekend {
    color: @accent_alt;
}

.weekday-label.week-hdr {
    color: @fg_subtle;
    padding-right: 8px;
    margin-right: 4px;
}

.week-num {
    font-size: 11px;
    font-weight: 500;
    color: @fg_subtle;
    padding-right: 8px;
    margin-right: 4px;
    border-right: 1px solid alpha(@accent, 0.16);
}

.day-btn {
    background: transparent;
    border: 1px solid transparent;
    border-radius: 9px;
    color: @fg;
    font-size: 13px;
    font-weight: 500;
    min-width: 36px;
    min-height: 36px;
    padding: 2px 0 1px 0;
    box-shadow: none;
    transition: background-color 120ms ease, color 120ms ease, border-color 120ms ease;
}

.day-btn:hover {
    background-color: alpha(@accent, 0.18);
    color: @fg_bright;
}

.day-btn.weekend {
    color: @purple;
}

.day-btn.other-month {
    color: @fg_subtle;
}

.day-btn.other-month:hover {
    background-color: alpha(@accent, 0.1);
    color: @fg_muted;
}

.day-btn.selected {
    background-color: alpha(@accent, 0.22);
    border: 1px solid alpha(@accent, 0.72);
    color: @fg_bright;
    font-weight: 600;
}

.day-btn.today {
    background-color: @accent;
    color: @accent_fg;
    font-weight: 700;
}

.day-btn.today:hover {
    background-color: alpha(@accent, 0.88);
    color: @accent_fg;
}

.day-btn.today.not-selected {
    background-color: alpha(@accent, 0.22);
    border: 1px solid @accent;
    color: @accent;
    font-weight: 700;
}

.day-num {
    font-size: 12.5px;
    line-height: 1;
}

.day-dots {
    font-size: 9px;
    min-height: 9px;
    margin-top: -2px;
}

.section-sep {
    background-color: alpha(@accent, 0.16);
    min-height: 1px;
    margin: 10px 0 8px 0;
}

.agenda-header {
    font-size: 11px;
    font-weight: 700;
    color: @fg_muted;
    margin-bottom: 4px;
}

.agenda-scroll {
    background: transparent;
}

.agenda-row {
    padding: 4px 6px;
    border-radius: 7px;
}

.agenda-row:hover {
    background-color: alpha(@accent, 0.1);
}

.agenda-dot {
    font-size: 12px;
}

.agenda-time {
    font-size: 11.5px;
    font-weight: 600;
    color: @fg_dim;
    min-width: 46px;
}

.agenda-title {
    font-size: 12.5px;
    font-weight: 500;
    color: @fg;
}

.agenda-empty {
    font-size: 12px;
    font-style: italic;
    color: @fg_muted;
    padding: 3px 2px;
}

.footer-info {
    font-size: 12px;
    font-weight: 500;
    color: @fg_dim;
}

.footer-btn {
    background-color: @bg_pill;
    color: @fg;
    border: none;
    border-radius: 8px;
    padding: 4px 9px;
    font-size: 11.5px;
    font-weight: 600;
    min-height: 26px;
    box-shadow: none;
}

.footer-btn:hover {
    background-color: alpha(@accent, 0.22);
    color: @fg_bright;
}

.footer-btn.active-toggle {
    background-color: alpha(@accent, 0.2);
    color: @accent;
}

.footer-btn.today-pill {
    background-color: alpha(@accent, 0.2);
    color: @accent;
}

.footer-btn.today-pill:hover {
    background-color: alpha(@accent, 0.32);
    color: @fg_bright;
}
"""


@dataclass(frozen=True)
class CalEvent:
    date: datetime.date
    all_day: bool
    time_str: str
    sort_key: tuple[int, int, int, str]
    summary: str
    color: str
    calendar_name: str


def _detect_local_ical_tz():
    if not HAS_EDS:
        return None
    try:
        tz = ECal.util_get_system_timezone()
        if tz is not None:
            return tz
    except Exception:
        pass
    try:
        localtime = Path("/etc/localtime").resolve()
        parts = localtime.parts
        if "zoneinfo" in parts:
            tz_name = "/".join(parts[parts.index("zoneinfo") + 1 :])
            return ICalGLib.Timezone.get_builtin_timezone(tz_name)
    except Exception:
        pass
    return None


def _load_prefs() -> dict:
    try:
        return json.loads(PREFS_FILE.read_text())
    except (OSError, json.JSONDecodeError):
        return {"show_week_numbers": True}


def _save_prefs(prefs: dict) -> None:
    try:
        PREFS_FILE.parent.mkdir(parents=True, exist_ok=True)
        PREFS_FILE.write_text(json.dumps(prefs, indent=2) + "\n")
    except OSError:
        pass


def _load_theme_css() -> str:
    if COLORS_CSS.exists():
        try:
            return COLORS_CSS.read_text() + "\n" + CSS
        except OSError:
            pass
    return FALLBACK_COLORS + "\n" + CSS


class EDSProvider:
    """Thread-safe async loader for GNOME Calendar / Evolution Data Server events."""

    def __init__(self) -> None:
        self._lock = threading.Lock()
        self._registry = None
        self._clients: list[tuple[object, str, str]] | None = None
        self._local_tz = _detect_local_ical_tz()

    def _ensure_clients(self) -> list[tuple[object, str, str]]:
        with self._lock:
            if self._clients is not None:
                return self._clients
            if not HAS_EDS:
                self._clients = []
                return self._clients

            clients: list[tuple[object, str, str]] = []
            try:
                self._registry = EDataServer.SourceRegistry.new_sync(None)
                sources = self._registry.list_sources(EDataServer.SOURCE_EXTENSION_CALENDAR)
                for src in sources:
                    ext = src.get_extension(EDataServer.SOURCE_EXTENSION_CALENDAR)
                    if not ext or not ext.get_selected():
                        continue
                    color = ext.get_color() or "#fabd2f"
                    name = src.get_display_name() or "Calendar"
                    try:
                        # 0xFFFFFFFF (-1) avoids blocking on network sync and reads local cache immediately.
                        client = ECal.Client.connect_sync(
                            src, ECal.ClientSourceType.EVENTS, 0xFFFFFFFF, None
                        )
                        clients.append((client, color, name))
                    except Exception:
                        continue
            except Exception:
                pass

            self._clients = clients
            return self._clients

    def fetch_range(
        self, start_date: datetime.date, end_date: datetime.date
    ) -> dict[datetime.date, list[CalEvent]]:
        clients = self._ensure_clients()
        if not clients:
            return {}

        start_ts = int(
            datetime.datetime(
                start_date.year, start_date.month, start_date.day, 0, 0, tzinfo=datetime.timezone.utc
            ).timestamp()
        ) - 86400
        end_ts = int(
            datetime.datetime(
                end_date.year, end_date.month, end_date.day, 23, 59, 59, tzinfo=datetime.timezone.utc
            ).timestamp()
        ) + 86400

        by_date: dict[datetime.date, list[CalEvent]] = {}
        local_tz = self._local_tz

        def query_one(entry: tuple[object, str, str]) -> list[CalEvent]:
            client, color, cal_name = entry
            found: list[CalEvent] = []

            def cb(icomp, istart, iend, *_):
                summary = (icomp.get_summary() or "(No title)").strip()
                is_all_day = bool(istart.is_date())
                if is_all_day:
                    s_date = datetime.date(istart.get_year(), istart.get_month(), istart.get_day())
                    e_date = datetime.date(iend.get_year(), iend.get_month(), iend.get_day())
                    # RFC 5545 all-day DTEND is exclusive.
                    last_day = max(s_date, e_date - datetime.timedelta(days=1))
                    cur = max(s_date, start_date)
                    stop = min(last_day, end_date)
                    while cur <= stop:
                        found.append(
                            CalEvent(
                                date=cur,
                                all_day=True,
                                time_str="All day",
                                sort_key=(0, 0, 0, summary.lower()),
                                summary=summary,
                                color=color,
                                calendar_name=cal_name,
                            )
                        )
                        cur += datetime.timedelta(days=1)
                else:
                    loc = istart.convert_to_zone(local_tz) if local_tz else istart
                    ev_date = datetime.date(loc.get_year(), loc.get_month(), loc.get_day())
                    if start_date <= ev_date <= end_date:
                        hh, mm = loc.get_hour(), loc.get_minute()
                        found.append(
                            CalEvent(
                                date=ev_date,
                                all_day=False,
                                time_str=f"{hh:02d}:{mm:02d}",
                                sort_key=(1, hh, mm, summary.lower()),
                                summary=summary,
                                color=color,
                                calendar_name=cal_name,
                            )
                        )
                return True

            try:
                client.generate_instances_sync(start_ts, end_ts, None, cb, None)
            except Exception:
                pass
            return found

        with ThreadPoolExecutor(max_workers=min(6, len(clients))) as pool:
            for chunk in pool.map(query_one, clients):
                for ev in chunk:
                    by_date.setdefault(ev.date, []).append(ev)

        for day, evs in by_date.items():
            # Deduplicate identical occurrences and sort all-day first, then chronological.
            seen: set[tuple[bool, str, str, str]] = set()
            unique: list[CalEvent] = []
            for ev in sorted(evs, key=lambda e: e.sort_key):
                key = (ev.all_day, ev.time_str, ev.summary, ev.calendar_name)
                if key not in seen:
                    seen.add(key)
                    unique.append(ev)
            by_date[day] = unique

        return by_date


class CalendarPopup(Gtk.Application):
    def __init__(self) -> None:
        super().__init__(application_id="dev.zandaulion.WaybarCalendar")
        self.today = datetime.date.today()
        self.view_year = self.today.year
        self.view_month = self.today.month
        self.selected = self.today
        self.was_active = False
        self.win: Gtk.ApplicationWindow | None = None
        self.cal = calendar.Calendar(firstweekday=0)  # Monday first

        self.prefs = _load_prefs()
        self.show_week_numbers = bool(self.prefs.get("show_week_numbers", True))

        self.eds = EDSProvider()
        self.month_cache: dict[tuple[int, int], dict[datetime.date, list[CalEvent]]] = {}
        self.loading_months: set[tuple[int, int]] = set()

    def do_activate(self) -> None:
        PID_FILE.write_text(str(os.getpid()))

        provider = Gtk.CssProvider()
        provider.load_from_string(_load_theme_css())
        Gtk.StyleContext.add_provider_for_display(
            Gdk.Display.get_default(),
            provider,
            Gtk.STYLE_PROVIDER_PRIORITY_APPLICATION,
        )

        win = Gtk.ApplicationWindow(application=self)
        win.add_css_class("calendar-window")
        win.set_decorated(False)
        win.set_resizable(False)
        self.win = win

        # Wayland layer-shell anchored below centered Waybar clock.
        Gtk4LayerShell.init_for_window(win)
        Gtk4LayerShell.set_namespace(win, "waybar-calendar")
        Gtk4LayerShell.set_layer(win, Gtk4LayerShell.Layer.TOP)
        Gtk4LayerShell.set_anchor(win, Gtk4LayerShell.Edge.TOP, True)
        Gtk4LayerShell.set_margin(win, Gtk4LayerShell.Edge.TOP, 6)
        Gtk4LayerShell.set_keyboard_mode(win, Gtk4LayerShell.KeyboardMode.ON_DEMAND)

        win.connect("notify::is-active", self._on_active_changed)

        key_ctrl = Gtk.EventControllerKey()
        key_ctrl.connect("key-pressed", self._on_key_pressed)
        win.add_controller(key_ctrl)

        scroll_ctrl = Gtk.EventControllerScroll.new(
            Gtk.EventControllerScrollFlags.VERTICAL
            | Gtk.EventControllerScrollFlags.DISCRETE
        )
        scroll_ctrl.connect("scroll", self._on_scroll)
        win.add_controller(scroll_ctrl)

        card = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=0)
        card.add_css_class("calendar-card")
        win.set_child(card)

        # Header: « ‹  Month Year  › »
        header = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=4)
        header.add_css_class("header-bar")
        card.append(header)

        btn_prev_year = self._make_nav_btn("«", "Previous year", lambda: self._shift_month(-12))
        btn_prev_month = self._make_nav_btn("‹", "Previous month", lambda: self._shift_month(-1))
        btn_next_month = self._make_nav_btn("›", "Next month", lambda: self._shift_month(1))
        btn_next_year = self._make_nav_btn("»", "Next year", lambda: self._shift_month(12))

        self.title_btn = Gtk.Button()
        self.title_btn.add_css_class("month-title")
        self.title_btn.set_hexpand(True)
        self.title_btn.set_tooltip_text("Jump to today")
        self.title_btn.connect("clicked", lambda *_: self._go_today())

        header.append(btn_prev_year)
        header.append(btn_prev_month)
        header.append(self.title_btn)
        header.append(btn_next_month)
        header.append(btn_next_year)

        # Calendar grid: 1 week-number col + 7 day cols, 1 header row + 6 week rows.
        self.grid = Gtk.Grid()
        self.grid.set_column_spacing(4)
        self.grid.set_row_spacing(3)
        self.grid.set_halign(Gtk.Align.CENTER)
        card.append(self.grid)

        self.wk_hdr = Gtk.Label(label="Wk")
        self.wk_hdr.add_css_class("weekday-label")
        self.wk_hdr.add_css_class("week-hdr")
        self.grid.attach(self.wk_hdr, 0, 0, 1, 1)

        weekdays = ["Mo", "Tu", "We", "Th", "Fr", "Sa", "Su"]
        for col, name in enumerate(weekdays, start=1):
            lbl = Gtk.Label(label=name)
            lbl.add_css_class("weekday-label")
            if col >= 6:
                lbl.add_css_class("weekend")
            self.grid.attach(lbl, col, 0, 1, 1)

        self.week_labels: list[Gtk.Label] = []
        self.day_buttons: list[list[Gtk.Button]] = []
        self.day_num_labels: list[list[Gtk.Label]] = []
        self.day_dot_labels: list[list[Gtk.Label]] = []
        self.day_dates: list[list[datetime.date | None]] = []

        for row in range(6):
            wk_lbl = Gtk.Label()
            wk_lbl.add_css_class("week-num")
            wk_lbl.set_xalign(1.0)
            self.grid.attach(wk_lbl, 0, row + 1, 1, 1)
            self.week_labels.append(wk_lbl)

            row_btns: list[Gtk.Button] = []
            row_nums: list[Gtk.Label] = []
            row_dots: list[Gtk.Label] = []
            row_dates: list[datetime.date | None] = []
            for col in range(7):
                btn = Gtk.Button()
                btn.add_css_class("day-btn")

                vbox = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=0)
                vbox.set_halign(Gtk.Align.CENTER)
                vbox.set_valign(Gtk.Align.CENTER)

                num_lbl = Gtk.Label()
                num_lbl.add_css_class("day-num")

                dot_lbl = Gtk.Label()
                dot_lbl.add_css_class("day-dots")
                dot_lbl.set_use_markup(True)

                vbox.append(num_lbl)
                vbox.append(dot_lbl)
                btn.set_child(vbox)

                btn.connect("clicked", self._on_day_clicked, row, col)
                self.grid.attach(btn, col + 1, row + 1, 1, 1)

                row_btns.append(btn)
                row_nums.append(num_lbl)
                row_dots.append(dot_lbl)
                row_dates.append(None)

            self.day_buttons.append(row_btns)
            self.day_num_labels.append(row_nums)
            self.day_dot_labels.append(row_dots)
            self.day_dates.append(row_dates)

        # Agenda section (GNOME Calendar events for selected day)
        if HAS_EDS:
            sep_agenda = Gtk.Box()
            sep_agenda.add_css_class("section-sep")
            card.append(sep_agenda)

            self.agenda_header = Gtk.Label()
            self.agenda_header.add_css_class("agenda-header")
            self.agenda_header.set_xalign(0.0)
            card.append(self.agenda_header)

            self.agenda_scroll = Gtk.ScrolledWindow()
            self.agenda_scroll.add_css_class("agenda-scroll")
            self.agenda_scroll.set_policy(Gtk.PolicyType.NEVER, Gtk.PolicyType.AUTOMATIC)
            self.agenda_scroll.set_propagate_natural_height(True)
            self.agenda_scroll.set_max_content_height(136)
            card.append(self.agenda_scroll)

            self.agenda_box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=2)
            self.agenda_scroll.set_child(self.agenda_box)

        # Footer divider + info + actions
        sep_footer = Gtk.Box()
        sep_footer.add_css_class("section-sep")
        card.append(sep_footer)

        footer = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=6)
        card.append(footer)

        self.footer_info = Gtk.Label()
        self.footer_info.add_css_class("footer-info")
        self.footer_info.set_hexpand(True)
        self.footer_info.set_xalign(0.0)
        footer.append(self.footer_info)

        self.today_btn = Gtk.Button(label="Today")
        self.today_btn.add_css_class("footer-btn")
        self.today_btn.add_css_class("today-pill")
        self.today_btn.connect("clicked", lambda *_: self._go_today())
        footer.append(self.today_btn)

        self.wk_toggle_btn = Gtk.Button(label="Wk")
        self.wk_toggle_btn.add_css_class("footer-btn")
        self.wk_toggle_btn.set_tooltip_text("Toggle ISO week numbers")
        self.wk_toggle_btn.connect("clicked", lambda *_: self._toggle_week_numbers())
        footer.append(self.wk_toggle_btn)

        open_app_btn = Gtk.Button(label="")
        open_app_btn.add_css_class("footer-btn")
        open_app_btn.set_tooltip_text("Open GNOME Calendar")
        open_app_btn.connect("clicked", self._on_open_calendar_app)
        footer.append(open_app_btn)

        self._apply_week_visibility()
        self._render_month()
        win.present()

    def _make_nav_btn(self, label: str, tooltip: str, callback) -> Gtk.Button:
        btn = Gtk.Button(label=label)
        btn.add_css_class("nav-btn")
        btn.set_tooltip_text(tooltip)
        btn.connect("clicked", lambda *_: callback())
        return btn

    def _apply_week_visibility(self) -> None:
        self.wk_hdr.set_visible(self.show_week_numbers)
        for lbl in self.week_labels:
            lbl.set_visible(self.show_week_numbers)
        if self.show_week_numbers:
            self.wk_toggle_btn.add_css_class("active-toggle")
        else:
            self.wk_toggle_btn.remove_css_class("active-toggle")

    def _toggle_week_numbers(self) -> None:
        self.show_week_numbers = not self.show_week_numbers
        self.prefs["show_week_numbers"] = self.show_week_numbers
        _save_prefs(self.prefs)
        self._apply_week_visibility()

    def _grid_weeks(self, year: int, month: int) -> list[list[datetime.date]]:
        weeks = self.cal.monthdatescalendar(year, month)
        while len(weeks) < 6:
            last_day = weeks[-1][-1]
            weeks.append([last_day + datetime.timedelta(days=i) for i in range(1, 8)])
        return weeks

    def _ensure_month_events(self, year: int, month: int, weeks: list[list[datetime.date]]) -> None:
        if not HAS_EDS:
            return
        key = (year, month)
        if key in self.month_cache or key in self.loading_months:
            return
        self.loading_months.add(key)
        start_d, end_d = weeks[0][0], weeks[-1][-1]

        def worker() -> None:
            data = self.eds.fetch_range(start_d, end_d)
            GLib.idle_add(self._on_month_events_loaded, key, data)

        threading.Thread(target=worker, daemon=True).start()

    def _on_month_events_loaded(
        self, key: tuple[int, int], data: dict[datetime.date, list[CalEvent]]
    ) -> bool:
        self.loading_months.discard(key)
        self.month_cache[key] = data
        if (self.view_year, self.view_month) == key:
            self._render_month()
        return False

    def _render_month(self) -> None:
        month_name = calendar.month_name[self.view_month]
        self.title_btn.set_label(f"{month_name} {self.view_year}")

        weeks = self._grid_weeks(self.view_year, self.view_month)
        key = (self.view_year, self.view_month)
        self._ensure_month_events(self.view_year, self.view_month, weeks)
        month_events = self.month_cache.get(key, {})

        for row in range(6):
            week = weeks[row]
            iso_week = week[0].isocalendar().week
            self.week_labels[row].set_text(f"{iso_week:02d}")

            for col in range(7):
                day = week[col]
                btn = self.day_buttons[row][col]
                num_lbl = self.day_num_labels[row][col]
                dot_lbl = self.day_dot_labels[row][col]
                self.day_dates[row][col] = day
                num_lbl.set_text(str(day.day))

                for cls in ("weekend", "other-month", "selected", "today", "not-selected"):
                    btn.remove_css_class(cls)

                if col >= 5:
                    btn.add_css_class("weekend")
                if day.month != self.view_month:
                    btn.add_css_class("other-month")

                is_today = day == self.today
                is_selected = day == self.selected

                if is_today:
                    btn.add_css_class("today")
                    if not is_selected:
                        btn.add_css_class("not-selected")
                elif is_selected:
                    btn.add_css_class("selected")

                # Event indicator dots (up to 3 distinct calendar colors)
                evs = month_events.get(day, [])
                if evs:
                    colors: list[str] = []
                    for ev in evs:
                        if ev.color not in colors:
                            colors.append(ev.color)
                        if len(colors) == 3:
                            break
                    # On filled Today pill, keep dots dark for crisp contrast.
                    if is_today and is_selected:
                        markup = " ".join("•" for _ in colors)
                    else:
                        markup = " ".join(
                            f"<span foreground='{html.escape(c)}'>•</span>" for c in colors
                        )
                    dot_lbl.set_markup(markup)
                else:
                    dot_lbl.set_markup("")

        self._render_agenda(month_events)
        self._update_footer()

    def _render_agenda(self, month_events: dict[datetime.date, list[CalEvent]]) -> None:
        if not HAS_EDS:
            return

        # Clear existing rows.
        child = self.agenda_box.get_first_child()
        while child is not None:
            nxt = child.get_next_sibling()
            self.agenda_box.remove(child)
            child = nxt

        key = (self.view_year, self.view_month)
        evs = month_events.get(self.selected, [])

        if self.selected == self.today:
            day_heading = "Today's Agenda"
        else:
            day_heading = self.selected.strftime("%A, %-d %b")

        if key in self.loading_months and key not in self.month_cache:
            self.agenda_header.set_text(day_heading)
            lbl = Gtk.Label(label="Loading events…")
            lbl.add_css_class("agenda-empty")
            lbl.set_xalign(0.0)
            self.agenda_box.append(lbl)
            return

        count_suffix = f" ({len(evs)})" if evs else ""
        self.agenda_header.set_text(f"{day_heading}{count_suffix}")

        if not evs:
            lbl = Gtk.Label(label="No events scheduled")
            lbl.add_css_class("agenda-empty")
            lbl.set_xalign(0.0)
            self.agenda_box.append(lbl)
            return

        for ev in evs:
            row = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=7)
            row.add_css_class("agenda-row")
            row.set_tooltip_text(f"{ev.summary}\n{ev.time_str} · {ev.calendar_name}")

            dot = Gtk.Label()
            dot.add_css_class("agenda-dot")
            dot.set_markup(f"<span foreground='{html.escape(ev.color)}'>●</span>")
            row.append(dot)

            t_lbl = Gtk.Label(label=ev.time_str)
            t_lbl.add_css_class("agenda-time")
            t_lbl.set_xalign(0.0)
            row.append(t_lbl)

            s_lbl = Gtk.Label(label=ev.summary)
            s_lbl.add_css_class("agenda-title")
            s_lbl.set_xalign(0.0)
            s_lbl.set_hexpand(True)
            s_lbl.set_ellipsize(Pango.EllipsizeMode.END)
            s_lbl.set_max_width_chars(28)
            row.append(s_lbl)

            self.agenda_box.append(row)

    def _update_footer(self) -> None:
        sel = self.selected
        iso_week = sel.isocalendar().week
        delta = (sel - self.today).days

        if delta == 0:
            suffix = f"Week {iso_week}"
        elif delta == 1:
            suffix = "Tomorrow"
        elif delta == -1:
            suffix = "Yesterday"
        elif delta > 0:
            suffix = f"in {delta}d"
        else:
            suffix = f"{-delta}d ago"

        self.footer_info.set_text(f"{sel.strftime('%a, %-d %b %Y')} · {suffix}")

        show_today = (
            self.view_year != self.today.year
            or self.view_month != self.today.month
            or self.selected != self.today
        )
        self.today_btn.set_visible(show_today)

    def _shift_month(self, delta_months: int) -> None:
        total = self.view_year * 12 + (self.view_month - 1) + delta_months
        self.view_year, month_zero = divmod(total, 12)
        self.view_month = month_zero + 1
        self._render_month()

    def _go_today(self) -> None:
        self.today = datetime.date.today()
        self.view_year = self.today.year
        self.view_month = self.today.month
        self.selected = self.today
        self._render_month()

    def _on_day_clicked(self, _btn: Gtk.Button, row: int, col: int) -> None:
        day = self.day_dates[row][col]
        if day is None:
            return
        self.selected = day
        if day.year != self.view_year or day.month != self.view_month:
            self.view_year = day.year
            self.view_month = day.month
        self._render_month()

    def _on_open_calendar_app(self, _btn: Gtk.Button) -> None:
        subprocess.Popen(
            ["gnome-calendar"],
            start_new_session=True,
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
        )
        self._close(record_debounce=False)

    def _on_active_changed(self, win: Gtk.Window, _pspec) -> None:
        if win.is_active():
            self.was_active = True
        elif self.was_active:
            self._close(record_debounce=True)

    def _on_key_pressed(self, _ctrl, keyval: int, _keycode: int, state: Gdk.ModifierType) -> bool:
        shift = bool(state & Gdk.ModifierType.SHIFT_MASK)
        if keyval in (Gdk.KEY_Escape, Gdk.KEY_q):
            self._close(record_debounce=False)
            return True
        if keyval in (Gdk.KEY_Left, Gdk.KEY_h):
            self._shift_month(-12 if shift else -1)
            return True
        if keyval in (Gdk.KEY_Right, Gdk.KEY_l):
            self._shift_month(12 if shift else 1)
            return True
        if keyval == Gdk.KEY_Page_Up:
            self._shift_month(-1)
            return True
        if keyval == Gdk.KEY_Page_Down:
            self._shift_month(1)
            return True
        if keyval == Gdk.KEY_Up:
            self._shift_month(-12)
            return True
        if keyval == Gdk.KEY_Down:
            self._shift_month(12)
            return True
        if keyval in (Gdk.KEY_t, Gdk.KEY_Home):
            self._go_today()
            return True
        if keyval == Gdk.KEY_w:
            self._toggle_week_numbers()
            return True
        return False

    def _on_scroll(self, _ctrl, _dx: float, dy: float) -> bool:
        if dy < 0:
            self._shift_month(-1)
            return True
        if dy > 0:
            self._shift_month(1)
            return True
        return False

    def _close(self, record_debounce: bool = False) -> None:
        if record_debounce:
            try:
                CLOSED_FILE.write_text(str(time.monotonic()))
            except OSError:
                pass
        PID_FILE.unlink(missing_ok=True)
        self.quit()


def main() -> int:
    app = CalendarPopup()
    _unix_signal_add(GLib.PRIORITY_DEFAULT, signal.SIGTERM, lambda: (app._close(False), False)[1])
    _unix_signal_add(GLib.PRIORITY_DEFAULT, signal.SIGINT, lambda: (app._close(False), False)[1])
    try:
        return app.run(None)
    finally:
        PID_FILE.unlink(missing_ok=True)


if __name__ == "__main__":
    raise SystemExit(main())
