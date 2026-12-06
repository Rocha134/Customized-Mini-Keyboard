"""Stand-in window for the end-to-end test: logs every key combo it receives and the
text of its message box. Usage: python3 fake_app.py APP_ID LOGFILE"""
import sys

import gi

gi.require_version("Gtk", "4.0")
gi.require_version("Gdk", "4.0")
from gi.repository import Gdk, Gio, Gtk  # noqa: E402

app_id, log_path = sys.argv[1], sys.argv[2]
log = open(log_path, "a", buffering=1)  # append: the test truncates it between steps


def on_activate(app):
    win = Gtk.ApplicationWindow(application=app, title=f"fake {app_id}")
    win.set_default_size(500, 300)
    view = Gtk.TextView()
    buffer = view.get_buffer()
    keys = Gtk.EventControllerKey(propagation_phase=Gtk.PropagationPhase.CAPTURE)

    def on_key(_ctrl, keyval, _code, state):
        if keyval in (Gdk.KEY_Control_L, Gdk.KEY_Shift_L, Gdk.KEY_Alt_L, Gdk.KEY_Super_L):
            return False
        mods = state & Gtk.accelerator_get_default_mod_mask()
        log.write("key " + Gtk.accelerator_name(Gdk.keyval_to_lower(keyval), mods) + "\n")
        return False
    keys.connect("key-pressed", on_key)
    win.add_controller(keys)
    buffer.connect("changed", lambda b: log.write(
        "text " + b.get_text(b.get_start_iter(), b.get_end_iter(), False).replace("\n", "\\n") + "\n"))
    win.set_child(view)
    win.present()
    view.grab_focus()
    log.write("ready\n")


app = Gtk.Application(application_id=app_id, flags=Gio.ApplicationFlags.NON_UNIQUE)
app.connect("activate", on_activate)
app.run([sys.argv[0]])
