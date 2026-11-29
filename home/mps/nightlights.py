#!/usr/bin/env python3
"""nightlights: a small dropdown under waybar with two sliders.

  Screen warmth  -> `bedtime <kelvin>`, plus Schedule / Off buttons
  Keyboard glow  -> `kbdlight <0-255>`

Opened by clicking custom/bedtime or custom/kbdlight. Running it again
closes it (so a second click on the module toggles it). Escape closes it,
and so does moving the pointer away for a moment.
"""
import json
import os
import signal
import subprocess
import sys

import gi

gi.require_version("Gtk", "3.0")
gi.require_version("GtkLayerShell", "0.1")
from gi.repository import GLib, Gtk, GtkLayerShell  # noqa: E402

PIDFILE = os.path.join(os.environ.get("XDG_RUNTIME_DIR", "/tmp"), "nightlights.pid")
WIDTH = 320

CSS = b"""
window { background: rgba(46, 52, 64, 0.97); border: 1px solid #4c566a; border-radius: 10px; }
label { color: #d8dee9; }
label.title { font-weight: bold; }
label.value { color: #d08770; }
label.kbd   { color: #b48ead; }
button { background: #3b4252; color: #d8dee9; border: none; border-radius: 6px; padding: 2px 10px; }
button:hover { background: #434c5e; }
scale trough { min-height: 6px; border-radius: 3px; background: #3b4252; }
scale highlight { border-radius: 3px; background: #d08770; }
scale.kbd highlight { background: #b48ead; }
"""


def run(*args):
    try:
        return subprocess.run(args, capture_output=True, text=True, timeout=3).stdout.strip()
    except (OSError, subprocess.SubprocessError):
        return ""


def current_kelvin():
    try:
        status = json.loads(run("bedtime", "status"))
    except ValueError:
        return 6500
    if status.get("alt") == "off" or status.get("class") == "day":
        return 6500
    k = run("hyprctl", "hyprsunset", "temperature")
    return int(k) if k.isdigit() else 6500


def current_kbd():
    v = run("kbdlight", "get")
    return int(v) if v.isdigit() else 0


def toggle_existing():
    """If a panel is already open, close it and report True."""
    try:
        pid = int(open(PIDFILE).read())
        with open(f"/proc/{pid}/cmdline", "rb") as f:
            if b"nightlights" not in f.read():
                return False
        os.kill(pid, signal.SIGTERM)
        return True
    except (OSError, ValueError):
        return False


class Panel(Gtk.Window):
    def __init__(self):
        super().__init__()
        self.pending = {}
        self.leave_timer = None

        GtkLayerShell.init_for_window(self)
        GtkLayerShell.set_namespace(self, "nightlights")
        GtkLayerShell.set_layer(self, GtkLayerShell.Layer.OVERLAY)
        GtkLayerShell.set_keyboard_mode(self, GtkLayerShell.KeyboardMode.ON_DEMAND)
        GtkLayerShell.set_anchor(self, GtkLayerShell.Edge.TOP, True)
        GtkLayerShell.set_anchor(self, GtkLayerShell.Edge.RIGHT, True)
        GtkLayerShell.set_margin(self, GtkLayerShell.Edge.TOP, self.top_margin())
        GtkLayerShell.set_margin(self, GtkLayerShell.Edge.RIGHT, self.right_margin())
        self.set_size_request(WIDTH, -1)

        provider = Gtk.CssProvider()
        provider.load_from_data(CSS)
        Gtk.StyleContext.add_provider_for_screen(
            self.get_screen(), provider, Gtk.STYLE_PROVIDER_PRIORITY_APPLICATION
        )

        box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=8)
        box.set_margin_top(12)
        box.set_margin_bottom(12)
        box.set_margin_start(14)
        box.set_margin_end(14)
        self.add(box)

        # Screen warmth
        self.k_label = Gtk.Label(xalign=1)
        self.k_label.get_style_context().add_class("value")
        box.pack_start(self.header("Screen warmth", self.k_label), False, False, 0)
        # Slider runs warm (left) to normal (right).
        self.k_scale = Gtk.Scale.new_with_range(Gtk.Orientation.HORIZONTAL, 1000, 6500, 100)
        self.k_scale.set_draw_value(False)
        self.k_scale.set_value(current_kelvin())
        self.k_scale.connect("value-changed", self.on_kelvin)
        box.pack_start(self.k_scale, False, False, 0)
        buttons = Gtk.Box(spacing=6)
        for text, arg in (("Schedule", "auto"), ("Warm now", "on"), ("Off", "off")):
            b = Gtk.Button(label=text)
            b.connect("clicked", self.on_bedtime_button, arg)
            buttons.pack_start(b, True, True, 0)
        box.pack_start(buttons, False, False, 0)

        box.pack_start(Gtk.Separator(), False, False, 4)

        # Keyboard glow
        self.g_label = Gtk.Label(xalign=1)
        self.g_label.get_style_context().add_class("kbd")
        box.pack_start(self.header("Keyboard glow", self.g_label), False, False, 0)
        self.g_scale = Gtk.Scale.new_with_range(Gtk.Orientation.HORIZONTAL, 0, 255, 1)
        self.g_scale.set_draw_value(False)
        self.g_scale.get_style_context().add_class("kbd")
        self.g_scale.set_value(current_kbd())
        self.g_scale.connect("value-changed", self.on_glow)
        box.pack_start(self.g_scale, False, False, 0)

        self.update_labels()
        self.connect("key-press-event", self.on_key)
        self.connect("enter-notify-event", self.on_enter)
        self.connect("leave-notify-event", self.on_leave)
        self.connect("destroy", Gtk.main_quit)

    @staticmethod
    def header(title, value_label):
        row = Gtk.Box()
        t = Gtk.Label(label=title, xalign=0)
        t.get_style_context().add_class("title")
        row.pack_start(t, True, True, 0)
        row.pack_end(value_label, False, False, 0)
        return row

    @staticmethod
    def top_margin():
        """Just below waybar (an overlay surface would otherwise cover it)."""
        try:
            layers = json.loads(run("hyprctl", "layers", "-j"))
            bars = [
                surf["h"]
                for mon in layers.values()
                for level in mon["levels"].values()
                for surf in level
                if surf["namespace"] == "waybar"
            ]
            return max(bars) + 4
        except (ValueError, KeyError, TypeError, AttributeError):
            return 48

    @staticmethod
    def right_margin():
        """Drop down under the pointer (the module that was clicked)."""
        try:
            x = json.loads(run("hyprctl", "cursorpos", "-j"))["x"]
            mon = next(m for m in json.loads(run("hyprctl", "monitors", "-j")) if m["focused"])
            width = mon["width"] / mon["scale"]
            local_x = x - mon["x"]
            return max(4, int(width - local_x - WIDTH / 2))
        except (ValueError, KeyError, StopIteration, TypeError):
            return 200

    def update_labels(self):
        k = int(self.k_scale.get_value())
        self.k_label.set_text("normal" if k >= 6500 else f"{k}K")
        g = int(self.g_scale.get_value())
        self.g_label.set_text("off" if g == 0 else f"{g * 100 // 255}%")

    def debounce(self, key, args):
        """Apply at most every 120 ms while a slider is dragged."""
        if key in self.pending:
            GLib.source_remove(self.pending[key])

        def fire():
            self.pending.pop(key, None)
            subprocess.Popen(args)
            return False

        self.pending[key] = GLib.timeout_add(120, fire)

    def on_kelvin(self, scale):
        self.update_labels()
        k = int(scale.get_value())
        self.debounce("k", ["bedtime", "off"] if k >= 6500 else ["bedtime", str(k)])

    def on_glow(self, scale):
        self.update_labels()
        self.debounce("g", ["kbdlight", str(int(scale.get_value()))])

    def on_bedtime_button(self, _button, arg):
        run("bedtime", arg)
        self.k_scale.handler_block_by_func(self.on_kelvin)
        self.k_scale.set_value(current_kelvin())
        self.k_scale.handler_unblock_by_func(self.on_kelvin)
        self.update_labels()

    def on_key(self, _w, event):
        if event.keyval == 0xFF1B:  # Escape
            self.destroy()

    def on_enter(self, _w, _event):
        if self.leave_timer:
            GLib.source_remove(self.leave_timer)
            self.leave_timer = None

    def on_leave(self, _w, event):
        # Leaving into a child widget isn't leaving the panel.
        if event.detail == 2:  # Gdk.NotifyType.INFERIOR
            return
        if self.leave_timer:
            GLib.source_remove(self.leave_timer)
        self.leave_timer = GLib.timeout_add(1200, self.close_after_leave)

    def close_after_leave(self):
        self.destroy()
        return False


def main():
    if toggle_existing():
        return
    with open(PIDFILE, "w") as f:
        f.write(str(os.getpid()))
    try:
        try:
            gi.require_version("GLibUnix", "2.0")
            from gi.repository import GLibUnix

            GLibUnix.signal_add(GLib.PRIORITY_DEFAULT, signal.SIGTERM, Gtk.main_quit)
        except (ImportError, ValueError):
            GLib.unix_signal_add(GLib.PRIORITY_DEFAULT, signal.SIGTERM, Gtk.main_quit)
        Panel().show_all()
        Gtk.main()
    finally:
        try:
            if open(PIDFILE).read() == str(os.getpid()):
                os.remove(PIDFILE)
        except OSError:
            pass


if __name__ == "__main__":
    sys.exit(main())
