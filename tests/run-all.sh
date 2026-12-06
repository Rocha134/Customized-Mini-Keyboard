#!/usr/bin/env bash
# Runs every automated test that works without the target apps on this OS.
# On Linux, AICP_E2E=1 also runs the headless GNOME Shell end-to-end test.
set -u
cd "$(dirname "$0")/.."
rc=0
skip() { echo "SKIP $*"; }

if command -v lua >/dev/null; then
  lua tests/test_knob.lua       || rc=1
  lua tests/test_textmatch.lua  || rc=1
  lua tests/test_hs_mock.lua    || rc=1
  luac -p macos/ai_controller/*.lua && echo "lua syntax OK" || rc=1
elif [[ "$(uname -s)" == Darwin ]]; then
  echo "FAIL lua is not installed"; rc=1
else
  skip "macOS controller tests (lua not installed)"
fi

case "$(uname -s)" in
  Darwin)
    bash tests/test-install-macos.sh || rc=1
    hardware/bin/ch57x-keyboard-tool-macos validate < hardware/keymap.yaml || rc=1
    ;;
  Linux)
    python3 -m unittest discover -s tests/linux || rc=1
    bash tests/test-install-linux.sh || rc=1
    if command -v ch57x-keyboard-tool >/dev/null; then
      ch57x-keyboard-tool validate < hardware/keymap.yaml || rc=1
    else
      skip "keymap validation (ch57x-keyboard-tool not on PATH)"
    fi
    if [[ -n "${AICP_E2E:-}" ]]; then
      bash tests/linux/e2e-gnome-headless.sh || rc=1
    else
      skip "GNOME end-to-end test (run with AICP_E2E=1)"
    fi
    ;;
esac
exit $rc
