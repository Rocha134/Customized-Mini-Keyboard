-- MOCK integration test: runs macos/ai_controller/init.lua against a fake `hs`
-- API to check wiring and safety rules (S01, S03, A02, A03, E01). It does NOT
-- prove anything about the real Codex UI. Run: lua tests/test_hs_mock.lua
package.path = "macos/?.lua;macos/?/init.lua;" .. package.path

local passed, failed = 0, 0
local function check(name, cond)
  if cond then passed = passed + 1 else failed = failed + 1; print("FAIL: " .. name) end
end

-- ---------- fake UI tree
local root
local function el(role, title, kids, extra)
  local e = { attrs = { AXRole = role, AXTitle = title, AXChildren = kids or {} }, pressed = 0 }
  for k, v in pairs(extra or {}) do e.attrs[k] = v end
  for _, k in ipairs(e.attrs.AXChildren) do k.attrs.AXParent = e end
  function e:attributeValue(a) return self.attrs[a] end
  function e:setAttributeValue(a, v) if a == "AXFocused" and v then root.attrs.AXFocusedUIElement = self end; return self end
  function e:performAction(a) if a == "AXPress" then self.pressed = self.pressed + 1; if self.onPress then self.onPress() end; return true end end
  return e
end

local state = { front = "com.openai.codex", alerts = {}, strokes = {}, typed = nil }
local picker = el("AXPopUpButton", "Terra Medium")
local composer = el("AXTextArea", nil, nil, { AXValue = "" })
local menu = {}
local menuGroup = el("AXGroup", "menu", menu)
local window = el("AXWindow", "w", { picker, composer, menuGroup })
root = el("AXApplication", "Codex", { window })
root.attrs.AXFocusedUIElement = composer
-- Transcript text containing a model name must never be clicked.
local transcript = el("AXStaticText", nil, nil, { AXValue = "Cambia a Luna o Sol" })
table.insert(window.attrs.AXChildren, 1, transcript)
transcript.attrs.AXParent = window

local function openMenu()
  for i = #menu, 1, -1 do menu[i] = nil end
  for _, lvl in ipairs({ "Light", "Medium", "High", "Extra High" }) do
    local item = el("AXMenuItem", lvl); item.attrs.AXParent = menuGroup
    item.onPress = function() picker.attrs.AXTitle = "Terra " .. lvl end
    menu[#menu + 1] = item
  end
  local sol = el("AXMenuItem", "GPT Sol"); sol.attrs.AXParent = menuGroup; sol.onPress = function() picker.attrs.AXTitle = "Sol Medium" end
  menu[#menu + 1] = sol
end

local app = {}
function app:bundleID() return state.front end
function app:pid() return state.front == "com.openai.codex" and 1 or 2 end
function app:name() return "Codex" end
function app:focusedWindow() return { id = function() return 7 end } end

local hotkeys = {}
hs = {
  alert = { show = function(m) state.alerts[#state.alerts + 1] = m end, closeAll = function() end },
  screen = { mainScreen = function() end },
  application = {
    frontmostApplication = function() return app end,
    watcher = { activated = 5, new = function(fn) state.watch = fn; return { start = function() end } end },
  },
  axuielement = { applicationElement = function() return root end, windowElement = function() return window end },
  eventtap = {
    keyStroke = function(mods, key)
      state.strokes[#state.strokes + 1] = key
      if key == "m" then openMenu()
      elseif key == "return" then
        local f = root.attrs.AXFocusedUIElement
        if f and f.onPress then f.pressed = f.pressed + 1; f.onPress() end
        for i = #menu, 1, -1 do menu[i] = nil end
        root.attrs.AXFocusedUIElement = composer
      elseif key == "escape" then
        for i = #menu, 1, -1 do menu[i] = nil end
      end
    end,
    keyStrokes = function(t) state.typed = t end,
  },
  timer = { secondsSinceEpoch = os.clock, usleep = function() end,
    doAfter = function(_, fn) state.pendingTimer = fn; return { stop = function() state.pendingTimer = nil end } end },
  hotkey = {
    new = function(mods, key, fn)
      local id = (type(mods) == "table" and #mods > 0 and table.concat(mods, "+") .. "+" or "") .. key
      local h = { on = false, fn = fn }
      function h:enable() self.on = true end
      function h:disable() self.on = false end
      hotkeys[id] = h; return h
    end,
    bind = function() end,
  },
  openConsole = function() end,
}
package.loaded["ai_controller_config"] = nil

require("ai_controller")
local function fire(id) local h = hotkeys[id]; if h and h.on then h.fn(); return true end return false end
local function lastAlert() return state.alerts[#state.alerts] or "" end

-- S01: keys inactive when another app is in front
check("hotkeys enabled with Codex in front", hotkeys["f13"].on)
state.front = "com.apple.Safari"; state.watch(nil, 5, app)
check("S01 hotkeys disabled for other apps", not hotkeys["f13"].on and not fire("f17"))
state.front = "com.openai.codex"; state.watch(nil, 5, app)

-- POWER profile selects "Sol" and verifies via picker button
fire("f15")
check("M01 profile selected menu item", picker.attrs.AXTitle == "Sol Medium")
check("transcript text never clicked", transcript.pressed == 0)
check("M01 verified message", lastAlert():find("✓") ~= nil)
picker.attrs.AXTitle = "Terra Medium"

-- E01: knob preview then commit
fire("f20")
check("E01 preview Medium->High", lastAlert():find("Medium → High") ~= nil)
fire("help")
check("E01 commit applied High", picker.attrs.AXTitle == "Terra High" and lastAlert():find("✓ High") ~= nil)

-- timeout without press discards (autoCommit=false)
fire("f19"); state.pendingTimer()
check("timeout discards", picker.attrs.AXTitle == "Terra High" and lastAlert():find("descartado") ~= nil)

-- E02 unknown level -> opens native picker, no fake state
picker.attrs.AXTitle = "Terra Turbo"
fire("f20")
check("E02 unknown level asks user", lastAlert():find("No pude leer") ~= nil)
picker.attrs.AXTitle = "Terra Medium"

-- A02: STOP without stop button does nothing
fire("f17")
check("A02 no active run detected", lastAlert():find("No hay ejecución") ~= nil)
local stopBtn = el("AXButton", "Stop"); table.insert(window.attrs.AXChildren, stopBtn); stopBtn.attrs.AXParent = window
stopBtn.onPress = function() for i, c in ipairs(window.attrs.AXChildren) do if c == stopBtn then table.remove(window.attrs.AXChildren, i) end end end
fire("f17")
check("A02 stop button pressed and verified", stopBtn.pressed == 1 and lastAlert():find("Detenido") ~= nil)

-- A03: REVIEW inserts only into empty composer
fire("f18")
check("A03 inserted into empty composer", state.typed and state.typed:find("Review the relevant code"))
state.typed = nil; composer.attrs.AXValue = "my draft"
fire("f18")
check("A03 does not touch draft", state.typed == nil and lastAlert():find("ya tiene texto") ~= nil)

-- S03: missing model -> clear warning, no success
local savedFast = hotkeys["f13"]
for i = #menu, 1, -1 do menu[i] = nil end
fire("f13")
check("S03 missing model warns", lastAlert():find("no encontré") ~= nil)

-- S04: app asks to confirm the model switch -> never auto-confirm; knob press confirms
picker.attrs.AXTitle = "Terra Medium"
local dialog
local function showDialog()
  local confirm = el("AXButton", "Switch model")
  confirm.onPress = function() picker.attrs.AXTitle = "Sol Medium"; for i, c in ipairs(window.attrs.AXChildren) do if c == dialog then table.remove(window.attrs.AXChildren, i) end end end
  dialog = el("AXGroup", "Switch model?", { el("AXButton", "Cancel"), confirm }, { AXSubrole = "AXApplicationAlertDialog" })
  dialog.attrs.AXParent = window
  table.insert(window.attrs.AXChildren, dialog)
end
hs.eventtap.keyStroke = (function(orig) return function(mods, key)
  orig(mods, key)
  if key == "m" then for _, it in ipairs(menu) do if it.attrs.AXTitle == "GPT Sol" then it.onPress = showDialog end end end
end end)(hs.eventtap.keyStroke)
fire("f15")
check("S04 does not auto-confirm", picker.attrs.AXTitle == "Terra Medium" and lastAlert():find("confirmar") ~= nil)
fire("help")
check("S04 knob press confirms and verifies", picker.attrs.AXTitle == "Sol Medium" and lastAlert():find("✓") ~= nil)

-- S04b: a confirmation that is not pressed in time is dropped (no stale confirm)
picker.attrs.AXTitle = "Terra Medium"
fire("f15")
check("S04b pending before timeout", lastAlert():find("confirmar") ~= nil)

print(string.format("hs mock tests: %d passed, %d failed", passed, failed))
os.exit(failed == 0 and 0 or 1)
