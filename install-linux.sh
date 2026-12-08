#!/usr/bin/env bash
# AI Controller Pro — Linux installer (GNOME + Claude Desktop). Idempotent, per user.
# Only the udev rule needs sudo (it lets your user read the macropad); the rest goes
# under your home folder.
# Non-interactive use (e.g. by an AI agent): AICP_UDEV=yes|no  AICP_AUTOSTART=yes|no
set -euo pipefail

HERE="$(cd "$(dirname "$0")" && pwd)"
DATA="${XDG_DATA_HOME:-$HOME/.local/share}"
CONF="${XDG_CONFIG_HOME:-$HOME/.config}"
APP_DIR="$DATA/ai-controller-pro"
UUID="ai-controller-pro@rocha134.github.io"
EXT_DIR="$DATA/gnome-shell/extensions/$UUID"
UNIT="ai-controller-pro.service"
UNIT_FILE="$CONF/systemd/user/$UNIT"
APP_ID="io.github.rocha134.AIControllerPro.Config"
DESKTOP_FILE="$DATA/applications/$APP_ID.desktop"
ICON_FILE="$DATA/icons/hicolor/scalable/apps/$APP_ID.svg"
RULE_SRC="$HERE/linux/70-ai-controller-pro.rules"
RULE="${AICP_RULE_PATH:-/etc/udev/rules.d/70-ai-controller-pro.rules}"

say() { printf '\033[1m==>\033[0m %s\n' "$*"; }
ask() {
  local var="$2"
  if [[ -n "${!var:-}" ]]; then [[ "${!var}" =~ ^(yes|y|s|si|1|true)$ ]]; return; fi
  read -r -p "$1 [s/N] " a; [[ "$a" =~ ^[sSyY]$ ]]
}
# AICP_TEST=1 skips sudo, systemctl and gnome-extensions (tests/test-install-linux.sh).
testing() { [[ -n "${AICP_TEST:-}" ]]; }

# 1. Requirements
PY="$(command -v python3 || true)"
if [[ -z "$PY" ]] || ! "$PY" -c 'import gi; gi.require_version("Gio", "2.0")' 2>/dev/null; then
  echo "Falta Python 3 con PyGObject. En Ubuntu/Debian: sudo apt install python3-gi"
  exit 1
fi
if ! "$PY" -c 'import gi; gi.require_version("Gtk", "4.0"); gi.require_version("Adw", "1")' 2>/dev/null; then
  say "Aviso: falta GTK 4 o libadwaita para la app de configuración."
  echo "    En Ubuntu/Debian: sudo apt install gir1.2-gtk-4.0 gir1.2-adw-1"
fi
if ! testing && ! command -v gnome-shell >/dev/null; then
  say "Aviso: no encuentro GNOME Shell. Este listener solo funciona en GNOME (Wayland)."
fi

# 2. Program files (always refreshed) and config (never overwritten)
mkdir -p "$APP_DIR" "$CONF/ai-controller-pro"
rm -rf "$APP_DIR/aicp"
cp -R "$HERE/linux/aicp" "$APP_DIR/aicp"
find "$APP_DIR/aicp" -name '__pycache__' -prune -exec rm -rf {} +
cp "$HERE/linux/aicp-service.py" "$HERE/linux/aicp-config.py" "$APP_DIR/"
CFG="$CONF/ai-controller-pro/config.ini"
if [[ ! -f "$CFG" ]]; then
  XDG_CONFIG_HOME="$CONF" "$PY" -c "import sys; sys.path.insert(0, '$APP_DIR')
from aicp import config; config.save(config.load())"
  say "Configuración creada: $CFG"
else
  say "Configuración existente conservada: $CFG"
fi

# 3. GNOME Shell extension (sees the focused window and types Claude's shortcuts)
rm -rf "$EXT_DIR"
mkdir -p "$(dirname "$EXT_DIR")"
cp -R "$HERE/linux/gnome-extension/$UUID" "$EXT_DIR"
say "Extensión de GNOME copiada: $EXT_DIR"
NEED_RELOGIN=0
if ! testing; then
  if gnome-extensions enable "$UUID" 2>/dev/null; then
    say "Extensión activada"
  else
    # GNOME on Wayland only discovers new extensions at login: enable it for then.
    current="$(gsettings get org.gnome.shell enabled-extensions)"
    if [[ "$current" != *"'$UUID'"* ]]; then
      if [[ "$current" == "@as []" || "$current" == "[]" ]]; then new="['$UUID']"
      else new="${current%]}, '$UUID']"; fi
      gsettings set org.gnome.shell enabled-extensions "$new"
    fi
    NEED_RELOGIN=1
    say "Extensión activada para el próximo inicio de sesión"
  fi
fi

# 4. Configuration app in the app grid
mkdir -p "$(dirname "$DESKTOP_FILE")" "$(dirname "$ICON_FILE")"
cp "$HERE/linux/$APP_ID.svg" "$ICON_FILE"
cat > "$DESKTOP_FILE" <<EOF
[Desktop Entry]
Type=Application
Name=AI Controller Pro
Comment=Configura el miniteclado de 6 teclas y perilla para Claude
Exec=$PY "$APP_DIR/aicp-config.py"
Icon=$APP_ID
Terminal=false
Categories=Settings;HardwareSettings;
Keywords=macropad;keyboard;knob;claude;teclado;perilla;
StartupNotify=true
StartupWMClass=$APP_ID
EOF
say "App de configuración: «AI Controller Pro» en la lista de aplicaciones"

# 5. udev rule: lets your user read the pad (needs sudo, once)
if [[ -f "$RULE" ]] && cmp -s "$RULE_SRC" "$RULE"; then
  say "Regla udev ya instalada: $RULE"
elif ask "¿Instalar la regla udev para leer el miniteclado? (pide tu contraseña de sudo)" AICP_UDEV; then
  if testing; then
    cp "$RULE_SRC" "$RULE"
  else
    sudo install -m 0644 "$RULE_SRC" "$RULE"
    sudo udevadm control --reload-rules
    sudo udevadm trigger --action=change --subsystem-match=input --subsystem-match=usb
  fi
  say "Regla udev instalada: $RULE (si el teclado no responde, desconéctalo y vuelve a conectarlo)"
else
  say "Regla udev NO instalada: sin ella el listener no puede leer el teclado."
  echo "    Instálala luego con:  sudo install -m 0644 \"$RULE_SRC\" \"$RULE\""
fi

# 6. Listener as a systemd user service
mkdir -p "$(dirname "$UNIT_FILE")"
cat > "$UNIT_FILE" <<EOF
[Unit]
Description=AI Controller Pro (macropad listener for Claude Desktop)
PartOf=graphical-session.target
After=graphical-session.target

[Service]
ExecStart=$PY $APP_DIR/aicp-service.py
Restart=on-failure
RestartSec=3

[Install]
WantedBy=graphical-session.target
EOF
AUTOSTART=0
ask "¿Arrancar AI Controller Pro automáticamente al iniciar sesión?" AICP_AUTOSTART && AUTOSTART=1
if ! testing; then
  systemctl --user daemon-reload
  if [[ $AUTOSTART == 1 ]]; then systemctl --user enable "$UNIT" >/dev/null 2>&1; say "Inicio automático activado"
  else systemctl --user disable "$UNIT" >/dev/null 2>&1 || true; fi
  systemctl --user restart "$UNIT"
  say "Listener en marcha (systemctl --user status $UNIT)"
fi

cat <<EOF

Siguientes pasos:
EOF
[[ $NEED_RELOGIN == 1 ]] && echo "  1. Cierra sesión y vuelve a entrar: GNOME carga la extensión nueva al iniciar sesión."
cat <<EOF
  - Abre «AI Controller Pro» (lista de aplicaciones) para ver el estado y elegir qué hace cada tecla.
  - Prueba: con Claude Desktop delante, pulsa NEW CHAT y gira la perilla.
  - Registro del listener:  journalctl --user -u $UNIT -f
EOF
