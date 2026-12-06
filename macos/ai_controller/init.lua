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
  maxNodes = maxNodes or 20000
  while #stack > 0 and count < maxNodes do
    local el = table.remove(stack)
    count = count + 1
    if visit(el) then return el end
    local kids = el:attributeValue("AXChildren")
    if kids then for i = #kids, 1, -1 do stack[#stack + 1] = kids[i] end end
  end
  return nil
end

local function windowEl(app)
  local w = app:focusedWindow()
  return w and ax.windowElement(w) or nil
end

local function focusedEl(app) return ax.applicationElement(app):attributeValue("AXFocusedUIElement") end

-- Only real menu entries (AXMenuItem) of the focused window are candidates.
-- Never plain text: conversation text may contain the same words.
local function findMenuItem(app, predicate)
  local win = windowEl(app)
  if not win then return nil end
  return walk(win, function(el)
    return el:attributeValue("AXRole") == "AXMenuItem" and predicate(texts(el))
  end)
end

-- Poll until the menu shows a matching entry or time runs out.
local function waitForItem(app, predicate, secs)
  local deadline = hs.timer.secondsSinceEpoch() + (secs or cfg.menuWait)
  repeat
    local el = findMenuItem(app, predicate)
    if el then return el end
    hs.timer.usleep(120000)
  until hs.timer.secondsSinceEpoch() > deadline
  return nil
end

-- Selects a menu entry. Electron menus ignore AXPress on items, so move the
-- keyboard focus to the entry and press Return (what a user would do);
-- AXPress is the fallback for native menus.
local function choose(app, item)
  item:setAttributeValue("AXFocused", true)
  hs.timer.usleep(120000)
  local f = focusedEl(app)
  if f and texts(f) == texts(item) then
    hs.eventtap.keyStroke({}, "return", 0, app)
    return true
  end
  return item:performAction("AXPress") ~= nil
end

local function stroke(sc, app) hs.eventtap.keyStroke(sc[1], sc[2], 0, app) end

-- A confirmation dialog shown by the app (e.g. Claude's "Switch model?").
local function findDialog(app)
  local win = windowEl(app)
  return win and walk(win, function(el)
    return (el:attributeValue("AXSubrole") or ""):find("Dialog") ~= nil or el:attributeValue("AXRole") == "AXSheet"
  end) or nil
end

-- Buttons in Electron also ignore AXPress: focus + Return first.
local function pressButton(app, btn)
  btn:setAttributeValue("AXFocused", true)
  hs.timer.usleep(120000)
  local f = focusedEl(app)
  if f and texts(f) == texts(btn) then hs.eventtap.keyStroke({}, "return", 0, app); return true end
  return btn:performAction("AXPress") ~= nil
end

-- Apps with a separate effort menu (Claude) set shortcuts.effortPicker;
-- Codex uses one combined picker.
local function effortShortcut() return cfg.shortcuts.effortPicker or cfg.shortcuts.modelPicker end

-- The model/effort picker button. With several sessions in one window (split
-- view) the one closest to the keyboard focus wins.
local pickerRoles = { AXPopUpButton = true, AXButton = true, AXMenuButton = true }
local function isPicker(el)
  if not pickerRoles[el:attributeValue("AXRole") or ""] then return false end
  local t = texts(el)
  if cfg.pickerMatch then return t:find(cfg.pickerMatch, 1, true) ~= nil end
  return T.findLevel(t, cfg.levels) ~= nil
end

local function pickerText(app)
  local node = focusedEl(app)
  for _ = 1, 20 do
    if not node then break end
    local found = walk(node, isPicker, 1500)
    if found then return found:attributeValue("AXTitle") or texts(found) end
    if node:attributeValue("AXRole") == "AXWindow" then break end
    node = node:attributeValue("AXParent")
  end
  local win = windowEl(app)
  local found = win and walk(win, isPicker)
  return found and (found:attributeValue("AXTitle") or texts(found)) or nil
end

local function readCurrentLevel(app)
  local t = pickerText(app)
  return t and T.findLevel(t, cfg.levels) or nil
end

-- Re-reads the picker until `ok(text)` or timeout: the app re-renders it after a change.
local function waitPicker(app, ok, secs)
  local deadline = hs.timer.secondsSinceEpoch() + (secs or 2)
  local t
  repeat
    hs.timer.usleep(250000)
    t = pickerText(app)
    if t and ok(t) then return t, true end
  until hs.timer.secondsSinceEpoch() > deadline
  return t, false
end

-- "Medium Recommended" starts with "Medium"; "Effort Medium" does not.
local function startsWithWord(text, word)
  local l, w = text:lower(), word:lower()
  return l:sub(1, #w) == w and not l:sub(#w + 1, #w + 1):match("%w")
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
    local item = waitForItem(app, function(t) return T.matchesAny(t, p.match) end)
    if not sameFocus(app, win) then notify("Foco cambiado: cancelado"); return end
    if not item then
      hs.eventtap.keyStroke({}, "escape", 0, app)
      notify(p.label .. ": no encontré «" .. table.concat(p.match, "/") .. "» en el menú de modelos", 3)
      return
    end
    choose(app, item)
    hs.timer.usleep(300000)
    -- Mid-session switches may ask for confirmation. Never confirm on our own:
    -- the user confirms with a knob press within cfg.confirmTimeout seconds, else it expires.
    if findDialog(app) then
      -- The confirmation expires: a press much later must not confirm a stale switch.
      M.pendingConfirm = { app = app, match = p.match, label = p.label }
      if M.confirmTimer then M.confirmTimer:stop() end
      M.confirmTimer = hs.timer.doAfter(cfg.confirmTimeout or 6, function()
        if M.pendingConfirm then
          M.pendingConfirm = nil
          notify("Cambio de modelo cancelado: no se confirmó a tiempo", 3)
        end
      end)
      notify(p.label .. ": Claude pide confirmar el cambio.\nPulsa la perilla en unos segundos para confirmar", cfg.confirmTimeout or 6)
      return
    end
    -- Verified only if the picker button now shows the model.
    local now, verified = waitPicker(app, function(t) return T.matchesAny(t, p.match) end)
    if verified then
      notify(p.label .. " ✓ " .. now:gsub("^Model:%s*", ""))
    else
      notify(p.label .. ": no pude verificar el cambio (leo: " .. tostring(now) .. ")", 3)
    end
  end)
end

local function newChat()
  return guarded(function(app) stroke(cfg.shortcuts.newChat, app); notify("Nueva conversación") end)
end

local function stop()
  return guarded(function(app)
    local win = windowEl(app)
    local btn = win and walk(win, function(el)
      return el:attributeValue("AXRole") == "AXButton" and T.matchesAny(texts(el), cfg.stopWords)
    end)
    if not btn then notify("No hay ejecución activa detectada"); return end
    pressButton(app, btn)
    hs.timer.usleep(600000)
    local still = walk(win, function(el)
      return el:attributeValue("AXRole") == "AXButton" and T.matchesAny(texts(el), cfg.stopWords)
    end)
    if still then notify("No pude verificar que se detuvo: pulsa Esc o Stop a mano", 3)
    else notify("■ Detenido") end
  end)
end

local function review()
  return guarded(function(app, win)
    local focused = focusedEl(app)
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
    local item = waitForItem(app, function(t) return startsWithWord(t, level) end)
      or findMenuItem(app, function(t) return T.findLevel(t, cfg.levels) == level end)
    if not sameFocus(app, win) then notify("Foco cambiado: cancelado"); return end
    if not item then
      hs.eventtap.keyStroke({}, "escape", 0, app)
      notify("Nivel «" .. level .. "» no disponible para este modelo", 2.5)
      return
    end
    choose(app, item)
    local t = waitPicker(app, function(x) return T.findLevel(x, cfg.levels) == level end)
    local now = t and T.findLevel(t, cfg.levels)
    if now == level then notify("Razonamiento ✓ " .. level)
    else notify("No pude verificar el cambio (leo: " .. tostring(now) .. ")", 3) end
  end)
  knob:finish()
  if not okRun then notify("Error: " .. tostring(err), 3) end
end

local function clearPendingConfirm()
  M.pendingConfirm = nil
  if M.confirmTimer then M.confirmTimer:stop(); M.confirmTimer = nil end
end

local function confirmPending()
  local pc = M.pendingConfirm
  clearPendingConfirm()
  local app = targetApp()
  if not app or app:pid() ~= pc.app:pid() then return end
  local dlg = findDialog(app)
  if not dlg then notify("El diálogo ya no está abierto"); return end
  local btn = walk(dlg, function(el)
    return el:attributeValue("AXRole") == "AXButton" and T.matchesAny(texts(el), cfg.confirmWords)
  end)
  if not btn then notify("No encontré el botón de confirmar; hazlo a mano", 3); return end
  pressButton(app, btn)
  local now, verified = waitPicker(app, function(t) return T.matchesAny(t, pc.match) end)
  if verified then notify(pc.label .. " ✓ " .. now:gsub("^Model:%s*", ""))
  else notify(pc.label .. ": no pude verificar el cambio (leo: " .. tostring(now) .. ")", 3) end
end

local function knobCommit()
  if M.pendingConfirm then return confirmPending() end
  if knobTimer then knobTimer:stop(); knobTimer = nil end
  local level = knob:commit()
  if level then applyLevel(level)
  else notify("Sin cambios") end
end

local function knobRotate(dir)
  return function()
    if not targetApp() then return end
    -- Turning the knob means the user moved on: drop any pending model confirmation.
    if M.pendingConfirm then clearPendingConfirm() end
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
  -- Exposed so the `hs` CLI can run each action for diagnostics/tests.
  M.actions = {
    fast = selectProfile("fast"), balanced = selectProfile("balanced"), power = selectProfile("power"),
    newChat = newChat(), stop = stop(), review = review(),
    knobLeft = knobRotate(-1), knobRight = knobRotate(1),
    knobPress = function() if targetApp() then knobCommit() end end,
  }
  local a = M.actions
  bind(k.fast, a.fast); bind(k.balanced, a.balanced); bind(k.power, a.power)
  bind(k.newChat, a.newChat); bind(k.stop, a.stop); bind(k.review, a.review)
  bind(k.knobLeft, a.knobLeft); bind(k.knobRight, a.knobRight); bind(k.knobPress, a.knobPress)

  -- Hotkeys exist only while the target app is frontmost (S01): elsewhere F13-F20 pass through.
  M.watcher = hs.application.watcher.new(function(_, event, app)
    if event == hs.application.watcher.activated then
      if knob then knob:cancel() end
      clearPendingConfirm()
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
