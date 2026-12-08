#!/usr/bin/env bash
# Writes hardware/keymap.yaml (or the file given) into the macropad (USB 1189:8890).
# Writes only the key mapping stored in the device; it does NOT flash firmware.
#
# Needs ch57x-keyboard-tool for Linux, which is not bundled: put it on your PATH or at
# hardware/bin/ch57x-keyboard-tool-linux. Official builds (MIT), file
# ch57x-keyboard-tool-x86_64-unknown-linux-gnu.tar.gz in:
#   https://github.com/kriomant/ch57x-keyboard-tool/releases
# Without the udev rule from install-linux.sh, run this script with sudo.
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
MAP="${1:-$HERE/keymap.yaml}"
TOOL="$(command -v ch57x-keyboard-tool || true)"
[[ -z "$TOOL" && -x "$HERE/bin/ch57x-keyboard-tool-linux" ]] && TOOL="$HERE/bin/ch57x-keyboard-tool-linux"
if [[ -z "$TOOL" ]]; then
  echo "No encuentro ch57x-keyboard-tool. Descárgalo de"
  echo "  https://github.com/kriomant/ch57x-keyboard-tool/releases"
  echo "y ponlo en tu PATH o en $HERE/bin/ch57x-keyboard-tool-linux"
  exit 1
fi

"$TOOL" validate < "$MAP"
# The listener holds the pad's input devices; pause it while writing.
was_active=0
if systemctl --user is-active --quiet ai-controller-pro.service 2>/dev/null; then
  was_active=1
  systemctl --user stop ai-controller-pro.service
fi
trap '[[ $was_active == 1 ]] && systemctl --user start ai-controller-pro.service' EXIT
"$TOOL" upload < "$MAP"
echo "Keymap escrito. Desconecta y reconecta el teclado y compruébalo en la app AI Controller Pro"
echo "(pulsa cada tecla: se ilumina la que corresponde)."
