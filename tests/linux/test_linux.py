"""Unit tests for the Linux listener (no pad, no GNOME needed).

Checks config round-trips, event decoding, device discovery and the safety rules
of the action logic against a fake GNOME Shell. They do NOT prove anything about
the real Claude Desktop UI. Run: python3 -m unittest discover -s tests/linux
"""
import os
import struct
import sys
import tempfile
import unittest

sys.path.insert(0, os.path.join(os.path.dirname(__file__), "..", "..", "linux"))

from aicp import config, evdev  # noqa: E402
from aicp.controller import Controller, Focus, ShellError, matches  # noqa: E402

CLAUDE = Focus("com.anthropic.Claude", "com.anthropic.Claude", "Claude", 42)
TERMINAL = Focus("org.gnome.Ptyxis", "org.gnome.Ptyxis", "bash", 7)


class FakeShell:
    def __init__(self, focus=CLAUDE):
        self.focus = focus
        self.sent = []  # (window_id, steps)
        self.clipboard = "draft clipboard"
        self.clipboard_writes = []
        self.move_focus_after = None  # move focus to TERMINAL after N send_keys calls
        self.missing = False

    def get_focus(self):
        if self.missing:
            raise ShellError("extensión no activa")
        return self.focus

    def send_keys(self, window_id, steps):
        if self.focus is None or window_id != self.focus.window_id:
            return False, "focus"
        self.sent.append((window_id, list(steps)))
        if self.move_focus_after is not None and len(self.sent) >= self.move_focus_after:
            self.focus = TERMINAL
        return True, ""

    def get_clipboard(self):
        return self.clipboard

    def set_clipboard(self, text):
        self.clipboard = text
        self.clipboard_writes.append(text)

    def steps(self):
        return [s for _, steps in self.sent for s in steps]


class FakeTimers:
    def __init__(self):
        self.pending = {}
        self.next = 1

    def start(self, seconds, fn):
        h = self.next
        self.next += 1
        self.pending[h] = fn
        return h

    def cancel(self, handle):
        self.pending.pop(handle, None)

    def fire_all(self):
        for h, fn in list(self.pending.items()):
            self.pending.pop(h, None)
            fn()


class Harness:
    def __init__(self, cfg=None, focus=CLAUDE):
        self.cfg = cfg or config.load("/nonexistent/config.ini")
        self.shell = FakeShell(focus)
        self.notices = []
        self.timers = FakeTimers()
        self.c = Controller(self.cfg, self.shell, lambda m, ms=0: self.notices.append(m),
                            self.timers, sleep=lambda s: None, clock=lambda: 1000.0)

    def press(self, code):
        return self.c.press(code)


class ConfigTests(unittest.TestCase):
    def test_defaults_match_hardware_keymap(self):
        cfg = config.load("/nonexistent/config.ini")
        self.assertEqual(cfg.warnings, [])
        codes = {cfg.controls[n].code: cfg.controls[n].label for n in config.CONTROLS}
        self.assertEqual(codes["KEY_F13"], "FAST")
        self.assertEqual(codes["KEY_F14"], "BALANCED")
        self.assertEqual(codes["KEY_F15"], "POWER")
        self.assertEqual(codes["KEY_F16"], "NEW CHAT")
        self.assertEqual(codes["KEY_F17"], "STOP")
        self.assertEqual(codes["KEY_F18"], "REVIEW")
        self.assertEqual(cfg.controls["knob_ccw"].code, "KEY_F19")
        self.assertEqual(cfg.controls["knob_cw"].code, "KEY_F20")
        self.assertEqual(cfg.controls["knob_press"].code, "KEY_INSERT")
        self.assertFalse(cfg.enter_confirms)

    def test_round_trip_keeps_everything(self):
        cfg = config.load("/nonexistent/config.ini")
        cfg.app_ids = ["claude-desktop", "Other.App"]
        cfg.enter_confirms = True
        cfg.knob_timeout = 2.5
        k = cfg.controls["key2"]
        k.text = "Line one with % and ; and #\nline two"
        k.label = "MI PROMPT"
        s = cfg.controls["key4"]
        s.action, s.keys, s.label = "shortcut", "<Control><Shift>p", "PALETA"
        with tempfile.TemporaryDirectory() as d:
            path = os.path.join(d, "sub", "config.ini")
            config.save(cfg, path)
            again = config.load(path)
        self.assertEqual(again.warnings, [])
        self.assertEqual(again.app_ids, ["claude-desktop", "Other.App"])
        self.assertTrue(again.enter_confirms)
        self.assertEqual(again.knob_timeout, 2.5)
        self.assertEqual(again.controls["key2"].text, "Line one with % and ; and #\nline two")
        self.assertEqual(again.controls["key2"].label, "MI PROMPT")
        self.assertEqual(again.controls["key4"].action, "shortcut")
        self.assertEqual(again.controls["key4"].keys, "<Control><Shift>p")

    def test_bad_values_fall_back_with_warnings(self):
        with tempfile.TemporaryDirectory() as d:
            path = os.path.join(d, "config.ini")
            with open(path, "w") as f:
                f.write("[knob]\ntimeout = soon\n[key1]\naction = explode\ncode = KEY_NOPE\n")
            cfg = config.load(path)
        self.assertEqual(cfg.knob_timeout, 4.0)
        self.assertEqual(cfg.controls["key1"].action, "none")
        self.assertEqual(len(cfg.warnings), 3)

    def test_parse_accel(self):
        self.assertEqual(config.parse_accel("<Control><Shift>i"), (["Control", "Shift"], "i"))
        self.assertEqual(config.parse_accel("Escape"), ([], "Escape"))
        self.assertEqual(config.parse_accel("<ctrl>End"), (["Control"], "End"))
        for bad in ("", "<Hyper>x", "<Control>", "Ctrl+I"):
            with self.assertRaises(ValueError):
                config.parse_accel(bad)


class EvdevTests(unittest.TestCase):
    def test_decode_presses_only(self):
        self.assertEqual(evdev.decode(evdev.EV_KEY, 183, 1), ["KEY_F13"])
        self.assertEqual(evdev.decode(evdev.EV_KEY, 183, 0), [])  # release
        self.assertEqual(evdev.decode(evdev.EV_KEY, 183, 2), [])  # auto-repeat
        self.assertEqual(evdev.decode(evdev.EV_KEY, 110, 1), ["KEY_INSERT"])
        self.assertEqual(evdev.decode(0, 0, 0), [])  # EV_SYN

    def test_decode_wheel(self):
        self.assertEqual(evdev.decode(evdev.EV_REL, evdev.REL_WHEEL, 1), ["WHEEL_UP"])
        self.assertEqual(evdev.decode(evdev.EV_REL, evdev.REL_WHEEL, -2), ["WHEEL_DOWN"] * 2)
        self.assertEqual(evdev.decode(evdev.EV_REL, 0, 5), [])  # pointer motion

    def test_read_events_from_a_pipe(self):
        r, w = os.pipe()
        os.set_blocking(r, False)
        os.write(w, evdev.EVENT.pack(12, 500000, 1, 184, 1) + evdev.EVENT.pack(12, 500000, 0, 0, 0))
        self.assertEqual(evdev.read_events(r), [(12.5, 1, 184, 1), (12.5, 0, 0, 0)])
        self.assertEqual(evdev.read_events(r), [])
        os.close(w)
        with self.assertRaises(OSError):
            evdev.read_events(r)
        os.close(r)

    def test_find_devices_by_usb_id(self):
        with tempfile.TemporaryDirectory() as d:
            for ev, vid, pid, name in (("event3", "1189", "8890", "HID 1189:8890"),
                                       ("event4", "046d", "c53f", "Logitech"),
                                       ("event9", "1189", "8890", "HID 1189:8890 Keyboard")):
                base = os.path.join(d, ev, "device", "id")
                os.makedirs(base)
                for path, value in ((os.path.join(base, "vendor"), vid),
                                    (os.path.join(base, "product"), pid),
                                    (os.path.join(d, ev, "device", "name"), name)):
                    with open(path, "w") as f:
                        f.write(value + "\n")
            os.makedirs(os.path.join(d, "input12"))
            found = evdev.find_devices(0x1189, 0x8890, sysfs=d, devdir="/dev/input")
        self.assertEqual(found, [("/dev/input/event3", "HID 1189:8890"),
                                 ("/dev/input/event9", "HID 1189:8890 Keyboard")])

    def test_event_struct_matches_kernel_abi(self):
        self.assertEqual(evdev.EVENT.size, struct.calcsize("llHHi"))
        self.assertIn(evdev.EVENT.size, (16, 24))


class ControllerTests(unittest.TestCase):
    def test_matches(self):
        self.assertTrue(matches(CLAUDE, ["com.anthropic.claude"]))
        self.assertTrue(matches(Focus("com.anthropic.Claude.desktop", "", "", 1), ["com.anthropic.Claude"]))
        self.assertFalse(matches(TERMINAL, ["com.anthropic.Claude"]))
        self.assertFalse(matches(None, ["com.anthropic.Claude"]))

    def test_other_app_in_front_does_nothing(self):
        h = Harness(focus=TERMINAL)
        for code in ("KEY_F13", "KEY_F16", "KEY_F17", "KEY_F18", "KEY_F20", "KEY_INSERT"):
            h.press(code)
        self.assertEqual(h.shell.sent, [])
        self.assertEqual(h.shell.clipboard_writes, [])
        self.assertEqual(h.notices, [])

    def test_unmapped_code_is_ignored(self):
        h = Harness()
        self.assertIsNone(h.press("KEY_A"))
        self.assertEqual(h.shell.sent, [])

    def test_profiles_open_model_menu_then_pick_position(self):
        h = Harness()
        self.assertEqual(h.press("KEY_F13"), "key5")
        self.assertEqual(h.shell.steps(), ["<Control><Shift>i", "3"])
        h.shell.sent.clear()
        h.press("KEY_F15")
        self.assertEqual(h.shell.steps(), ["<Control><Shift>i", "1"])
        self.assertIn("Comprueba el modelo", h.notices[-1])

    def test_new_chat_and_stop(self):
        h = Harness()
        h.press("KEY_F16")
        h.press("KEY_F17")
        self.assertEqual(h.shell.steps(), ["<Control>n", "Escape"])

    def test_focus_change_mid_action_cancels(self):
        h = Harness()
        h.shell.move_focus_after = 1  # focus moves right after the menu shortcut
        h.press("KEY_F14")
        self.assertEqual(h.shell.steps(), ["<Control><Shift>i"])  # digit never typed
        self.assertEqual(h.notices[-1], "Foco cambiado: acción cancelada")

    def test_review_pastes_without_sending_and_restores_clipboard(self):
        h = Harness()
        h.press("KEY_F18")
        self.assertEqual(h.shell.steps(), ["<Control>End", "<Control>v"])
        self.assertNotIn("Return", h.shell.steps())
        self.assertEqual(h.shell.clipboard_writes, [config.REVIEW_PROMPT])
        h.timers.fire_all()
        self.assertEqual(h.shell.clipboard, "draft clipboard")

    def test_review_does_not_restore_non_text_clipboard(self):
        h = Harness()
        h.shell.clipboard = None  # e.g. an image
        h.press("KEY_F18")
        h.timers.fire_all()
        self.assertEqual(h.shell.clipboard_writes, [config.REVIEW_PROMPT])

    def test_knob_first_turn_opens_menu_then_moves(self):
        h = Harness()
        h.press("KEY_F20")
        self.assertEqual(h.shell.steps(), ["<Control><Shift>e"])
        h.press("KEY_F20")
        h.press("KEY_F19")
        self.assertEqual(h.shell.steps(), ["<Control><Shift>e", "Down", "Up"])

    def test_knob_press_without_calibration_never_sends_enter(self):
        h = Harness()
        h.press("KEY_F20")
        h.press("KEY_INSERT")
        self.assertNotIn("Return", h.shell.steps())
        self.assertIn("perilla sin calibrar", h.notices[-1])
        self.assertEqual(h.timers.pending, {})

    def test_knob_press_with_calibration_sends_enter(self):
        h = Harness()
        h.cfg.enter_confirms = True
        h.press("KEY_F20")
        h.press("KEY_F20")
        h.press("KEY_INSERT")
        self.assertEqual(h.shell.steps()[-1], "Return")

    def test_knob_press_alone_does_nothing(self):
        h = Harness()
        h.cfg.enter_confirms = True
        h.press("KEY_INSERT")
        self.assertEqual(h.shell.sent, [])
        self.assertEqual(h.notices[-1], "Gira la perilla primero")

    def test_knob_timeout_closes_menu_without_changes(self):
        h = Harness()
        h.press("KEY_F20")
        h.timers.fire_all()
        self.assertEqual(h.shell.steps(), ["<Control><Shift>e", "Escape"])
        self.assertEqual(h.notices[-1], "Sin confirmar: no se cambió nada")
        h.cfg.enter_confirms = True
        h.press("KEY_INSERT")  # nothing pending any more
        self.assertNotIn("Return", h.shell.steps())

    def test_knob_timeout_after_focus_change_sends_nothing(self):
        h = Harness()
        h.press("KEY_F20")
        h.shell.focus = TERMINAL
        h.timers.fire_all()
        self.assertEqual(h.shell.steps(), ["<Control><Shift>e"])

    def test_other_action_closes_open_effort_menu_first(self):
        h = Harness()
        h.press("KEY_F20")
        h.press("KEY_F16")
        self.assertEqual(h.shell.steps(), ["<Control><Shift>e", "Escape", "<Control>n"])
        self.assertEqual(h.timers.pending, {})

    def test_missing_extension_warns_once(self):
        h = Harness()
        h.shell.missing = True
        h.press("KEY_F13")
        h.press("KEY_F16")
        self.assertEqual(len(h.notices), 1)
        self.assertIn("extensión de GNOME", h.notices[0])

    def test_custom_shortcut_and_none(self):
        cfg = config.load("/nonexistent/config.ini")
        cfg.controls["key1"].action, cfg.controls["key1"].keys = "shortcut", "<Control>k"
        cfg.controls["key2"].action = "none"
        h = Harness(cfg)
        h.press("KEY_F15")
        h.press("KEY_F18")
        self.assertEqual(h.shell.steps(), ["<Control>k"])

    def spin(self, h, code, times):
        for t in times:
            h.c.press(code, when=t)

    def test_knob_clicks_per_step(self):
        h = Harness()
        h.cfg.clicks_per_step = 2
        self.spin(h, "KEY_F20", [0.0, 1.0, 1.2, 1.4, 1.6, 1.8])  # open + 5 clicks -> 2 steps
        self.assertEqual(h.shell.steps(), ["<Control><Shift>e", "Down", "Down"])

    def test_knob_direction_change_restarts_the_count(self):
        h = Harness()
        h.cfg.clicks_per_step = 2
        self.spin(h, "KEY_F20", [0.0, 1.0])     # open + 1 pending click
        self.spin(h, "KEY_F19", [1.2, 1.4])     # the pending right click is dropped
        self.assertEqual(h.shell.steps(), ["<Control><Shift>e", "Up"])

    def test_knob_fast_spin_boost(self):
        h = Harness()
        h.cfg.fast_ms, h.cfg.fast_steps = 100, 3
        self.spin(h, "KEY_F20", [0.0, 1.0, 1.06, 1.5])  # open, slow, fast (60 ms), slow
        self.assertEqual(h.shell.steps(), ["<Control><Shift>e", "Down", "Down", "Down", "Down", "Down"])

    def test_knob_fast_spin_off_by_default(self):
        h = Harness()
        self.spin(h, "KEY_F20", [0.0, 0.05, 0.10, 0.15])
        self.assertEqual(h.shell.steps(), ["<Control><Shift>e", "Down", "Down", "Down"])

    def test_knob_tuning_round_trip_and_limits(self):
        with tempfile.TemporaryDirectory() as d:
            path = os.path.join(d, "config.ini")
            cfg = config.load(path)
            cfg.clicks_per_step, cfg.fast_ms, cfg.fast_steps = 3, 80, 2
            config.save(cfg, path)
            again = config.load(path)
            self.assertEqual((again.clicks_per_step, again.fast_ms, again.fast_steps), (3, 80, 2))
            with open(path) as f:
                text = f.read().replace("clicks_per_step = 3", "clicks_per_step = 0")
            with open(path, "w") as f:
                f.write(text)
            self.assertEqual(config.load(path).clicks_per_step, 1)  # clamped to at least 1

    def test_wheel_codes_can_drive_the_knob(self):
        cfg = config.load("/nonexistent/config.ini")
        cfg.controls["knob_cw"].code = "WHEEL_UP"
        h = Harness(cfg)
        self.assertEqual(h.press("WHEEL_UP"), "knob_cw")
        self.assertEqual(h.shell.steps(), ["<Control><Shift>e"])


if __name__ == "__main__":
    unittest.main()
