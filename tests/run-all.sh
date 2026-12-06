#!/usr/bin/env bash
# Runs every automated test that works without the target apps.
set -u
cd "$(dirname "$0")/.."
rc=0
lua tests/test_knob.lua       || rc=1
lua tests/test_textmatch.lua  || rc=1
lua tests/test_hs_mock.lua    || rc=1
bash tests/test-install-macos.sh || rc=1
luac -p macos/ai_controller/*.lua && echo "lua syntax OK" || rc=1
hardware/bin/ch57x-keyboard-tool-macos validate < hardware/keymap.yaml || rc=1
exit $rc
