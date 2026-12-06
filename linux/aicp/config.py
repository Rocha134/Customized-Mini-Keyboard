"""Configuration file (INI) shared by the listener and the configuration app.

Location: $XDG_CONFIG_HOME/ai-controller-pro/config.ini (normally ~/.config/...).
Every physical control of the pad (6 keys and the knob's three movements) has a
section with the key code the pad sends for it and the action it triggers.
"""
import configparser
import os
import re
from dataclasses import dataclass, field

from . import keycodes

REVIEW_PROMPT = (
    "Review the relevant code and current changes. Identify correctness, security, "
    "performance and maintainability issues. Prioritize actionable findings by severity, "
    "cite the affected files and lines when available, and suggest fixes. Do not modify "
    "files until I explicitly request it."
)

# Physical controls, as the pad sits in front of you with the knob on top
# (3 rows x 2 columns of keys): key1 = top left ... key6 = bottom right.
KEYS = ["key1", "key2", "key3", "key4", "key5", "key6"]
KNOB = ["knob_ccw", "knob_press", "knob_cw"]
CONTROLS = KEYS + KNOB

CONTROL_NAMES = {
    "key1": "Tecla 1 (arriba, izquierda)",
    "key2": "Tecla 2 (arriba, derecha)",
    "key3": "Tecla 3 (centro, izquierda)",
    "key4": "Tecla 4 (centro, derecha)",
    "key5": "Tecla 5 (abajo, izquierda)",
    "key6": "Tecla 6 (abajo, derecha)",
    "knob_ccw": "Perilla: girar a la izquierda",
    "knob_press": "Perilla: pulsar",
    "knob_cw": "Perilla: girar a la derecha",
}

ACTIONS = {
    "model": "Cambiar de modelo",
    "new_chat": "Nueva conversación",
    "stop": "Detener respuesta",
    "text": "Pegar texto",
    "shortcut": "Atajo de teclado",
    "effort_down": "Esfuerzo: bajar",
    "effort_up": "Esfuerzo: subir",
    "effort_apply": "Esfuerzo: aplicar",
    "none": "Nada",
}
KNOB_ACTIONS = {"effort_down", "effort_up", "effort_apply"}

# Codes for the knob when the pad reports it as a mouse wheel (factory keymaps).
WHEEL_CODES = ["WHEEL_UP", "WHEEL_DOWN"]

# Default codes follow hardware/keymap.yaml (F13-F20, Insert), so each physical key
# does the same thing as on macOS and Windows. Positions assume the pad is held with
# the knob on top, i.e. the keymap's layout (knob on the right) turned 90 degrees
# to the left. If a key lights up in the wrong place in the configuration app, use
# "Detectar" there to fix the code.
DEFAULT_CONTROLS = {
    "key1": {"code": "KEY_F15", "action": "model", "label": "POWER", "position": "1"},
    "key2": {"code": "KEY_F18", "action": "text", "label": "REVIEW", "text": REVIEW_PROMPT},
    "key3": {"code": "KEY_F14", "action": "model", "label": "BALANCED", "position": "2"},
    "key4": {"code": "KEY_F17", "action": "stop", "label": "STOP"},
    "key5": {"code": "KEY_F13", "action": "model", "label": "FAST", "position": "3"},
    "key6": {"code": "KEY_F16", "action": "new_chat", "label": "NEW CHAT"},
    "knob_ccw": {"code": "KEY_F19", "action": "effort_down", "label": "−"},
    "knob_press": {"code": "KEY_INSERT", "action": "effort_apply", "label": "OK"},
    "knob_cw": {"code": "KEY_F20", "action": "effort_up", "label": "+"},
}

HEADER = """\
; AI Controller Pro — Linux (GNOME) / Claude Desktop configuration.
; Edit it with the configuration app ("AI Controller Pro" in the app grid), or by hand
; and then apply it with:  systemctl --user restart ai-controller-pro
; Key combos use GTK accelerator syntax: <Control>, <Shift>, <Alt>, <Super> + key name.

"""


@dataclass
class Control:
    name: str
    code: str
    action: str
    label: str = ""
    position: int = 1
    text: str = ""
    keys: str = ""


@dataclass
class Config:
    app_ids: list = field(default_factory=lambda: ["com.anthropic.Claude", "claude-desktop"])
    new_chat: str = "<Control>n"
    stop: str = "Escape"
    model_menu: str = "<Control><Shift>i"
    effort_menu: str = "<Control><Shift>e"
    cw_key: str = "Down"
    ccw_key: str = "Up"
    knob_timeout: float = 4.0
    enter_confirms: bool = False
    menu_wait_ms: int = 350
    clicks_per_step: int = 1     # knob clicks needed to move the effort menu one step
    fast_ms: int = 0             # clicks closer than this count as fast (0 = off)
    fast_steps: int = 2          # steps per click while spinning fast
    controls: dict = field(default_factory=dict)
    warnings: list = field(default_factory=list)

    def control_for_code(self, code):
        if not code:
            return None
        for name in CONTROLS:
            c = self.controls.get(name)
            if c and c.code == code:
                return c
        return None


def code_label(code):
    """'KEY_F13' -> 'F13', 'WHEEL_UP' -> 'Rueda ↑', '' -> 'sin asignar'."""
    if not code:
        return "sin asignar"
    if code == "WHEEL_UP":
        return "Rueda ↑"
    if code == "WHEEL_DOWN":
        return "Rueda ↓"
    name = code.split("_", 1)[1] if "_" in code else code
    return name if len(name) <= 3 else name.capitalize()


def config_path():
    base = os.environ.get("XDG_CONFIG_HOME") or os.path.join(os.path.expanduser("~"), ".config")
    return os.path.join(base, "ai-controller-pro", "config.ini")


def _parser():
    p = configparser.ConfigParser(interpolation=None)
    p.optionxform = str
    return p


def known_code(code):
    return code in keycodes.NAMES or code in WHEEL_CODES


def load(path=None):
    """Returns a Config. Missing file or keys fall back to the defaults."""
    path = path or config_path()
    p = _parser()
    if os.path.exists(path):
        with open(path, encoding="utf-8") as f:
            p.read_file(f)
    cfg = Config()

    def get(section, key, default):
        return p.get(section, key, fallback=default).strip()

    ids = get("app", "ids", ", ".join(cfg.app_ids))
    cfg.app_ids = [i.strip() for i in ids.split(",") if i.strip()]
    for key in ("new_chat", "stop", "model_menu", "effort_menu"):
        setattr(cfg, key, get("shortcuts", key, getattr(cfg, key)))
    cfg.cw_key = get("knob", "cw_key", cfg.cw_key)
    cfg.ccw_key = get("knob", "ccw_key", cfg.ccw_key)
    cfg.knob_timeout = _number(get("knob", "timeout", "4"), 4.0, cfg, "knob.timeout")
    cfg.enter_confirms = get("knob", "enter_confirms", "0") in ("1", "true", "yes")
    cfg.menu_wait_ms = int(_number(get("knob", "menu_wait", "350"), 350, cfg, "knob.menu_wait"))
    cfg.clicks_per_step = min(10, max(1, int(_number(get("knob", "clicks_per_step", "1"), 1, cfg, "knob.clicks_per_step"))))
    cfg.fast_ms = min(1000, max(0, int(_number(get("knob", "fast_ms", "0"), 0, cfg, "knob.fast_ms"))))
    cfg.fast_steps = min(5, max(1, int(_number(get("knob", "fast_steps", "2"), 2, cfg, "knob.fast_steps"))))

    for name in CONTROLS:
        d = DEFAULT_CONTROLS[name]
        c = Control(
            name=name,
            code=get(name, "code", d["code"]),
            action=get(name, "action", d["action"]),
            label=get(name, "label", d.get("label", "")),
            position=int(_number(get(name, "position", d.get("position", "1")), 1, cfg, name + ".position")),
            text=p.get(name, "text", fallback=d.get("text", "")).strip(),
            keys=get(name, "keys", d.get("keys", "")),
        )
        if c.action not in ACTIONS:
            cfg.warnings.append(f"{name}: acción desconocida '{c.action}', se ignora")
            c.action = "none"
        if c.code and not known_code(c.code):  # empty = not assigned
            cfg.warnings.append(f"{name}: código de tecla desconocido '{c.code}'")
        cfg.controls[name] = c
    return cfg


def _number(value, default, cfg, where):
    try:
        return float(value)
    except ValueError:
        cfg.warnings.append(f"{where}: '{value}' no es un número, uso {default}")
        return default


def save(cfg, path=None):
    """Writes cfg atomically (the previous file is replaced as a whole)."""
    path = path or config_path()
    p = _parser()
    p["app"] = {"ids": ", ".join(cfg.app_ids)}
    p["shortcuts"] = {
        "new_chat": cfg.new_chat, "stop": cfg.stop,
        "model_menu": cfg.model_menu, "effort_menu": cfg.effort_menu,
    }
    p["knob"] = {
        "cw_key": cfg.cw_key, "ccw_key": cfg.ccw_key,
        "timeout": _fmt(cfg.knob_timeout), "enter_confirms": "1" if cfg.enter_confirms else "0",
        "menu_wait": str(cfg.menu_wait_ms),
        "clicks_per_step": str(cfg.clicks_per_step),
        "fast_ms": str(cfg.fast_ms), "fast_steps": str(cfg.fast_steps),
    }
    for name in CONTROLS:
        c = cfg.controls[name]
        section = {"code": c.code, "action": c.action, "label": c.label}
        if c.action == "model":
            section["position"] = str(c.position)
        if c.action == "text":
            section["text"] = c.text
        if c.action == "shortcut":
            section["keys"] = c.keys
        p[name] = section
    os.makedirs(os.path.dirname(path), exist_ok=True)
    tmp = path + ".tmp"
    with open(tmp, "w", encoding="utf-8") as f:
        f.write(HEADER)
        p.write(f)
    os.replace(tmp, path)


def _fmt(x):
    return str(int(x)) if float(x).is_integer() else str(x)


_ACCEL = re.compile(r"^((?:<[A-Za-z]+>)*)([A-Za-z0-9_]+)$")
MODIFIERS = {"control": "Control", "ctrl": "Control", "primary": "Control", "shift": "Shift",
             "alt": "Alt", "mod1": "Alt", "super": "Super"}


def parse_accel(accel):
    """'<Control><Shift>i' -> (['Control', 'Shift'], 'i'). Raises ValueError."""
    m = _ACCEL.match((accel or "").strip())
    if not m:
        raise ValueError(f"atajo no válido: '{accel}'")
    mods = []
    for mod in re.findall(r"<([A-Za-z]+)>", m.group(1)):
        canonical = MODIFIERS.get(mod.lower())
        if not canonical:
            raise ValueError(f"modificador desconocido: <{mod}>")
        mods.append(canonical)
    return mods, m.group(2)
