#!/usr/bin/env bash
# Linux installer with a throw-away HOME: install twice, keep the user's config,
# uninstall. AICP_TEST skips sudo/systemctl/gnome-extensions.
# Run: bash tests/test-install-linux.sh
set -uo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
FAKE="$(mktemp -d)"
export HOME="$FAKE" AICP_TEST=1 AICP_RULE_PATH="$FAKE/70-ai-controller-pro.rules"
unset XDG_DATA_HOME XDG_CONFIG_HOME
fail=0
check() { if eval "$2"; then echo "PASS $1"; else echo "FAIL $1"; fail=1; fi; }
D="$HOME/.local/share"; C="$HOME/.config"

AICP_UDEV=no AICP_AUTOSTART=no bash "$ROOT/install-linux.sh" >/dev/null
AICP_UDEV=yes AICP_AUTOSTART=yes bash "$ROOT/install-linux.sh" >/dev/null   # second run
check "L01 listener files copied" '[[ -f "$D/ai-controller-pro/aicp-service.py" && -f "$D/ai-controller-pro/aicp/controller.py" ]]'
check "L01 no stale bytecode" '! find "$D/ai-controller-pro" -name __pycache__ | grep -q .'
check "L01 extension copied" '[[ -f "$D/gnome-shell/extensions/ai-controller-pro@rocha134.github.io/extension.js" ]]'
check "L01 config created and valid" 'grep -q "^\[key1\]" "$C/ai-controller-pro/config.ini"'
check "L01 desktop entry points to the app" 'grep -q "aicp-config.py" "$D/applications/io.github.rocha134.AIControllerPro.Config.desktop"'
check "L01 systemd unit points to the listener" 'grep -q "^ExecStart=.*aicp-service.py" "$C/systemd/user/ai-controller-pro.service"'
check "L01 udev rule installed when asked" 'cmp -s "$ROOT/linux/70-ai-controller-pro.rules" "$AICP_RULE_PATH"'

echo "; my edit" >> "$C/ai-controller-pro/config.ini"
AICP_UDEV=no AICP_AUTOSTART=no bash "$ROOT/install-linux.sh" >/dev/null
check "L02 user config not overwritten" 'grep -q "my edit" "$C/ai-controller-pro/config.ini"'

AICP_REMOVE_CONFIG=no AICP_UDEV=yes bash "$ROOT/uninstall-linux.sh" >/dev/null
check "L03 program removed" '[[ ! -d "$D/ai-controller-pro" ]]'
check "L03 extension removed" '[[ ! -d "$D/gnome-shell/extensions/ai-controller-pro@rocha134.github.io" ]]'
check "L03 unit and desktop entry removed" '[[ ! -f "$C/systemd/user/ai-controller-pro.service" && ! -f "$D/applications/io.github.rocha134.AIControllerPro.Config.desktop" ]]'
check "L03 config kept when user says no" '[[ -f "$C/ai-controller-pro/config.ini" ]]'
check "L03 udev rule removed when asked" '[[ ! -f "$AICP_RULE_PATH" ]]'

rm -rf "$FAKE"
exit $fail
