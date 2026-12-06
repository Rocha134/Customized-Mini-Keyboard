-- AI Controller Pro — Hammerspoon module for Codex (macOS).
-- Loaded from ~/.hammerspoon/init.lua by:  require("ai_controller")
local Knob = require("ai_controller.knob")
local T = require("ai_controller.textmatch")

local ok, cfg = pcall(require, "ai_controller_config")
if not ok then cfg = require("ai_controller.defaults") end

local M = { hotkeys = {} }
local ax = hs.axuielement
local alertStyle = { textSize = 18, radius = 8, fadeInDuration = 0.05, fadeOutDuration = 0.2 }

local function notify(msg, secs)
  hs.alert.closeAll(0)
  hs.alert.show(msg, alertStyle, hs.screen.mainScreen(), secs or 1.6)
end

---------------------------------------------------------------- target app
local function isTarget(app)
  if not app then return false end
  local id = app:bundleID()
  for _, b in ipairs(cfg.bundleIDs) do if b == id then return true end end
  return false
end

-- Returns the target app if it is frontmost, else nil.
local function targetApp()
  local app = hs.application.frontmostApplication()
  return isTarget(app) and app or nil
end

-- Focus guard: true while the same app/window is still in front (S02).
local function sameFocus(app, win)
  local f = hs.application.frontmostApplication()
  if not f or f:pid() ~= app:pid() then return false end
  local w = app:focusedWindow()
  return (not win) or (w and w:id() == win:id())
end

---------------------------------------------------------------- AX helpers
local function texts(el)
  local out = {}
  for _, a in ipairs({ "AXTitle", "AXDescription", "AXValue", "AXHelp" }) do
    local v = el:attributeValue(a)
    if type(v) == "string" and v ~= "" then out[#out + 1] = v end
  end
  return table.concat(out, " ")
end

-- Depth-first walk with limits (Electron trees can be large).
local function walk(root, visit, maxNodes)
  local count, stack = 0, { root }
  maxNodes = maxNodes or 6000
  while #stack > 0 and count < maxNodes do
    local el = table.remove(stack)
    count = count + 1
    if visit(el) then return el end
    local kids = el:attributeValue("AXChildren")
    if kids then for i = #kids, 1, -1 do stack[#stack + 1] = kids[i] end end
  end
  return nil
end

local pressableRoles = { AXButton = true, AXMenuItem = true, AXRadioButton = true, AXCell = true,
  AXPopUpButton = true, AXMenuButton = true, AXRow = true, AXStaticText = true, AXGroup = true }

local function findPressable(app, predicate)
  return walk(ax.applicationElement(app), function(el)
    return pressableRoles[el:attributeValue("AXRole") or ""] and predicate(texts(el), el)
  end)
end

local function press(el)
  -- Static text inside a menu row is not pressable itself; try the parent too.
  if el:performAction("AXPress") then return true end
  local p = el:attributeValue("AXParent")
  return p and p:performAction("AXPress") or false
end

-- Poll until predicate finds an element or time runs out.
local function waitFor(app, predicate, secs)
  local deadline = hs.timer.secondsSinceEpoch() + (secs or cfg.menuWait)
  repeat
    local el = findPressable(app, predicate)
    if el then return el end
    hs.timer.usleep(120000)
  until hs.timer.secondsSinceEpoch() > deadline
  return nil
end

local function stroke(sc, app) hs.eventtap.keyStroke(sc[1], sc[2], 0, app) end

-- Apps with a separate effort menu (Claude) set shortcuts.effortPicker;
-- Codex uses one combined picker.
local function effortShortcut() return cfg.shortcuts.effortPicker or cfg.shortcuts.modelPicker end

-- Reads the visible model/effort label (the picker button below the composer).
local function readCurrentLevel(app)
  local found
  local win = ax.windowElement(app:focusedWindow())
  if not win then return nil end
  walk(win, function(el)
    local role = el:attributeValue("AXRole")
    if role == "AXButton" or role == "AXPopUpButton" or role == "AXMenuButton" then
      local lvl = T.findLevel(texts(el), cfg.levels)
      if lvl then found = lvl; return true end
    end
  end)
  return found
end

---------------------------------------------------------------- actions
local busy = false
local function guarded(fn)
  return function()
    local app = targetApp()
    if not app then return end
    if busy then notify("Ocupado, espera un momento"); return end
    busy = true
    local okRun, err = pcall(fn, app, app:focusedWindow())
    busy = false
    if not okRun then notify("Error: " .. tostring(err), 3); print("[ai_controller] " .. tostring(err)) end
  end
end

local function selectProfile(name)
  local p = cfg.profiles[name]
  return guarded(function(app, win)
    stroke(cfg.shortcuts.modelPicker, app)
    local item = waitFor(app, function(t, el)
      return el:attributeValue("AXRole") ~= "AXPopUpButton" and T.matchesAny(t, p.match)
    end)
    if not sameFocus(app, win) then notify("Foco cambiado: cancelado"); return end
    if not item then
      notify(p.label .. ": no encontré «" .. table.concat(p.match, "/") .. "» en el selector.\nElige manualmente.", 3)
      return
    end
    press(item)
    hs.timer.usleep(400000)
    -- Verified only if the picker button (not a menu entry) now shows the model.
    local now = findPressable(app, function(t, el)
      local role = el:attributeValue("AXRole")
      return (role == "AXButton" or role == "AXPopUpButton") and T.matchesAny(t, p.match)
    end)
    notify(p.label .. (now and " ✓ " .. table.concat(p.match, "/") or ": seleccionado (no verificado, revisa el selector)"))
  end)
end

local function newChat()
  return guarded(function(app) stroke(cfg.shortcuts.newChat, app); notify("Nueva conversación") end)
end

local function stop()
  return guarded(function(app)
    local btn = findPressable(app, function(t, el)
      return el:attributeValue("AXRole") == "AXButton" and T.matchesAny(t, cfg.stopWords)
    end)
    if not btn then notify("No hay ejecución activa detectada"); return end
    press(btn)
    notify("■ Detenido")
  end)
end

local function review()
  return guarded(function(app, win)
    local focused = ax.applicationElement(app):attributeValue("AXFocusedUIElement")
    local role = focused and focused:attributeValue("AXRole")
    if role ~= "AXTextArea" and role ~= "AXTextField" then
      notify("Haz clic en el cuadro de mensaje y vuelve a pulsar REVIEW", 2.5); return
    end
    local value = focused:attributeValue("AXValue")
    if type(value) == "string" and value:match("%S") then
      notify("El cuadro ya tiene texto: no lo toco", 2.5); return
    end
    if not sameFocus(app, win) then return end
    hs.eventtap.keyStrokes(cfg.reviewPrompt, app)  -- typed, never sent
    notify("Prompt de revisión insertado (no enviado)")
  end)
end

---------------------------------------------------------------- knob
local knob, knobTimer
local function knobReader()
  local app = targetApp()
  if not app then return nil end
  return cfg.levels, readCurrentLevel(app)
end

local function applyLevel(level)
  local app = targetApp()
  if not app then knob:finish(); return end
  local win = app:focusedWindow()
  local okRun, err = pcall(function()
    stroke(effortShortcut(), app)
    local item = waitFor(app, function(t, el)
      return el:attributeValue("AXRole") ~= "AXPopUpButton" and T.findLevel(t, cfg.levels) == level
    end)
    if not sameFocus(app, win) then notify("Foco cambiado: cancelado"); return end
    if not item then notify("Nivel «" .. level .. "» no disponible para este modelo", 2.5); return end
    press(item)
    hs.timer.usleep(400000)
    local now = readCurrentLevel(app)
    if now == level then notify("Razonamiento ✓ " .. level)
    else notify("No pude verificar el cambio (leo: " .. tostring(now) .. ")", 3) end
  end)
  knob:finish()
  if not okRun then notify("Error: " .. tostring(err), 3) end
end

local function knobCommit()
  if knobTimer then knobTimer:stop(); knobTimer = nil end
  local level = knob:commit()
  if level then applyLevel(level) end
end

local function knobRotate(dir)
  return function()
    if not targetApp() then return end
    local r = knob:rotate(dir)
    if r.status == "busy" then return end
    if r.status == "unknown" then
      stroke(effortShortcut(), targetApp())
      notify("No pude leer el razonamiento actual.\nElige en el menú.", 2.5)
      return
    end
    notify(string.format("Razonamiento: %s → %s%s\n(pulsa la perilla para aplicar)",
      r.from, r.level, r.atLimit and "  (límite)" or ""), cfg.knobTimeout)
    if knobTimer then knobTimer:stop() end
    knobTimer = hs.timer.doAfter(cfg.knobTimeout, function()
      knobTimer = nil
      if cfg.autoCommit then knobCommit() else knob:cancel(); notify("Cambio descartado") end
    end)
  end
end

---------------------------------------------------------------- diagnostics
-- Cmd+Alt+Ctrl+D with the target app in front: prints button/menu labels
-- (no conversation text: only controls) to the Hammerspoon console.
-- Cmd+Alt+Ctrl+D with the target app in front: lists button/menu labels (only
-- controls, never conversation text) to the console and to
-- ~/.hammerspoon/ai_controller_diag.txt so a setup assistant can read it.
-- Tip: open the model picker (Ctrl+Shift+M) first so its entries are listed too.
local function diagnose()
  local app = hs.application.frontmostApplication()
  local lines = { os.date("%Y-%m-%d %H:%M:%S"),
    string.format("frontmost=%s bundleID=%s target=%s", app:name(), tostring(app:bundleID()), tostring(isTarget(app))) }
  if isTarget(app) then
    lines[#lines + 1] = "current level read: " .. tostring(readCurrentLevel(app))
    lines[#lines + 1] = "configured levels: " .. table.concat(cfg.levels, ", ")
    walk(ax.applicationElement(app), function(el)
      local role = el:attributeValue("AXRole") or ""
      if role == "AXButton" or role == "AXMenuItem" or role == "AXPopUpButton" or role == "AXMenuButton"
        or role == "AXRadioButton" then
        local t = texts(el)
        if t ~= "" then lines[#lines + 1] = string.format("  %-14s %s", role, t:sub(1, 80)) end
      end
    end)
  end
  local text = table.concat(lines, "\n")
  print("[ai_controller] diagnostic\n" .. text)
  local f = io.open(os.getenv("HOME") .. "/.hammerspoon/ai_controller_diag.txt", "w")
  if f then f:write(text, "\n"); f:close() end
  notify(isTarget(app) and "Diagnóstico guardado en ~/.hammerspoon/ai_controller_diag.txt"
    or "Diagnóstico: esta app no es el objetivo (" .. tostring(app:bundleID()) .. ")", 3)
end

---------------------------------------------------------------- wiring
local function bind(spec, fn)
  local mods, key = {}, spec
  if type(spec) == "table" then mods, key = spec[1], spec[2] end
  local hk = hs.hotkey.new(mods, key, fn, nil, nil)
  M.hotkeys[#M.hotkeys + 1] = hk
end

local function setEnabled(on)
  for _, hk in ipairs(M.hotkeys) do if on then hk:enable() else hk:disable() end end
  if not on and knob then knob:cancel() end
end

function M.start()
  knob = Knob.new(knobReader)
  local k = cfg.keys
  bind(k.fast, selectProfile("fast"))
  bind(k.balanced, selectProfile("balanced"))
  bind(k.power, selectProfile("power"))
  bind(k.newChat, newChat())
  bind(k.stop, stop())
  bind(k.review, review())
  bind(k.knobLeft, knobRotate(-1))
  bind(k.knobRight, knobRotate(1))
  bind(k.knobPress, function() if targetApp() then knobCommit() end end)

  -- Hotkeys exist only while the target app is frontmost (S01): elsewhere F13-F20 pass through.
  M.watcher = hs.application.watcher.new(function(_, event, app)
    if event == hs.application.watcher.activated then
      if knob then knob:cancel() end
      setEnabled(isTarget(app))
    end
  end)
  M.watcher:start()
  setEnabled(isTarget(hs.application.frontmostApplication()))

  M.diag = hs.hotkey.bind({ "cmd", "alt", "ctrl" }, "d", diagnose)
  if not ax then notify("AI Controller: hs.axuielement no disponible", 4) end
  print("[ai_controller] started for " .. table.concat(cfg.bundleIDs, ", "))
end

M.start()
return M
