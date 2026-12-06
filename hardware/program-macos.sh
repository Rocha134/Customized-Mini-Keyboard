#!/usr/bin/env bash
# Writes hardware/keymap.yaml (or the file given) into the macropad (USB 1189:8890).
# Writes only the key mapping stored in the device; it does NOT flash firmware.
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
TOOL="$HERE/bin/ch57x-keyboard-tool-macos"
MAP="${1:-$HERE/keymap.yaml}"
xattr -d com.apple.quarantine "$TOOL" 2>/dev/null || true
chmod +x "$TOOL"
"$TOOL" validate < "$MAP"
"$TOOL" upload < "$MAP"
echo "Keymap escrito. Desconecta y reconecta el teclado y prueba con:"
echo "  swift \"$HERE/hid-test-macos.swift\" 60"
