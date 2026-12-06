// AI Controller Pro — GNOME Shell helper for the Linux listener (linux/aicp).
//
// On Wayland a normal program cannot see the focused window or type into it.
// This extension runs inside GNOME Shell and exposes a small D-Bus interface on
// the session bus for the listener:
//   GetFocus      -> app id, WM class, title and id of the focused window
//   SendKeys      -> types key combos (e.g. "<Control><Shift>i") into it
//   Get/SetClipboard -> used to paste a prompt without sending it
// Safety: SendKeys and the clipboard methods only work while the focused window
// belongs to one of the apps in [app] ids of ~/.config/ai-controller-pro/config.ini,
// and SendKeys refuses if the focus moved to another window since the action began.
import Clutter from 'gi://Clutter';
import Gio from 'gi://Gio';
import GLib from 'gi://GLib';
import Shell from 'gi://Shell';
import St from 'gi://St';

import {Extension} from 'resource:///org/gnome/shell/extensions/extension.js';
import * as Main from 'resource:///org/gnome/shell/ui/main.js';

const BUS_NAME = 'io.github.rocha134.AIControllerPro.Shell';
const OBJECT_PATH = '/io/github/rocha134/AIControllerPro/Shell';
const API_VERSION = 1;
const DEFAULT_IDS = ['com.anthropic.claude', 'claude-desktop'];

const IFACE = `
<node>
  <interface name="io.github.rocha134.AIControllerPro.Shell">
    <method name="GetVersion">
      <arg type="u" direction="out" name="version"/>
    </method>
    <method name="GetFocus">
      <arg type="s" direction="out" name="app_id"/>
      <arg type="s" direction="out" name="wm_class"/>
      <arg type="s" direction="out" name="title"/>
      <arg type="t" direction="out" name="window_id"/>
    </method>
    <method name="SendKeys">
      <arg type="t" direction="in" name="window_id"/>
      <arg type="as" direction="in" name="steps"/>
      <arg type="b" direction="out" name="ok"/>
      <arg type="s" direction="out" name="reason"/>
    </method>
    <method name="GetClipboard">
      <arg type="b" direction="out" name="has_text"/>
      <arg type="s" direction="out" name="text"/>
    </method>
    <method name="SetClipboard">
      <arg type="s" direction="in" name="text"/>
    </method>
  </interface>
</node>`;

const MODIFIERS = {
    control: 'Control_L', ctrl: 'Control_L', primary: 'Control_L',
    shift: 'Shift_L', alt: 'Alt_L', mod1: 'Alt_L', super: 'Super_L',
};

// '<Control><Shift>i' -> [keyval Control_L, keyval Shift_L, keyval i], or null.
function parseAccel(accel) {
    const m = /^((?:<[A-Za-z]+>)*)([A-Za-z0-9_]+)$/.exec(accel.trim());
    if (!m)
        return null;
    const keys = [];
    for (const [, mod] of m[1].matchAll(/<([A-Za-z]+)>/g)) {
        const name = MODIFIERS[mod.toLowerCase()];
        if (!name)
            return null;
        keys.push(Clutter[`KEY_${name}`]);
    }
    const key = Clutter[`KEY_${m[2]}`];
    if (typeof key !== 'number')
        return null;
    keys.push(key);
    return keys;
}

// App ids allowed as targets, read on every call so edits apply at once.
function configuredIds() {
    const path = GLib.build_filenamev([GLib.get_user_config_dir(), 'ai-controller-pro', 'config.ini']);
    try {
        const [, bytes] = GLib.file_get_contents(path);
        let section = '';
        let ids = null;
        for (const raw of new TextDecoder().decode(bytes).split('\n')) {
            const line = raw.trim();
            const header = /^\[(.+)\]$/.exec(line);
            if (header) {
                section = header[1].trim();
                continue;
            }
            const entry = /^ids\s*[=:]\s*(.*)$/.exec(line);
            if (section === 'app' && entry)
                ids = entry[1].split(',').map(x => x.trim().toLowerCase()).filter(Boolean);
        }
        return ids ?? DEFAULT_IDS;
    } catch {
        return DEFAULT_IDS;
    }
}

// The window that really gets typed keys: none while the Activities overview or
// another shell overlay (run dialog, lock screen...) holds the keyboard.
function keyboardWindow() {
    if (Main.overview.visible || Main.modalCount > 0)
        return null;
    return global.display.focus_window;
}

// Menus and dialogs are separate windows on Wayland: use their main window.
function rootWindow(win) {
    let w = win;
    for (let i = 0; w && w.get_transient_for() && i < 10; i++)
        w = w.get_transient_for();
    return w;
}

function describe(win) {
    const app = Shell.WindowTracker.get_default().get_window_app(win);
    let appId = app ? app.get_id() ?? '' : '';
    if (appId.startsWith('window:'))
        appId = '';
    return {
        appId: appId.replace(/\.desktop$/, ''),
        wmClass: win.get_wm_class() ?? '',
        title: win.get_title() ?? '',
        id: win.get_id(),
    };
}

function focusedTarget() {
    const focused = keyboardWindow();
    if (!focused)
        return null;
    const d = describe(rootWindow(focused));
    const ids = configuredIds();
    const ok = [d.appId, d.wmClass].some(v => v && ids.includes(v.toLowerCase()));
    return ok ? d : null;
}

class Bridge {
    constructor() {
        const seat = Clutter.get_default_backend().get_default_seat();
        this._keyboard = seat.create_virtual_device(Clutter.InputDeviceType.KEYBOARD_DEVICE);
    }

    destroy() {
        this._keyboard?.run_dispose();
        this._keyboard = null;
    }

    GetVersion() {
        return API_VERSION;
    }

    GetFocus() {
        const focused = keyboardWindow();
        if (!focused)
            return ['', '', '', 0];
        const d = describe(rootWindow(focused));
        return [d.appId, d.wmClass, d.title, d.id];
    }

    SendKeys(windowId, steps) {
        const focused = keyboardWindow();
        if (!focused || (windowId && rootWindow(focused).get_id() !== windowId))
            return [false, 'focus'];
        if (!focusedTarget())
            return [false, 'not-target'];
        const chords = steps.map(parseAccel);
        const bad = chords.indexOf(null);
        if (bad >= 0)
            return [false, `atajo no válido: ${steps[bad]}`];
        let t = GLib.get_monotonic_time();
        for (const keys of chords) {
            for (const k of keys)
                this._keyboard.notify_keyval(t++, k, Clutter.KeyState.PRESSED);
            for (const k of [...keys].reverse())
                this._keyboard.notify_keyval(t++, k, Clutter.KeyState.RELEASED);
        }
        return [true, ''];
    }

    GetClipboardAsync(params, invocation) {
        if (!focusedTarget()) {
            invocation.return_dbus_error(`${BUS_NAME}.NotTarget`, 'focused window is not a target app');
            return;
        }
        St.Clipboard.get_default().get_text(St.ClipboardType.CLIPBOARD, (_clipboard, text) => {
            invocation.return_value(new GLib.Variant('(bs)', [text !== null, text ?? '']));
        });
    }

    SetClipboardAsync([text], invocation) {
        if (!focusedTarget()) {
            invocation.return_dbus_error(`${BUS_NAME}.NotTarget`, 'focused window is not a target app');
            return;
        }
        St.Clipboard.get_default().set_text(St.ClipboardType.CLIPBOARD, text);
        invocation.return_value(null);
    }
}

export default class AIControllerProExtension extends Extension {
    enable() {
        this._bridge = new Bridge();
        this._dbus = Gio.DBusExportedObject.wrapJSObject(IFACE, this._bridge);
        this._dbus.export(Gio.DBus.session, OBJECT_PATH);
        this._nameId = Gio.bus_own_name_on_connection(
            Gio.DBus.session, BUS_NAME, Gio.BusNameOwnerFlags.NONE, null, null);
    }

    disable() {
        if (this._nameId) {
            Gio.bus_unown_name(this._nameId);
            this._nameId = 0;
        }
        this._dbus?.unexport();
        this._dbus = null;
        this._bridge?.destroy();
        this._bridge = null;
    }
}
