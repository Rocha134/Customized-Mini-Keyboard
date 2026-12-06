-- Run: lua tests/test_textmatch.lua
package.path = "macos/?.lua;macos/?/init.lua;" .. package.path
local T = require("ai_controller.textmatch")

local passed, failed = 0, 0
local function check(name, cond)
  if cond then passed = passed + 1 else failed = failed + 1; print("FAIL: " .. name) end
end

local levels = { "Light", "Medium", "High", "Extra High", "Max" }
check("longest match wins", T.findLevel("GPT-6.2 Extra High", levels) == "Extra High")
check("simple level", T.findLevel("Model · High", levels) == "High")
check("case-insensitive", T.findLevel("medium", levels) == "Medium")
check("no partial words", T.findLevel("Maximize window", levels) == nil)
check("nil safe", T.findLevel(nil, levels) == nil)
check("special chars in needle", T.containsWord("Use GPT-6.2 now", "GPT-6.2"))
check("matchesAny stop", T.matchesAny("Stop generating", { "Detener", "Stop" }))
check("matchesAny negative", not T.matchesAny("Stopwatch", { "Stop" }))

print(string.format("textmatch tests: %d passed, %d failed", passed, failed))
os.exit(failed == 0 and 0 or 1)
