#!/usr/bin/env bash
# I01/I02 on macOS with a throw-away HOME: install twice, uninstall, and check
# that a pre-existing init.lua is preserved. Run: bash tests/test-install-macos.sh
set -uo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
FAKE="$(mktemp -d)"
export HOME="$FAKE" AICP_TEST=1
fail=0
check() { if eval "$2"; then echo "PASS $1"; else echo "FAIL $1"; fail=1; fi; }

mkdir -p "$HOME/.hammerspoon"
echo 'print("user config line")' > "$HOME/.hammerspoon/init.lua"

printf 'n\n' | bash "$ROOT/install-macos.sh" >/dev/null
printf 'n\n' | bash "$ROOT/install-macos.sh" >/dev/null   # second run (I01)
INIT="$HOME/.hammerspoon/init.lua"
check "I01 block present once" '[[ $(grep -c "ai-controller-pro >>>" "$INIT") -eq 1 ]]'
check "I01 require present once" '[[ $(grep -c "require(\"ai_controller\")" "$INIT") -eq 1 ]]'
check "user line preserved" 'grep -q "user config line" "$INIT"'
check "backup created" '[[ -f "$INIT.bak-aicontroller" ]]'
check "module copied" '[[ -f "$HOME/.hammerspoon/ai_controller/init.lua" ]]'
check "config created" '[[ -f "$HOME/.hammerspoon/ai_controller_config.lua" ]]'

echo "-- my edit" >> "$HOME/.hammerspoon/ai_controller_config.lua"
printf 'n\n' | bash "$ROOT/install-macos.sh" >/dev/null
check "user config not overwritten" 'grep -q "my edit" "$HOME/.hammerspoon/ai_controller_config.lua"'

printf 'n\n' | bash "$ROOT/uninstall-macos.sh" >/dev/null
check "I02 block removed" '! grep -q "ai-controller-pro" "$INIT"'
check "I02 user line kept" 'grep -q "user config line" "$INIT"'
check "I02 module removed" '[[ ! -d "$HOME/.hammerspoon/ai_controller" ]]'
check "I02 config kept when user says no" '[[ -f "$HOME/.hammerspoon/ai_controller_config.lua" ]]'

# P01: switching to the Claude preset replaces the config and keeps a backup
CFG="$HOME/.hammerspoon/ai_controller_config.lua"
printf 'n\n' | AICP_PRESET=claude-desktop bash "$ROOT/install-macos.sh" >/dev/null
check "P01 preset applied" 'grep -q "com.anthropic.claudefordesktop" "$CFG"'
check "P01 previous config backed up" 'ls "$CFG".bak-* >/dev/null 2>&1 && grep -q "com.openai.codex" "$CFG".bak-*'
printf 'n\n' | AICP_PRESET=claude-desktop bash "$ROOT/install-macos.sh" >/dev/null
check "P01 same preset again: no new backup" '[[ $(ls "$CFG".bak-* | wc -l) -eq 1 ]]'

rm -rf "$FAKE"
exit $fail
