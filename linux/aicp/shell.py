"""Talks to the AI Controller Pro GNOME Shell extension over D-Bus.

On Wayland an ordinary program can neither see which window is focused nor send
keys to it. The extension runs inside GNOME Shell, so it can do both; it exposes
a small D-Bus interface (see linux/gnome-extension/.../extension.js) and only ever
types into windows of the apps listed in the config ([app] ids).
"""
import gi

gi.require_version("Gio", "2.0")
from gi.repository import Gio, GLib  # noqa: E402

from . import SHELL_BUS, SHELL_IFACE, SHELL_PATH  # noqa: E402
from .controller import Focus, ShellError  # noqa: E402


class GnomeShell:
    def __init__(self, bus=None):
        self.bus = bus or Gio.bus_get_sync(Gio.BusType.SESSION, None)

    def _call(self, method, params=None, reply="()", timeout_ms=1500):
        try:
            result = self.bus.call_sync(
                SHELL_BUS, SHELL_PATH, SHELL_IFACE, method, params,
                GLib.VariantType(reply), Gio.DBusCallFlags.NO_AUTO_START, timeout_ms, None)
        except GLib.Error as e:
            if "ServiceUnknown" in e.message or "not provided by any .service" in e.message:
                raise ShellError("extensión no activa") from None
            raise ShellError(e.message) from None
        return result.unpack()

    def version(self):
        return self._call("GetVersion", reply="(u)")[0]

    def get_focus(self):
        app_id, wm_class, title, window_id = self._call("GetFocus", reply="(ssst)")
        if not window_id:
            return None
        return Focus(app_id, wm_class, title, window_id)

    def send_keys(self, window_id, steps):
        """steps: accelerators sent one after another, e.g. ['<Control>End', '<Control>v'].
        Returns (ok, reason); reason is 'focus' when the focus changed."""
        return self._call("SendKeys", GLib.Variant("(tas)", (window_id, steps)), reply="(bs)")

    def get_clipboard(self):
        """Text on the clipboard, or None if it holds no text (e.g. an image)."""
        has_text, text = self._call("GetClipboard", reply="(bs)")
        return text if has_text else None

    def set_clipboard(self, text):
        self._call("SetClipboard", GLib.Variant("(s)", (text,)))


class Notifier:
    """Short on-screen notices through the desktop's notification service."""

    def __init__(self, bus=None):
        self.bus = bus or Gio.bus_get_sync(Gio.BusType.SESSION, None)
        self.last_id = 0

    def __call__(self, message, ms=1600):
        hints = {"transient": GLib.Variant("b", True), "urgency": GLib.Variant("y", 0)}
        params = GLib.Variant("(susssasa{sv}i)", (
            "AI Controller Pro", self.last_id, "input-keyboard", "AI Controller Pro",
            message, [], hints, ms))
        try:
            result = self.bus.call_sync(
                "org.freedesktop.Notifications", "/org/freedesktop/Notifications",
                "org.freedesktop.Notifications", "Notify", params, GLib.VariantType("(u)"),
                Gio.DBusCallFlags.NONE, 1000, None)
            self.last_id = result.unpack()[0]
        except GLib.Error as e:
            print(f"aviso no mostrado: {message} ({e.message})", flush=True)
