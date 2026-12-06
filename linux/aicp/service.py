"""The listener: reads the pad, runs actions and serves the configuration app.

Run by the systemd user unit ai-controller-pro.service. It owns a D-Bus name so
the configuration app can show live key presses, ask for the active window and
reload the config after saving.
"""
import errno
import os
import signal
import sys

import gi

gi.require_version("Gio", "2.0")
from gi.repository import Gio, GLib  # noqa: E402

from . import (DAEMON_BUS, DAEMON_IFACE, DAEMON_PATH, PAD_PRODUCT, PAD_VENDOR,  # noqa: E402
               VERSION, config, evdev)
from .controller import Controller, ShellError, matches  # noqa: E402
from .shell import GnomeShell, Notifier  # noqa: E402

INTERFACE = f"""
<node>
  <interface name="{DAEMON_IFACE}">
    <method name="Reload"/>
    <method name="GetStatus"><arg type="a{{sv}}" direction="out" name="status"/></method>
    <method name="GetActiveWindow">
      <arg type="s" direction="out" name="app_id"/>
      <arg type="s" direction="out" name="wm_class"/>
      <arg type="s" direction="out" name="title"/>
      <arg type="b" direction="out" name="is_target"/>
    </method>
    <signal name="Pressed">
      <arg type="s" name="control"/>
      <arg type="s" name="code"/>
    </signal>
    <signal name="StatusChanged"/>
  </interface>
</node>
"""

RESCAN_SECONDS = 2


def log(message):
    print(message, file=sys.stderr, flush=True)


class GLibTimers:
    def start(self, seconds, fn):
        def fire():
            fn()
            return GLib.SOURCE_REMOVE
        return GLib.timeout_add(int(seconds * 1000), fire)

    def cancel(self, handle):
        GLib.source_remove(handle)


class Service:
    def __init__(self, loop):
        self.loop = loop
        self.bus = Gio.bus_get_sync(Gio.BusType.SESSION, None)
        self.cfg = config.load()
        for w in self.cfg.warnings:
            log("config: " + w)
        self.shell = GnomeShell(self.bus)
        self.notify = Notifier(self.bus)
        self.controller = Controller(self.cfg, self.shell, self.notify, GLibTimers())
        self.devices = {}  # path -> (fd, watch_id, name, grabbed)
        self.permission_denied = set()
        self.warned_permission = False

    # ------------------------------------------------------------------ D-Bus
    def export(self):
        info = Gio.DBusNodeInfo.new_for_xml(INTERFACE)
        self.bus.register_object(DAEMON_PATH, info.interfaces[0], self._on_call, None, None)
        Gio.bus_own_name_on_connection(
            self.bus, DAEMON_BUS, Gio.BusNameOwnerFlags.DO_NOT_QUEUE,
            lambda *a: log(f"AI Controller Pro {VERSION}: escuchando"),
            self._on_name_lost)

    def _on_name_lost(self, *args):
        log("Ya hay otro listener de AI Controller Pro en marcha; salgo.")
        self.loop.quit()

    def _emit(self, name, params=None):
        try:
            self.bus.emit_signal(None, DAEMON_PATH, DAEMON_IFACE, name, params)
        except GLib.Error as e:
            log(f"signal {name}: {e.message}")

    def _on_call(self, conn, sender, path, iface, method, params, invocation):
        if method == "Reload":
            self.reload()
            invocation.return_value(None)
        elif method == "GetStatus":
            invocation.return_value(GLib.Variant("(a{sv})", (self.status(),)))
        elif method == "GetActiveWindow":
            try:
                focus = self.shell.get_focus()
            except ShellError as e:
                invocation.return_dbus_error(DAEMON_IFACE + ".ShellError", str(e))
                return
            if focus is None:
                invocation.return_value(GLib.Variant("(sssb)", ("", "", "", False)))
            else:
                invocation.return_value(GLib.Variant("(sssb)", (
                    focus.app_id, focus.wm_class, focus.title, matches(focus, self.cfg.app_ids))))
        else:
            invocation.return_dbus_error("org.freedesktop.DBus.Error.UnknownMethod", method)

    def status(self):
        try:
            shell_version = self.shell.version()
            shell_error = ""
        except ShellError as e:
            shell_version, shell_error = 0, str(e)
        return {
            "version": GLib.Variant("s", VERSION),
            "pad": GLib.Variant("b", bool(self.devices)),
            "devices": GLib.Variant("as", [d[2] for d in self.devices.values()]),
            "grabbed": GLib.Variant("b", all(d[3] for d in self.devices.values())),
            "permission_denied": GLib.Variant("b", bool(self.permission_denied)),
            "shell": GLib.Variant("b", shell_version > 0),
            "shell_error": GLib.Variant("s", shell_error),
            "config": GLib.Variant("s", config.config_path()),
            "warnings": GLib.Variant("as", self.cfg.warnings),
        }

    def reload(self):
        self.cfg = config.load()
        for w in self.cfg.warnings:
            log("config: " + w)
        self.controller.reconfigure(self.cfg)
        log("configuración recargada")
        self._emit("StatusChanged")

    # ------------------------------------------------------------------ devices
    def scan(self):
        # AICP_DEVICES (comma separated paths, e.g. a FIFO of raw input_event structs)
        # replaces device discovery; for development and the end-to-end test only.
        override = os.environ.get("AICP_DEVICES")
        if override:
            found = {p: p for p in override.split(",") if p}
        else:
            found = dict(evdev.find_devices(PAD_VENDOR, PAD_PRODUCT))
        changed = False
        for path in list(self.devices):
            if path not in found:
                self._close(path)
                changed = True
        for path, name in found.items():
            if path in self.devices:
                continue
            try:
                fd, grabbed = evdev.open_device(path, grab=not override)
            except OSError as e:
                if e.errno in (errno.EACCES, errno.EPERM):
                    if path not in self.permission_denied:
                        self.permission_denied.add(path)
                        changed = True
                        self._warn_permission()
                elif e.errno != errno.ENOENT:
                    log(f"{path}: {e}")
                continue
            self.permission_denied.discard(path)
            watch = GLib.unix_fd_add_full(
                GLib.PRIORITY_DEFAULT, fd, GLib.IOCondition.IN | GLib.IOCondition.HUP | GLib.IOCondition.ERR,
                self._on_input, path)
            self.devices[path] = (fd, watch, name, grabbed)
            log(f"teclado conectado: {path} ({name}){'' if grabbed else ' — sin exclusividad'}")
            changed = True
        if changed:
            self._emit("StatusChanged")
        return GLib.SOURCE_CONTINUE

    def _warn_permission(self):
        if self.warned_permission:
            return
        self.warned_permission = True
        log("Sin permiso para leer el teclado: instala la regla udev (ver install-linux.sh).")
        self.notify("Sin permiso para leer el miniteclado. Instala la regla udev "
                    "(bash install-linux.sh) y reconecta el teclado.", 6000)

    def _close(self, path):
        fd, watch, name, _ = self.devices.pop(path)
        GLib.source_remove(watch)
        try:
            os.close(fd)
        except OSError:
            pass
        log(f"teclado desconectado: {path}")

    def _on_input(self, fd, condition, path):
        try:
            events = evdev.read_events(fd)
        except OSError:
            # Unplugged. Returning SOURCE_REMOVE drops the watch; close the fd here.
            self.devices.pop(path, None)
            try:
                os.close(fd)
            except OSError:
                pass
            log(f"teclado desconectado: {path}")
            self._emit("StatusChanged")
            return GLib.SOURCE_REMOVE
        for when, etype, code, value in events:
            for name in evdev.decode(etype, code, value):
                control = self.cfg.control_for_code(name)
                # Signal first, so the configuration app lights the key up at once.
                self._emit("Pressed", GLib.Variant("(ss)", (control.name if control else "", name)))
                if control:
                    self.controller.run(control, when)
        return GLib.SOURCE_CONTINUE

    def close_all(self):
        for path in list(self.devices):
            self._close(path)


def main():
    loop = GLib.MainLoop()
    service = Service(loop)
    service.export()
    service.scan()
    GLib.timeout_add_seconds(RESCAN_SECONDS, service.scan)
    for sig in (signal.SIGINT, signal.SIGTERM):
        GLib.unix_signal_add(GLib.PRIORITY_HIGH, sig, loop.quit)
    try:
        loop.run()
    finally:
        service.close_all()


if __name__ == "__main__":
    main()
