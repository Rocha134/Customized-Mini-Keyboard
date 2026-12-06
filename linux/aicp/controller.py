"""What each action does in Claude Desktop (pure logic, unit-tested with fakes).

Like the Windows listener it only sends Claude's official keyboard shortcuts, and
the same safety rules apply:
- Nothing happens unless Claude is the focused window.
- Every key combo is sent to the window that was focused when the action
  started; the GNOME extension refuses it if the focus moved (S02).
- Text is pasted, never sent: no Enter after it.
- The knob press only sends Enter once enter_confirms is on, because if the
  effort menu did not open, Enter would send the user's draft.
"""
import time
from typing import NamedTuple

from .config import KNOB_ACTIONS


class Focus(NamedTuple):
    app_id: str
    wm_class: str
    title: str
    window_id: int


class ShellError(Exception):
    """The GNOME Shell extension is missing or failed."""


class Abort(Exception):
    pass


def matches(focus, ids):
    """True if the focused window belongs to one of the configured app ids."""
    if not focus:
        return False
    names = set()
    for value in (focus.app_id, focus.wm_class):
        value = (value or "").strip().lower()
        if value.endswith(".desktop"):
            value = value[: -len(".desktop")]
        if value:
            names.add(value)
    return any(i.strip().lower() in names for i in ids)


class Controller:
    """shell: object with get_focus(), send_keys(window_id, steps), get_clipboard(),
    set_clipboard(text). notify(msg, ms). timers: start(seconds, fn) -> handle and
    cancel(handle)."""

    def __init__(self, cfg, shell, notify, timers, sleep=time.sleep, clock=time.monotonic):
        self.cfg, self.shell, self.notify, self.timers = cfg, shell, notify, timers
        self.sleep, self.clock = sleep, clock
        self.busy = False
        self.knob_open = False
        self.knob_window = 0
        self.knob_timer = None
        self.knob_dir = 0        # direction of the clicks being counted
        self.knob_clicks = 0     # clicks not yet turned into a step
        self.knob_last = None    # time of the previous click (pad timestamp)
        self.when = 0.0
        self.last_shell_warning = -1e9

    def reconfigure(self, cfg):
        self._drop_knob()
        self.cfg = cfg

    # ------------------------------------------------------------------ entry point
    def press(self, code, when=None):
        """Handles one key code from the pad. Returns the control name, or None."""
        control = self.cfg.control_for_code(code)
        if control is None:
            return None
        self.run(control, when)
        return control.name

    def run(self, control, when=None):
        """when: the pad's event time in seconds (used to tell fast knob spins)."""
        self.when = self.clock() if when is None else when
        if control.action == "none" or self.busy:
            return
        try:
            focus = self.shell.get_focus()
        except ShellError as e:
            self._shell_problem(e)
            return
        if not matches(focus, self.cfg.app_ids):
            return  # Claude is not in front: the pad does nothing anywhere else.
        self.busy = True
        try:
            if self.knob_open and control.action not in KNOB_ACTIONS:
                self._close_knob(focus)
            getattr(self, "_do_" + control.action)(control, focus)
        except Abort:
            pass
        except ShellError as e:
            if "not a target" in str(e):
                self.notify("Foco cambiado: acción cancelada")
            else:
                self._shell_problem(e)
        finally:
            self.busy = False

    # ------------------------------------------------------------------ helpers
    def _send(self, focus, *steps):
        ok, reason = self.shell.send_keys(focus.window_id, list(steps))
        if not ok:
            if reason == "focus":
                self.notify("Foco cambiado: acción cancelada")
            else:
                self.notify(f"No se pudo enviar ({reason})")
            raise Abort()

    def _wait_menu(self):
        self.sleep(self.cfg.menu_wait_ms / 1000)

    def _shell_problem(self, error):
        now = self.clock()
        if now - self.last_shell_warning < 15:
            return
        self.last_shell_warning = now
        self.notify("Falta la extensión de GNOME de AI Controller Pro. Actívala o cierra sesión "
                    f"y vuelve a entrar tras instalarla. ({error})", 5000)

    # ------------------------------------------------------------------ actions
    def _do_model(self, control, focus):
        self._send(focus, self.cfg.model_menu)
        self._wait_menu()
        self._send(focus, str(control.position))
        self.notify(f"{control.label or 'Modelo'} — enviado. Comprueba el modelo en pantalla.", 2200)

    def _do_new_chat(self, control, focus):
        self._send(focus, self.cfg.new_chat)
        self.notify("Nueva conversación")

    def _do_stop(self, control, focus):
        # Claude's documented "stop" key. Esc is harmless when nothing is running.
        self._send(focus, self.cfg.stop)
        self.notify("■ Stop enviado")

    def _do_text(self, control, focus):
        if not control.text:
            self.notify("Esta tecla no tiene texto configurado")
            return
        try:
            saved = self.shell.get_clipboard()
        except ShellError:
            saved = None
        self.shell.set_clipboard(control.text)
        self.sleep(0.05)
        # Ctrl+End first: append after any draft instead of replacing a selection.
        # Never sends Enter.
        self._send(focus, "<Control>End", "<Control>v")
        self.notify(f"{control.label or 'Texto'}: insertado (no enviado)")
        if saved is not None:
            self.timers.start(0.5, lambda: self._restore_clipboard(saved))

    def _restore_clipboard(self, text):
        try:
            self.shell.set_clipboard(text)
        except ShellError:
            pass

    def _do_shortcut(self, control, focus):
        if not control.keys:
            self.notify("Esta tecla no tiene atajo configurado")
            return
        self._send(focus, control.keys)
        self.notify(f"{control.label or control.keys}: enviado")

    def _do_effort_down(self, control, focus):
        self._knob_turn(-1, focus)

    def _do_effort_up(self, control, focus):
        self._knob_turn(1, focus)

    def _do_effort_apply(self, control, focus):
        if not self.knob_open:
            self.notify("Gira la perilla primero")
            return
        window = self.knob_window
        self._drop_knob()
        if not self.cfg.enter_confirms:
            self.notify("Confirma el nivel en el menú con Enter (perilla sin calibrar)", 3000)
            return
        if focus.window_id != window:
            self.notify("Foco cambiado: acción cancelada")
            return
        self._send(focus, "Return")
        self.notify("Enter enviado. Comprueba el nivel en el selector.", 2000)

    # ------------------------------------------------------------------ knob
    # The native effort menu is the preview: it shows the real current value, each
    # turn moves the highlight one step and the press applies it.
    def _knob_turn(self, direction, focus):
        previous, self.knob_last = self.knob_last, self.when
        if not self.knob_open or self.knob_window != focus.window_id:
            self._send(focus, self.cfg.effort_menu)
            self.knob_open, self.knob_window = True, focus.window_id
            self.knob_dir, self.knob_clicks = direction, 0
            self._wait_menu()
            self.notify("Esfuerzo: gira para elegir, pulsa la perilla para aplicar", 2500)
        else:
            steps = self._knob_steps(direction, previous)
            if steps:
                key = self.cfg.cw_key if direction > 0 else self.cfg.ccw_key
                self._send(focus, *([key] * steps))
        if self.knob_timer is not None:
            self.timers.cancel(self.knob_timer)
        self.knob_timer = self.timers.start(self.cfg.knob_timeout, self._knob_timeout)

    def _knob_steps(self, direction, previous):
        """Clicks -> menu steps. clicks_per_step makes the knob less sensitive; while
        spinning fast (clicks closer than fast_ms) each click counts fast_steps times,
        which makes up for clicks the pad drops on fast spins."""
        if direction != self.knob_dir:
            self.knob_dir, self.knob_clicks = direction, 0
        self.knob_clicks += 1
        steps, self.knob_clicks = divmod(self.knob_clicks, self.cfg.clicks_per_step)
        fast = (self.cfg.fast_ms > 0 and previous is not None
                and (self.when - previous) * 1000 < self.cfg.fast_ms)
        return steps * (self.cfg.fast_steps if fast else 1)

    def _knob_timeout(self):
        self.knob_timer = None
        if not self.knob_open:
            return
        window = self.knob_window
        self.knob_open = False
        try:
            focus = self.shell.get_focus()
            if focus and focus.window_id == window:
                self.shell.send_keys(window, ["Escape"])
        except ShellError:
            pass
        self.notify("Sin confirmar: no se cambió nada")

    def _close_knob(self, focus):
        """Another action while the effort menu is open: close it without changes."""
        window = self.knob_window
        self._drop_knob()
        if focus.window_id == window:
            self.shell.send_keys(window, ["Escape"])
            self._wait_menu()

    def _drop_knob(self):
        if self.knob_timer is not None:
            self.timers.cancel(self.knob_timer)
            self.knob_timer = None
        self.knob_open = False
        self.knob_window = 0
        self.knob_dir, self.knob_clicks, self.knob_last = 0, 0, None
