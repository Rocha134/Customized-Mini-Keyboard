-- Unit tests for macos/ai_controller/knob.lua. Run: lua tests/test_knob.lua
package.path = "macos/?.lua;macos/?/init.lua;" .. package.path
local Knob = require("ai_controller.knob")

local passed, failed = 0, 0
local function check(name, cond)
  if cond then passed = passed + 1 else failed = failed + 1; print("FAIL: " .. name) end
end

local ui = { levels = { "Low", "Medium", "High", "Extra High" }, current = "Medium" }
local function reader() return ui.levels, ui.current end

-- one step per detent, preview only
local k = Knob.new(reader)
local r = k:rotate(1)
check("step up previews High", r.status == "preview" and r.level == "High" and r.from == "Medium")
r = k:rotate(1)
check("second step Extra High", r.level == "Extra High" and not r.atLimit)
r = k:rotate(1)
check("upper bound, no wrap", r.level == "Extra High" and r.atLimit)
check("commit returns target", k:commit() == "Extra High")
check("busy blocks rotation", k:rotate(1).status == "busy")
k:finish()

-- lower bound
ui.current = "Low"
k = Knob.new(reader)
r = k:rotate(-1)
check("lower bound, no wrap", r.level == "Low" and r.atLimit)
check("commit with no change is nil", k:commit() == nil)

-- manual change is respected (E02): next rotation re-reads UI
ui.current = "High"
r = k:rotate(-1)
check("starts from real UI state", r.level == "Medium" and r.from == "High")
k:cancel()

-- unknown current level -> ask user
ui.current = "Turbo"
check("unknown level reported", k:rotate(1).status == "unknown")

-- fast spin coalesces into one commit (E03)
ui.current = "Low"
k = Knob.new(reader)
for _ = 1, 10 do k:rotate(1) end
for _ = 1, 2 do k:rotate(-1) end
check("coalesced target", k:commit() == "Medium")
k:finish()

-- cancel drops stale preview
k:rotate(1); k:cancel()
check("cancel clears pending", not k:hasPending() and k:commit() == nil)

-- model with only two levels (no hardcoded list)
ui.levels, ui.current = { "Standard", "Extended" }, "Standard"
k = Knob.new(reader)
check("two-level model", k:rotate(1).level == "Extended" and k:rotate(1).atLimit)

-- case-insensitive match
check("indexOf case-insensitive", Knob.indexOf({ "low", "HIGH" }, "High") == 2)

print(string.format("knob tests: %d passed, %d failed", passed, failed))
os.exit(failed == 0 and 0 or 1)
