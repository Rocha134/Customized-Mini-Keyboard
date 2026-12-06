"""Configuration app for the macropad (GTK 4 + libadwaita).

Shows the pad as it sits on the desk (knob on top, 3 rows of 2 keys). Click a key
or the knob to choose what it does; press a physical key and it lights up here.
Saving writes ~/.config/ai-controller-pro/config.ini and tells the listener to
reload it.
"""
import sys

import gi

gi.require_version("Gtk", "4.0")
gi.require_version("Adw", "1")
gi.require_version("Gdk", "4.0")
gi.require_version("Gsk", "4.0")
gi.require_version("Graphene", "1.0")
from gi.repository import Adw, Gdk, Gio, GLib, Graphene, Gsk, Gtk  # noqa: E402

from . import DAEMON_BUS, DAEMON_IFACE, DAEMON_PATH, VERSION, config  # noqa: E402
from .controller import ShellError, matches  # noqa: E402
from .shell import GnomeShell  # noqa: E402

APP_ID = "io.github.rocha134.AIControllerPro.Config"
UNIT = "ai-controller-pro.service"
EXTENSION_UUID = "ai-controller-pro@rocha134.github.io"
ACTION_IDS = list(config.ACTIONS)
esc = GLib.markup_escape_text  # row titles, descriptions and toasts are markup

CSS = """
.pad-plate {
  border-radius: 18px; border: 1px solid rgba(255,255,255,0.14);
  background-image: linear-gradient(135deg, rgba(255,255,255,0.11), rgba(255,255,255,0.02) 35%,
                                    rgba(255,255,255,0) 60%),
                    linear-gradient(to bottom, #1b1b1d, #050506);
  box-shadow: 0 12px 24px rgba(0,0,0,0.40), 0 2px 5px rgba(0,0,0,0.35);
}
.screw {
  min-width: 11px; min-height: 11px; border-radius: 9999px;
  background-image: radial-gradient(circle at 35% 35%, #f4f4f4, #7a7a7d 75%);
  box-shadow: 0 1px 1px rgba(0,0,0,0.6);
}
button.keycap {
  min-width: 86px; min-height: 86px; padding: 0; border-radius: 10px;
  color: #f4f4f4; border: 1px solid #070708;
  background-image: linear-gradient(to bottom, #3c3c3f, #252527 55%, #1c1c1e);
  box-shadow: inset 0 1px 0 rgba(255,255,255,0.10), inset 0 -4px 0 rgba(0,0,0,0.55),
              0 3px 5px rgba(0,0,0,0.45);
}
button.keycap:hover { background-image: linear-gradient(to bottom, #48484b, #2c2c2f 55%, #222224); }
button.keycap.selected, button.knob.selected { outline: 3px solid @accent_bg_color; outline-offset: 3px; }
button.keycap.flash { background-image: linear-gradient(to bottom, @accent_bg_color, shade(@accent_bg_color, 0.65)); }
button.keycap .cap-label { font-weight: 800; font-size: 10.5pt; letter-spacing: 0.4px; }
button.keycap .cap-code { font-size: 8pt; opacity: 0.6; font-family: monospace; }
button.knob { padding: 0; border-radius: 9999px; background: none; box-shadow: none;
              min-width: 0; min-height: 0; }
.knob-label { color: rgba(255,255,255,0.72); font-size: 8.5pt; font-weight: 700; }
.knob-arrow { color: rgba(255,255,255,0.45); font-size: 13pt; }
.pad-hint { font-size: 10pt; }
.live { font-family: monospace; font-size: 10pt; }
"""


def rgba(spec, alpha=None):
    color = Gdk.RGBA()
    color.parse(spec)
    if alpha is not None:
        color.alpha = alpha
    return color


def stop(offset, color):
    s = Gsk.ColorStop()
    s.offset, s.color = offset, color
    return s


def circle(cx, cy, r):
    rr = Gsk.RoundedRect()
    rr.init_from_rect(Graphene.Rect().init(cx - r, cy - r, 2 * r, 2 * r), r)
    return rr


class Knob(Gtk.Widget):
    """The knurled knob with its white marker; it turns when the real one does."""

    SIZE = 116

    def __init__(self):
        super().__init__()
        self.set_size_request(self.SIZE, self.SIZE)
        self.angle = -70.0  # degrees clockwise from 12 o'clock, as in the photo
        self.glow = False
        self._anim = None

    def turn(self, degrees):
        if self._anim:
            self._anim.skip()
        self._anim = Adw.TimedAnimation.new(
            self, self.angle, self.angle + degrees, 160,
            Adw.CallbackAnimationTarget.new(self._set_angle))
        self._anim.play()

    def _set_angle(self, value):
        self.angle = value
        self.queue_draw()

    def flash(self):
        self.glow = True
        self.queue_draw()

        def fade():
            self.glow = False
            self.queue_draw()
            return GLib.SOURCE_REMOVE
        GLib.timeout_add(220, fade)

    def do_snapshot(self, snap):
        w, h = self.get_width(), self.get_height()
        cx, cy = w / 2, h / 2
        r_out = min(w, h) / 2 - 5
        r_cap = r_out - 12
        center = Graphene.Point().init(cx, cy)
        snap.append_outset_shadow(circle(cx, cy, r_out), rgba("black", 0.55), 0, 4, 0, 6)

        # Knurled skirt: alternating light/dark ridges.
        n, eps, stops = 72, 1e-4, []
        light, dark = rgba("#303033"), rgba("#0b0b0c")
        for i in range(n):
            a, b = i / n, (i + 0.5) / n
            stops += [stop(a + eps, light), stop(b, light), stop(b + eps, dark), stop((i + 1) / n, dark)]
        bounds = Graphene.Rect().init(cx - r_out, cy - r_out, 2 * r_out, 2 * r_out)
        snap.push_rounded_clip(circle(cx, cy, r_out))
        snap.append_conic_gradient(bounds, center, 0, stops)
        snap.pop()

        # Cap: dark anodised aluminium with turned rings and a bright rim.
        cap = Graphene.Rect().init(cx - r_cap, cy - r_cap, 2 * r_cap, 2 * r_cap)
        snap.push_rounded_clip(circle(cx, cy, r_cap))
        snap.append_linear_gradient(
            cap, Graphene.Point().init(cx - r_cap, cy - r_cap), Graphene.Point().init(cx + r_cap, cy + r_cap),
            [stop(0, rgba("#4a4a4e")), stop(0.45, rgba("#141416")), stop(1, rgba("#2c2c30"))])
        if self.glow:
            accent = Adw.StyleManager.get_default().get_accent_color_rgba()
            accent.alpha = 0.5
            snap.append_color(accent, cap)
        snap.pop()
        for i, r in enumerate(range(6, int(r_cap), 3)):
            ring = rgba("white", 0.03 + 0.025 * (i % 2))
            snap.append_border(circle(cx, cy, r), [1, 1, 1, 1], [ring] * 4)
        snap.append_border(circle(cx, cy, r_cap), [1.2] * 4, [rgba("white", 0.38)] * 4)

        # White marker line.
        snap.save()
        snap.translate(center)
        snap.rotate(self.angle)
        marker = Graphene.Rect().init(-1.6, -(r_cap - 4), 3.2, r_cap * 0.36)
        rr = Gsk.RoundedRect()
        rr.init_from_rect(marker, 1.6)
        snap.push_rounded_clip(rr)
        snap.append_color(rgba("#f6f6f6"), marker)
        snap.pop()
        snap.restore()


class PadView(Gtk.Box):
    """The macropad drawing: knob on top, keys in 3 rows of 2."""

    def __init__(self, on_select):
        super().__init__(orientation=Gtk.Orientation.VERTICAL, spacing=12)
        self.on_select = on_select
        overlay = Gtk.Overlay(child=Gtk.Box(width_request=276, height_request=496),
                              halign=Gtk.Align.CENTER, margin_top=6, margin_bottom=14)
        overlay.add_css_class("pad-plate")
        for halign in (Gtk.Align.START, Gtk.Align.END):
            for valign in (Gtk.Align.START, Gtk.Align.END):
                screw = Gtk.Box(halign=halign, valign=valign, margin_start=12, margin_end=12,
                                margin_top=12, margin_bottom=12)
                screw.add_css_class("screw")
                overlay.add_overlay(screw)

        inner = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=24,
                        halign=Gtk.Align.CENTER, valign=Gtk.Align.START, margin_top=28)
        self.knob = Knob()
        self.knob_button = Gtk.Button(child=self.knob, halign=Gtk.Align.CENTER)
        self.knob_button.add_css_class("knob")
        self.knob_button.set_tooltip_text("Perilla: girar y pulsar")
        self.knob_button.connect("clicked", lambda *_: self.on_select("knob"))
        # What the knob does, around it: turn left | press (below) | turn right.
        self.knob_labels = {n: Gtk.Label() for n in config.KNOB}
        for label in self.knob_labels.values():
            label.add_css_class("knob-label")
        knob_row = Gtk.CenterBox(width_request=228)
        knob_row.set_start_widget(self._knob_side(self.knob_labels["knob_ccw"], "↶"))
        knob_col = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=4)
        knob_col.append(self.knob_button)
        knob_col.append(self.knob_labels["knob_press"])
        knob_row.set_center_widget(knob_col)
        knob_row.set_end_widget(self._knob_side(self.knob_labels["knob_cw"], "↷"))
        inner.append(knob_row)

        grid = Gtk.Grid(column_spacing=20, row_spacing=18, halign=Gtk.Align.CENTER)
        self.keys = {}
        for i, name in enumerate(config.KEYS):
            button = Gtk.Button()
            button.add_css_class("keycap")
            box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=2, valign=Gtk.Align.CENTER)
            label = Gtk.Label(wrap=True, justify=Gtk.Justification.CENTER, max_width_chars=8)
            label.add_css_class("cap-label")
            code = Gtk.Label()
            code.add_css_class("cap-code")
            box.append(label)
            box.append(code)
            button.set_child(box)
            button.connect("clicked", lambda _b, n=name: self.on_select(n))
            grid.attach(button, i % 2, i // 2, 1, 1)
            self.keys[name] = (button, label, code)
        inner.append(grid)
        overlay.add_overlay(inner)
        self.append(overlay)

    @staticmethod
    def _knob_side(label, arrow):
        box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, valign=Gtk.Align.CENTER, width_request=46)
        icon = Gtk.Label(label=arrow)
        icon.add_css_class("knob-arrow")
        box.append(icon)
        box.append(label)
        return box

    def refresh(self, cfg, selected):
        for name, label in self.knob_labels.items():
            c = cfg.controls[name]
            label.set_text(c.label or ("—" if c.action == "none" else config.ACTIONS[c.action].split(":")[-1].strip()))
        for name, (button, label, code) in self.keys.items():
            c = cfg.controls[name]
            text = c.label or ("—" if c.action == "none" else config.ACTIONS[c.action])
            label.set_text(text)
            code.set_text(config.code_label(c.code))
            button.set_tooltip_text(f"{config.CONTROL_NAMES[name]}\n{config.ACTIONS[c.action]}")
            if name == selected:
                button.add_css_class("selected")
            else:
                button.remove_css_class("selected")
        if selected == "knob":
            self.knob_button.add_css_class("selected")
        else:
            self.knob_button.remove_css_class("selected")

    def flash(self, control):
        if control in self.keys:
            button = self.keys[control][0]
            button.add_css_class("flash")
            GLib.timeout_add(220, lambda: button.remove_css_class("flash") or GLib.SOURCE_REMOVE)
        elif control == "knob_ccw":
            self.knob.turn(-24)
        elif control == "knob_cw":
            self.knob.turn(24)
        elif control == "knob_press":
            self.knob.flash()


class Window(Adw.ApplicationWindow):
    def __init__(self, app):
        super().__init__(application=app, title="AI Controller Pro")
        self.set_default_size(1000, 720)
        self.cfg = config.load()
        self.selected = "key1"
        self.detecting = None
        self.recording = None  # (control, entry row) while capturing a shortcut
        self.dirty = False
        self.daemon = None
        self.status = {}
        self.shell = None

        self.toasts = Adw.ToastOverlay()
        view = Adw.ToolbarView()
        header = Adw.HeaderBar()
        self.stack = Adw.ViewStack()
        switcher = Adw.ViewSwitcher(stack=self.stack, policy=Adw.ViewSwitcherPolicy.WIDE)
        header.set_title_widget(switcher)
        self.save_button = Gtk.Button(label="Guardar")
        self.save_button.add_css_class("suggested-action")
        self.save_button.set_sensitive(False)
        self.save_button.connect("clicked", lambda *_: self.save())
        header.pack_end(self.save_button)
        menu = Gio.Menu()
        menu.append("Recargar desde el archivo", "win.revert")
        menu.append("Valores predeterminados", "win.defaults")
        menu.append("Acerca de", "win.about")
        header.pack_end(Gtk.MenuButton(icon_name="open-menu-symbolic", menu_model=menu))
        view.add_top_bar(header)
        self.banner = Adw.Banner()
        self.banner.connect("button-clicked", self._on_banner_button)
        view.add_top_bar(self.banner)

        self.editor_holder = Adw.Bin(hexpand=True)
        keys_page = Gtk.Box(spacing=0)
        stage = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=14, margin_top=24,
                        margin_bottom=24, margin_start=24, margin_end=12, valign=Gtk.Align.START)
        self.pad = PadView(self.select)
        stage.append(self.pad)
        hint = Gtk.Label(label="Haz clic en una tecla o en la perilla para configurarla.\n"
                               "Al pulsar el miniteclado, la tecla se ilumina aquí.",
                         justify=Gtk.Justification.CENTER)
        hint.add_css_class("dim-label")
        hint.add_css_class("pad-hint")
        stage.append(hint)
        self.live = Gtk.Label(label=" ")
        self.live.add_css_class("live")
        stage.append(self.live)
        keys_page.append(stage)
        keys_page.append(Gtk.Separator(orientation=Gtk.Orientation.VERTICAL))
        keys_page.append(self.editor_holder)
        self.stack.add_titled_with_icon(keys_page, "keys", "Teclas", "input-keyboard-symbolic")

        self.settings_holder = Adw.Bin()
        self.stack.add_titled_with_icon(self.settings_holder, "settings", "Ajustes", "emblem-system-symbolic")
        view.set_content(self.stack)
        self.toasts.set_child(view)
        self.set_content(self.toasts)

        for name, cb in (("revert", self._revert), ("defaults", self._defaults), ("about", self._about)):
            action = Gio.SimpleAction.new(name, None)
            action.connect("activate", cb)
            self.add_action(action)

        keys = Gtk.EventControllerKey(propagation_phase=Gtk.PropagationPhase.CAPTURE)
        keys.connect("key-pressed", self._on_key_pressed)
        self.add_controller(keys)
        self.connect("close-request", self._on_close_request)

        self.rebuild()
        self._connect_daemon()

    # ------------------------------------------------------------------ state
    def select(self, name):
        self.selected = name
        self.detecting = None
        self.rebuild_editor()
        self.pad.refresh(self.cfg, self.selected)

    def changed(self, refresh_editor=False):
        self.dirty = True
        self.save_button.set_sensitive(True)
        self.pad.refresh(self.cfg, self.selected)
        if refresh_editor:
            self.rebuild_editor()

    def rebuild(self):
        self.pad.refresh(self.cfg, self.selected)
        self.rebuild_editor()
        self.rebuild_settings()

    def toast(self, text):
        self.toasts.add_toast(Adw.Toast(title=esc(text), timeout=3))

    # ------------------------------------------------------------------ editor
    def rebuild_editor(self):
        page = Adw.PreferencesPage()
        names = config.KNOB if self.selected == "knob" else [self.selected]
        if self.selected == "knob":
            intro = Adw.PreferencesGroup(
                title="Perilla",
                description="Por defecto la perilla elige el nivel de esfuerzo de Claude: al girar se "
                            "abre el menú nativo y se mueve la selección; al pulsar se aplica.")
            page.add(intro)
        for name in names:
            page.add(self._control_group(name))
        self.editor_holder.set_child(page)

    def _control_group(self, name):
        c = self.cfg.controls[name]
        group = Adw.PreferencesGroup(title=config.CONTROL_NAMES[name])

        action_row = Adw.ComboRow(title="Acción", model=Gtk.StringList.new(list(config.ACTIONS.values())))
        action_row.set_selected(ACTION_IDS.index(c.action))

        def on_action(row, _pspec):
            new = ACTION_IDS[row.get_selected()]
            if new != c.action:
                c.action = new
                if new == "text" and not c.text:
                    c.text = config.REVIEW_PROMPT
                self.changed(refresh_editor=True)
        action_row.connect("notify::selected", on_action)
        group.add(action_row)

        if c.action != "none":
            label_row = Adw.EntryRow(title="Etiqueta (se muestra en la tecla)", text=c.label)

            def on_label(row):
                c.label = row.get_text().strip()
                self.changed()
            label_row.connect("changed", on_label)
            group.add(label_row)

        if c.action == "model":
            pos = Adw.SpinRow.new_with_range(1, 9, 1)
            pos.set_title("Posición en el menú de modelos")
            pos.set_subtitle("Cuenta desde arriba en el menú que abre "
                             f"{self._accel_text(self.cfg.model_menu)} en Claude")
            pos.set_value(c.position)

            def on_pos(row, _pspec):
                c.position = int(row.get_value())
                self.changed()
            pos.connect("notify::value", on_pos)
            group.add(pos)
        elif c.action == "text":
            group.add(self._text_row(c))
        elif c.action == "shortcut":
            group.add(self._shortcut_row(c))
        elif c.action in ("effort_down", "effort_up", "effort_apply", "stop", "new_chat"):
            info = {
                "effort_down": "Abre el menú de esfuerzo o sube la selección.",
                "effort_up": "Abre el menú de esfuerzo o baja la selección.",
                "effort_apply": "Aplica el nivel elegido (envía Enter solo si está activado en Ajustes).",
                "stop": f"Envía {self._accel_text(self.cfg.stop)}, el atajo de Claude para detener.",
                "new_chat": f"Envía {self._accel_text(self.cfg.new_chat)}.",
            }[c.action]
            group.add(Adw.ActionRow(title="Qué hace", subtitle=info))

        code_row = Adw.ActionRow(title="Código que envía el teclado",
                                 subtitle=self._code_subtitle(name))
        detect = Gtk.Button(valign=Gtk.Align.CENTER)
        if self.detecting == name:
            detect.set_label("Cancelar")
        else:
            detect.set_label("Detectar")
        detect.set_sensitive(self.daemon is not None)
        if self.daemon is None:
            detect.set_tooltip_text("Inicia el servicio para detectar teclas")
        detect.connect("clicked", lambda *_: self._toggle_detect(name))
        code_row.add_suffix(detect)
        group.add(code_row)
        return group

    def _code_subtitle(self, name):
        if self.detecting == name:
            return "Pulsa ahora esa tecla (o gira/pulsa la perilla) en el miniteclado…"
        c = self.cfg.controls[name]
        return f"{config.code_label(c.code)}  ·  {c.code}" if c.code else "Sin asignar"

    def _text_row(self, c):
        row = Adw.PreferencesRow(activatable=False)
        box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=6, margin_top=10, margin_bottom=10,
                      margin_start=12, margin_end=12)
        title = Gtk.Label(label="Texto que se pega en el cuadro de mensaje (nunca se envía)", xalign=0)
        title.add_css_class("dim-label")
        box.append(title)
        buffer = Gtk.TextBuffer(text=c.text)
        view = Gtk.TextView(buffer=buffer, wrap_mode=Gtk.WrapMode.WORD_CHAR, top_margin=6, bottom_margin=6,
                            left_margin=6, right_margin=6)
        scroller = Gtk.ScrolledWindow(child=view, min_content_height=130)
        scroller.add_css_class("card")
        box.append(scroller)

        def on_text(buf):
            c.text = buf.get_text(buf.get_start_iter(), buf.get_end_iter(), False).strip()
            self.changed()
        buffer.connect("changed", on_text)
        row.set_child(box)
        return row

    def _shortcut_row(self, c):
        row = Adw.EntryRow(title=esc("Atajo (p. ej. <Control><Shift>p)"), text=c.keys)
        record = Gtk.Button(icon_name="media-record-symbolic", valign=Gtk.Align.CENTER,
                            tooltip_text="Grabar: pulsa la combinación en tu teclado")
        record.add_css_class("flat")

        def on_record(*_):
            self.recording = (c, row)
            row.set_text("")
            row.set_title("Pulsa la combinación…")
        record.connect("clicked", on_record)
        row.add_suffix(record)

        def on_changed(r):
            text = r.get_text().strip()
            if self._valid_accel(text):
                r.remove_css_class("error")
                c.keys = text
                self.changed()
            else:
                r.add_css_class("error")
        row.connect("changed", on_changed)
        return row

    def _toggle_detect(self, name):
        self.detecting = None if self.detecting == name else name
        self.rebuild_editor()

    def _on_key_pressed(self, _ctrl, keyval, _keycode, state):
        if not self.recording:
            return False
        if keyval in (Gdk.KEY_Shift_L, Gdk.KEY_Shift_R, Gdk.KEY_Control_L, Gdk.KEY_Control_R,
                      Gdk.KEY_Alt_L, Gdk.KEY_Alt_R, Gdk.KEY_Super_L, Gdk.KEY_Super_R, Gdk.KEY_ISO_Level3_Shift):
            return True
        mods = state & Gtk.accelerator_get_default_mod_mask()
        accel = Gtk.accelerator_name(Gdk.keyval_to_lower(keyval), mods).replace("<Primary>", "<Control>")
        control, row = self.recording
        self.recording = None
        row.set_title(esc("Atajo (p. ej. <Control><Shift>p)"))
        row.set_text(accel)
        return True

    @staticmethod
    def _valid_accel(text):
        try:
            _mods, key = config.parse_accel(text)
        except ValueError:
            return False
        keyval = Gdk.keyval_from_name(key)
        return keyval not in (0, Gdk.KEY_VoidSymbol)

    @staticmethod
    def _accel_text(accel):
        try:
            mods, key = config.parse_accel(accel)
        except ValueError:
            return accel
        names = {"Control": "Ctrl", "Shift": "Shift", "Alt": "Alt", "Super": "Super"}
        key = {"Escape": "Esc", "Return": "Enter"}.get(key, key.upper() if len(key) == 1 else key)
        return "+".join([names[m] for m in mods] + [key])

    # ------------------------------------------------------------------ settings page
    def rebuild_settings(self):
        page = Adw.PreferencesPage()

        app = Adw.PreferencesGroup(
            title="Aplicación",
            description="El miniteclado solo actúa cuando una ventana de estas apps está delante.")
        ids = Adw.EntryRow(title="Identificadores (separados por comas)", text=", ".join(self.cfg.app_ids))

        def on_ids(row):
            values = [i.strip() for i in row.get_text().split(",") if i.strip()]
            if values:
                self.cfg.app_ids = values
                self.changed()
        ids.connect("changed", on_ids)
        app.add(ids)
        self.active_row = Adw.ActionRow(
            title="Ventana activa",
            subtitle="Pulsa «Comprobar» y cambia a Claude en 3 segundos.")
        check = Gtk.Button(label="Comprobar", valign=Gtk.Align.CENTER)
        check.connect("clicked", lambda *_: self._check_active_window(3, ids))
        self.active_row.add_suffix(check)
        app.add(self.active_row)
        page.add(app)

        shortcuts = Adw.PreferencesGroup(
            title="Atajos de Claude",
            description=esc("Atajos oficiales de Claude Desktop (pestaña Code). Sintaxis: <Control><Shift>i."))
        for key, title in (("new_chat", "Nueva conversación"), ("stop", "Detener"),
                           ("model_menu", "Menú de modelo"), ("effort_menu", "Menú de esfuerzo")):
            shortcuts.add(self._accel_setting(key, title))
        page.add(shortcuts)

        knob = Adw.PreferencesGroup(title="Perilla y menús")
        knob.add(self._accel_setting("cw_key", "Tecla al girar a la derecha"))
        knob.add(self._accel_setting("ccw_key", "Tecla al girar a la izquierda"))
        timeout = Adw.SpinRow.new_with_range(1, 15, 1)
        timeout.set_title("Segundos para confirmar")
        timeout.set_subtitle("Si no pulsas la perilla en este tiempo, se cierra el menú sin cambios")
        timeout.set_value(self.cfg.knob_timeout)
        timeout.connect("notify::value", lambda r, _p: self._set("knob_timeout", r.get_value()))
        knob.add(timeout)
        enter = Adw.SwitchRow(
            title="Pulsar la perilla envía Enter",
            subtitle="Actívalo solo después de comprobar que al girar la perilla se abre el menú de "
                     "esfuerzo de Claude. Si el menú no se abriera, Enter enviaría tu borrador.")
        enter.set_active(self.cfg.enter_confirms)
        enter.connect("notify::active", lambda r, _p: self._set("enter_confirms", r.get_active()))
        knob.add(enter)
        wait = Adw.SpinRow.new_with_range(100, 2000, 50)
        wait.set_title("Espera a que se abra un menú (ms)")
        wait.set_value(self.cfg.menu_wait_ms)
        wait.connect("notify::value", lambda r, _p: self._set("menu_wait_ms", int(r.get_value())))
        knob.add(wait)
        page.add(knob)
        page.add(self._knob_tuning_group())

        status = Adw.PreferencesGroup(title="Estado")
        self.status_rows = {}
        for key, title in (("service", "Servicio"), ("pad", "Miniteclado"), ("shell", "Extensión de GNOME")):
            row = Adw.ActionRow(title=title)
            self.status_rows[key] = row
            status.add(row)
        restart = Gtk.Button(label="Reiniciar", valign=Gtk.Align.CENTER)
        restart.connect("clicked", lambda *_: self._systemctl("restart"))
        self.status_rows["service"].add_suffix(restart)
        path_row = Adw.ActionRow(title="Archivo de configuración", subtitle=esc(config.config_path()))
        path_row.set_subtitle_selectable(True)
        status.add(path_row)
        page.add(status)

        hardware = Adw.PreferencesGroup(
            title="Teclado (hardware)",
            description="El teclado guarda qué tecla envía cada botón. El mapeo estándar del proyecto "
                        "(F13–F20 e Insert) se graba con: bash hardware/program-linux.sh")
        standard = Adw.ActionRow(
            title="Usar los códigos estándar",
            subtitle="Asigna F13–F20 e Insert como en hardware/keymap.yaml (no graba nada en el teclado)")
        reset = Gtk.Button(label="Aplicar", valign=Gtk.Align.CENTER)
        reset.connect("clicked", lambda *_: self._standard_codes())
        standard.add_suffix(reset)
        hardware.add(standard)
        page.add(hardware)

        self.settings_holder.set_child(page)
        self._update_status_rows()

    def _knob_tuning_group(self):
        group = Adw.PreferencesGroup(
            title="Sensibilidad de la perilla",
            description="Cómo se convierten los clics de la perilla en pasos del menú de esfuerzo. "
                        "El teclado no envía más de un clic cada ~56 ms: si giras más rápido, se "
                        "salta clics. «Compensar giros rápidos» los recupera haciendo que cada "
                        "clic rápido cuente por varios pasos.")
        clicks = Adw.SpinRow.new_with_range(1, 10, 1)
        clicks.set_title("Clics por paso")
        clicks.set_subtitle("Más clics = la perilla es menos sensible")
        clicks.set_value(self.cfg.clicks_per_step)
        clicks.connect("notify::value", lambda r, _p: self._set("clicks_per_step", int(r.get_value())))
        group.add(clicks)

        fast = Adw.SwitchRow(title="Compensar giros rápidos",
                             subtitle="Cada clic rápido cuenta por varios pasos")
        fast.set_active(self.cfg.fast_ms > 0)
        threshold = Adw.SpinRow.new_with_range(40, 500, 10)
        threshold.set_title("Un clic es rápido si llega antes de (ms)")
        threshold.set_subtitle("Girando despacio, tus clics llegan cada 130–400 ms; 100 ms es un buen punto de partida")
        threshold.set_value(self.cfg.fast_ms or 100)
        steps = Adw.SpinRow.new_with_range(2, 5, 1)
        steps.set_title("Pasos por clic rápido")
        steps.set_value(self.cfg.fast_steps)
        for row in (threshold, steps):
            row.set_sensitive(self.cfg.fast_ms > 0)

        def on_fast(row, _p):
            on = row.get_active()
            threshold.set_sensitive(on)
            steps.set_sensitive(on)
            self._set("fast_ms", int(threshold.get_value()) if on else 0)
        fast.connect("notify::active", on_fast)
        threshold.connect("notify::value", lambda r, _p: fast.get_active() and self._set("fast_ms", int(r.get_value())))
        steps.connect("notify::value", lambda r, _p: self._set("fast_steps", int(r.get_value())))
        for row in (fast, threshold, steps):
            group.add(row)
        return group

    def _accel_setting(self, key, title):
        row = Adw.EntryRow(title=title, text=getattr(self.cfg, key))

        def on_changed(r):
            text = r.get_text().strip()
            if self._valid_accel(text):
                r.remove_css_class("error")
                self._set(key, text)
            else:
                r.add_css_class("error")
        row.connect("changed", on_changed)
        return row

    def _set(self, key, value):
        if getattr(self.cfg, key) != value:
            setattr(self.cfg, key, value)
            self.changed()

    def _standard_codes(self):
        for name in config.CONTROLS:
            self.cfg.controls[name].code = config.DEFAULT_CONTROLS[name]["code"]
        self.changed(refresh_editor=True)
        self.toast("Códigos estándar asignados. Guarda para aplicarlos.")

    def _check_active_window(self, seconds, ids_row):
        if seconds > 0:
            self.active_row.set_subtitle(f"Cambia a Claude… {seconds}")
            GLib.timeout_add_seconds(1, lambda: self._check_active_window(seconds - 1, ids_row) and False)
            return
        try:
            self.shell = self.shell or GnomeShell()
            focus = self.shell.get_focus()
        except ShellError as e:
            self.active_row.set_subtitle(esc(f"No se pudo leer: {e}. ¿Está activa la extensión de GNOME?"))
            return
        if focus is None:
            self.active_row.set_subtitle("No hay ninguna ventana activa.")
            return
        ident = focus.app_id or focus.wm_class
        ok = matches(focus, self.cfg.app_ids)
        self.active_row.set_subtitle(esc(
            f"{'✓ Es una app objetivo' if ok else '✗ No es una app objetivo'} — «{focus.title}» · "
            f"app: {focus.app_id or '—'} · clase: {focus.wm_class or '—'}"))
        if not ok and ident:
            add = Gtk.Button(label=f"Añadir «{ident}»", valign=Gtk.Align.CENTER)

            def on_add(button):
                self.cfg.app_ids.append(ident)
                ids_row.set_text(", ".join(self.cfg.app_ids))
                self.active_row.remove(button)
            add.connect("clicked", on_add)
            self.active_row.add_suffix(add)

    # ------------------------------------------------------------------ daemon
    def _connect_daemon(self):
        Gio.bus_watch_name(Gio.BusType.SESSION, DAEMON_BUS, Gio.BusNameWatcherFlags.NONE,
                           self._on_daemon_appeared, self._on_daemon_vanished)

    def _on_daemon_appeared(self, conn, name, owner):
        Gio.DBusProxy.new(conn, Gio.DBusProxyFlags.DO_NOT_LOAD_PROPERTIES, None, DAEMON_BUS,
                          DAEMON_PATH, DAEMON_IFACE, None, self._on_proxy)

    def _on_proxy(self, _source, result):
        try:
            self.daemon = Gio.DBusProxy.new_finish(result)
        except GLib.Error as e:
            self.toast(f"No se pudo conectar con el servicio: {e.message}")
            return
        self.daemon.connect("g-signal", self._on_daemon_signal)
        self._refresh_status()
        self.rebuild_editor()

    def _on_daemon_vanished(self, *_):
        self.daemon = None
        self.detecting = None
        self.status = {}
        self._update_status()
        self.rebuild_editor()

    def _on_daemon_signal(self, _proxy, _sender, signal, params):
        if signal == "StatusChanged":
            self._refresh_status()
        elif signal == "Pressed":
            control, code = params.unpack()
            self._on_pressed(control, code)

    def _on_pressed(self, control, code):
        if self.detecting:
            target = self.detecting
            self.detecting = None
            previous = self.cfg.control_for_code(code)
            if previous and previous.name != target:
                previous.code = ""
                self.toast(f"{config.code_label(code)} estaba en «{config.CONTROL_NAMES[previous.name]}»; "
                           "esa tecla queda sin asignar.")
            self.cfg.controls[target].code = code
            self.changed(refresh_editor=True)
            self.pad.flash(target)
            self.live.set_text(f"{config.code_label(code)} → {config.CONTROL_NAMES[target]}")
            return
        self.pad.flash(control)
        where = config.CONTROL_NAMES.get(control, "sin asignar")
        self.live.set_text(f"{config.code_label(code)} ({code}) → {where}")

    def _refresh_status(self):
        if not self.daemon:
            return
        self.daemon.call("GetStatus", None, Gio.DBusCallFlags.NONE, 2000, None, self._on_status)

    def _on_status(self, proxy, result):
        try:
            self.status = proxy.call_finish(result).unpack()[0]
        except GLib.Error as e:
            self.status = {"error": e.message}
        self._update_status()

    def _update_status(self):
        s = self.status
        if not self.daemon:
            self._banner("El servicio no está en marcha: las teclas no hacen nada.", "Iniciar", "start")
        elif s.get("permission_denied"):
            self._banner("Sin permiso para leer el miniteclado. Instala la regla udev con "
                         "«bash install-linux.sh» y reconecta el teclado.", None, None)
        elif s and not s.get("shell"):
            self._banner("Falta la extensión de GNOME. Si acabas de instalarla, cierra sesión y "
                         "vuelve a entrar.", "Activar", "enable-extension")
        elif s and not s.get("pad"):
            self._banner("Miniteclado no conectado. Conéctalo por USB-C.", None, None)
        else:
            self.banner.set_revealed(False)
        self._update_status_rows()

    def _update_status_rows(self):
        rows = getattr(self, "status_rows", None)
        if not rows:
            return
        s = self.status
        rows["service"].set_subtitle(
            f"En marcha (versión {s.get('version', '?')})" if self.daemon else "Detenido")
        if not self.daemon:
            rows["pad"].set_subtitle("—")
            rows["shell"].set_subtitle("—")
            return
        if s.get("pad"):
            exclusive = "" if s.get("grabbed", True) else " (sin exclusividad: otro programa lo usa)"
            rows["pad"].set_subtitle(f"Conectado: {len(s.get('devices', []))} interfaces{exclusive}")
        elif s.get("permission_denied"):
            rows["pad"].set_subtitle("Sin permiso de lectura (falta la regla udev)")
        else:
            rows["pad"].set_subtitle("No conectado")
        rows["shell"].set_subtitle("Activa" if s.get("shell") else esc(f"No disponible ({s.get('shell_error', '')})"))

    def _banner(self, text, button, action):
        self.banner.set_title(text)
        self.banner.set_button_label(button)
        self._banner_action = action
        self.banner.set_revealed(True)

    def _on_banner_button(self, *_):
        action = getattr(self, "_banner_action", None)
        if action == "start":
            self._systemctl("start")
        elif action == "enable-extension":
            self._run(["gnome-extensions", "enable", EXTENSION_UUID], "Extensión activada")

    def _systemctl(self, verb):
        self._run(["systemctl", "--user", verb, UNIT], "Servicio " + ("iniciado" if verb == "start" else "reiniciado"))

    def _run(self, argv, ok_text):
        try:
            proc = Gio.Subprocess.new(argv, Gio.SubprocessFlags.STDERR_PIPE)
        except GLib.Error as e:
            self.toast(e.message)
            return

        def done(p, result):
            try:
                _ok, _out, err = p.communicate_utf8_finish(result)
            except GLib.Error as e:
                self.toast(e.message)
                return
            self.toast(ok_text if p.get_successful() else (err or "Falló").strip().splitlines()[-1])
        proc.communicate_utf8_async(None, None, done)

    # ------------------------------------------------------------------ save / close
    def save(self):
        try:
            config.save(self.cfg)
        except OSError as e:
            self.toast(f"No se pudo guardar: {e}")
            return False
        self.dirty = False
        self.save_button.set_sensitive(False)
        if self.daemon:
            self.daemon.call("Reload", None, Gio.DBusCallFlags.NONE, 2000, None, None)
            self.toast("Guardado y aplicado")
        else:
            self.toast("Guardado. Inicia el servicio para usarlo.")
        return True

    def _revert(self, *_):
        self.cfg = config.load()
        self.dirty = False
        self.save_button.set_sensitive(False)
        self.rebuild()

    def _defaults(self, *_):
        self.cfg = config.load("/nonexistent/ai-controller-pro.ini")
        self.changed()
        self.rebuild()
        self.toast("Valores predeterminados cargados. Guarda para aplicarlos.")

    def _about(self, *_):
        about = Adw.AboutDialog(
            application_name="AI Controller Pro", version=VERSION, application_icon=APP_ID,
            comments="Configura el miniteclado de 6 teclas y perilla para Claude Desktop.",
            website="https://github.com/Rocha134/Customized-Mini-Keyboard",
            license_type=Gtk.License.MIT_X11)
        about.present(self)

    def _on_close_request(self, *_):
        if not self.dirty:
            return False
        dialog = Adw.AlertDialog(heading="¿Guardar los cambios?",
                                 body="Si no los guardas, el miniteclado seguirá como antes.")
        dialog.add_response("discard", "Descartar")
        dialog.add_response("cancel", "Cancelar")
        dialog.add_response("save", "Guardar")
        dialog.set_response_appearance("discard", Adw.ResponseAppearance.DESTRUCTIVE)
        dialog.set_response_appearance("save", Adw.ResponseAppearance.SUGGESTED)
        dialog.set_default_response("save")
        dialog.set_close_response("cancel")

        def on_response(_d, response):
            if response == "discard" or (response == "save" and self.save()):
                self.dirty = False
                self.close()
        dialog.connect("response", on_response)
        dialog.present(self)
        return True


class App(Adw.Application):
    def __init__(self):
        super().__init__(application_id=APP_ID, flags=Gio.ApplicationFlags.DEFAULT_FLAGS)

    def do_startup(self):
        Adw.Application.do_startup(self)
        provider = Gtk.CssProvider()
        provider.load_from_string(CSS)
        Gtk.StyleContext.add_provider_for_display(
            Gdk.Display.get_default(), provider, Gtk.STYLE_PROVIDER_PRIORITY_APPLICATION)

    def do_activate(self):
        window = self.get_active_window() or Window(self)
        window.present()


def main():
    return App().run(sys.argv)


if __name__ == "__main__":
    sys.exit(main())
