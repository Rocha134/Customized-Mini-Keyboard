#!/usr/bin/env bash
# Removes only AI Controller Pro files. Hammerspoon itself is kept.
set -euo pipefail
HS_DIR="$HOME/.hammerspoon"
INIT="$HS_DIR/init.lua"
BEGIN="-- >>> ai-controller-pro >>>"
END="-- <<< ai-controller-pro <<<"

if [[ -f "$INIT" ]] && grep -qF -- "$BEGIN" "$INIT"; then
  cp "$INIT" "$INIT.bak-aicontroller-uninstall"
  awk -v b="$BEGIN" -v e="$END" '$0==b{skip=1} !skip{print} $0==e{skip=0}' "$INIT.bak-aicontroller-uninstall" > "$INIT"
  echo "Bloque eliminado de $INIT (copia: $INIT.bak-aicontroller-uninstall)"
fi
rm -rf "$HS_DIR/ai_controller"
a="${AICP_REMOVE_CONFIG:-}"
[[ -z "$a" ]] && read -r -p "¿Borrar también tu configuración ai_controller_config.lua? [s/N] " a
if [[ "$a" =~ ^([sSyY]|yes)$ ]]; then rm -f "$HS_DIR/ai_controller_config.lua"; fi
if [[ -z "${AICP_TEST:-}" ]] && pgrep -xq Hammerspoon; then osascript -e 'quit app "Hammerspoon"'; sleep 1; open -a Hammerspoon; fi
echo "Listo. Hammerspoon sigue instalado; bórralo de Aplicaciones si ya no lo usas."
