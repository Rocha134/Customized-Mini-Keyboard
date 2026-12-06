-- AI Controller Pro — macOS / Claude Desktop preset (for testing on a Mac with Claude).
-- Install with:  AICP_PRESET=claude-desktop bash install-macos.sh
-- The installer copies this file to ~/.hammerspoon/ai_controller_config.lua (only if it
-- does not exist yet). Edit THAT copy, then use Hammerspoon > Reload Config.
return {
  -- Apps where the macropad is active. Anywhere else the keys do nothing.
  -- Codex lives inside ChatGPT.app since mid-2026; check the real ID with:
  --   osascript -e 'id of app "ChatGPT"'
  bundleIDs = { "com.anthropic.claudefordesktop" },

  -- Native shortcuts of the app (mods, key). Check in the app with Cmd+/.
  shortcuts = {
    -- Official Claude Desktop shortcuts (code.claude.com/docs/en/desktop), Code tab.
    newChat      = { { "cmd" }, "n" },
    modelPicker  = { { "cmd", "shift" }, "i" },
    effortPicker = { { "cmd", "shift" }, "e" },
  },

  -- FAST / BALANCED / POWER. `match` = words of the menu entry to click,
  -- exactly as the app shows them. Put names your account REALLY has.
  -- Run the diagnostic (Cmd+Alt+Ctrl+D with Codex in front) to see the labels.
  profiles = {
    fast     = { label = "FAST",     match = { "Haiku" } },
    balanced = { label = "BALANCED", match = { "Sonnet" } },
    power    = { label = "POWER",    match = { "Opus" } },
  },

  -- Ordered reasoning levels, lowest first. Only those visible in the picker
  -- are used; the knob never wraps around.
  levels = { "Low", "Medium", "High", "Extra high", "Max" },

  -- Knob: if no press arrives within this many seconds, the pending preview is
  -- discarded (nothing changes). Set autoCommit = true to apply it instead.
  knobTimeout = 3,
  autoCommit = false,

  -- STOP only presses a visible button whose name contains one of these words.
  stopWords = { "Stop", "Detener", "Interrupt" },

  -- REVIEW prompt (inserted, never sent).
  reviewPrompt = "Review the relevant code and current changes. Identify correctness, security, "
    .. "performance and maintainability issues. Prioritize actionable findings by "
    .. "severity, cite the affected files and lines when available, and suggest fixes. "
    .. "Do not modify files until I explicitly request it.",

  -- Hardware keys (must match hardware/keymap.yaml).
  keys = {
    fast = "f13", balanced = "f14", power = "f15",
    newChat = "f16", stop = "f17", review = "f18",
    knobLeft = "f19", knobRight = "f20", knobPress = { { "shift" }, "f20" },
  },

  -- Seconds to wait for menus to appear.
  menuWait = 1.5,
}
