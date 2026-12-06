#!/usr/bin/env bash
# Removes only AI Controller Pro from this user. Non-interactive use:
#   AICP_REMOVE_CONFIG=yes|no  AICP_UDEV=yes|no  (remove the udev rule; needs sudo)
set -euo pipefail
DATA="${XDG_DATA_HOME:-$HOME/.local/share}"
CONF="${XDG_CONFIG_HOME:-$HOME/.config}"
UUID="ai-controller-pro@rocha134.github.io"
UNIT="ai-controller-pro.service"
APP_ID="io.github.rocha134.AIControllerPro.Config"
RULE="${AICP_RULE_PATH:-/etc/udev/rules.d/70-ai-controller-pro.rules}"
testing() { [[ -n "${AICP_TEST:-}" ]]; }
ask() {
  local var="$2"
  if [[ -n "${!var:-}" ]]; then [[ "${!var}" =~ ^(yes|y|s|si|1|true)$ ]]; return; fi
  read -r -p "$1 [s/N] " a; [[ "$a" =~ ^[sSyY]$ ]]
}

if ! testing; then
  systemctl --user disable --now "$UNIT" >/dev/null 2>&1 || true
  gnome-extensions disable "$UUID" >/dev/null 2>&1 || true
fi
rm -f "$CONF/systemd/user/$UNIT"
testing || systemctl --user daemon-reload || true
rm -rf "$DATA/ai-controller-pro" "$DATA/gnome-shell/extensions/$UUID"
rm -f "$DATA/applications/$APP_ID.desktop" "$DATA/icons/hicolor/scalable/apps/$APP_ID.svg"

if ask "¿Borrar también tu configuración ($CONF/ai-controller-pro)?" AICP_REMOVE_CONFIG; then
  rm -rf "$CONF/ai-controller-pro"
fi
if [[ -f "$RULE" ]] && ask "¿Quitar la regla udev $RULE? (pide sudo)" AICP_UDEV; then
  if testing; then rm -f "$RULE"; else sudo rm -f "$RULE" && sudo udevadm control --reload-rules; fi
fi
echo "Listo. Se quitó AI Controller Pro; Python, GTK y GNOME siguen igual."
