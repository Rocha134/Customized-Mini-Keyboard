#!/usr/bin/env bash
# AI Controller Pro — macOS installer (Codex + Hammerspoon). Idempotent, no sudo.
set -euo pipefail

HERE="$(cd "$(dirname "$0")" && pwd)"
HS_DIR="$HOME/.hammerspoon"
INIT="$HS_DIR/init.lua"
BEGIN="-- >>> ai-controller-pro >>>"
END="-- <<< ai-controller-pro <<<"

say() { printf '\033[1m==>\033[0m %s\n' "$*"; }
# Non-interactive use (e.g. by an AI agent): AICP_INSTALL_HS=yes|no, AICP_AUTOSTART=yes|no
ask() {
  local var="$2"
  if [[ -n "${!var:-}" ]]; then [[ "${!var}" =~ ^(yes|y|s|si|1|true)$ ]]; return; fi
  read -r -p "$1 [s/N] " a; [[ "$a" =~ ^[sSyY]$ ]]
}

# 1. Hammerspoon
# AICP_TEST=1 skips app checks/launch (used by tests/test-install-macos.sh).
if [[ -z "${AICP_TEST:-}" && ! -d "/Applications/Hammerspoon.app" && ! -d "$HOME/Applications/Hammerspoon.app" ]]; then
  say "Hammerspoon no está instalado (es gratis y open source: https://www.hammerspoon.org)."
  if command -v brew >/dev/null && ask "¿Instalarlo ahora con Homebrew?" AICP_INSTALL_HS; then
    brew install --cask hammerspoon
  else
    echo "Descárgalo de https://github.com/Hammerspoon/hammerspoon/releases/latest,"
    echo "muévelo a Aplicaciones y vuelve a ejecutar este instalador."
    exit 1
  fi
fi
say "Hammerspoon OK"

# 2. Module (always refreshed) + user config (never overwritten)
mkdir -p "$HS_DIR"
rm -rf "$HS_DIR/ai_controller"
cp -R "$HERE/macos/ai_controller" "$HS_DIR/ai_controller"
# AICP_PRESET=claude-desktop uses macos/presets/claude-desktop.lua (Claude on Mac) instead of Codex.
SRC_CFG="$HERE/macos/ai_controller/defaults.lua"
if [[ -n "${AICP_PRESET:-}" ]]; then
  SRC_CFG="$HERE/macos/presets/${AICP_PRESET}.lua"
  [[ -f "$SRC_CFG" ]] || { echo "Preset desconocido: $AICP_PRESET"; exit 1; }
fi
CFG_FILE="$HS_DIR/ai_controller_config.lua"
if [[ ! -f "$CFG_FILE" ]]; then
  cp "$SRC_CFG" "$CFG_FILE"
  say "Configuración creada: $CFG_FILE"
elif [[ -n "${AICP_PRESET:-}" ]] && ! cmp -s "$SRC_CFG" "$CFG_FILE"; then
  # Asked for a preset explicitly (e.g. switching Codex -> Claude): keep a backup, then apply it.
  BAK="$CFG_FILE.bak-$(date +%Y%m%d%H%M%S)"
  cp "$CFG_FILE" "$BAK"
  cp "$SRC_CFG" "$CFG_FILE"
  say "Preset '$AICP_PRESET' aplicado. Configuración anterior guardada en: $BAK"
else
  say "Configuración existente conservada: $CFG_FILE"
fi

# 3. Hook into init.lua without touching the rest of the file
AUTOSTART="false"
if ask "¿Abrir Hammerspoon automáticamente al iniciar sesión?" AICP_AUTOSTART; then AUTOSTART="true"; fi
touch "$INIT"
if grep -qF -- "$BEGIN" "$INIT"; then
  cp "$INIT" "$INIT.bak-aicontroller"
  # Remove the previous block (re-install = replace, never duplicate).
  awk -v b="$BEGIN" -v e="$END" '$0==b{skip=1} !skip{print} $0==e{skip=0}' "$INIT.bak-aicontroller" > "$INIT"
elif [[ -s "$INIT" ]]; then
  cp "$INIT" "$INIT.bak-aicontroller"
  say "Copia de seguridad: $INIT.bak-aicontroller"
fi
{
  echo "$BEGIN"
  echo "hs.autoLaunch($AUTOSTART)"
  echo 'require("hs.ipc")  -- local-only: lets the \`hs\` CLI run diagnostics'
  echo 'aiController = require("ai_controller")'
  echo "$END"
} >> "$INIT"
say "Módulo enlazado en $INIT"

# 4. Start / reload Hammerspoon
[[ -n "${AICP_TEST:-}" ]] && exit 0
osascript -e 'quit app "Hammerspoon"' >/dev/null 2>&1 || true
sleep 1
open -a Hammerspoon

cat <<'EOF'

PERMISO NECESARIO (solo la primera vez):
  Ajustes del Sistema > Privacidad y seguridad > Accesibilidad > activa "Hammerspoon".
  Sin ese permiso las teclas no pueden manejar Codex.
  Después: icono del martillo en la barra de menús > Reload Config.

Prueba: abre Codex, gira la perilla y mira el aviso en pantalla.
Diagnóstico: con Codex delante pulsa Cmd+Alt+Ctrl+D.
EOF
open "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility" || true
