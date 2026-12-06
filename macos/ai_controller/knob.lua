-- Pure knob/effort logic (no Hammerspoon dependency, unit-tested with plain lua).
-- Rotations only move a *candidate*; nothing touches the UI until commit().
-- That makes fast spins coalesce for free and keeps operations ordered.
local M = {}
M.__index = M

-- readCurrent(): returns (levelsList, currentName) read from the real UI, or nil.
function M.new(readCurrent)
  return setmetatable({ readCurrent = readCurrent, levels = nil, candidate = nil, base = nil, busy = false }, M)
end

local function indexOf(list, name)
  if not (list and name) then return nil end
  local lname = name:lower()
  for i, v in ipairs(list) do
    if v:lower() == lname then return i end
  end
  return nil
end
M.indexOf = indexOf

-- dir = -1 (ccw) or +1 (cw). Returns a result table for the UI layer:
--   {status="preview", level=..., from=..., atLimit=bool}
--   {status="unknown"}  -> current level could not be read; caller opens the native picker
--   {status="busy"}     -> a commit is running; event dropped
function M:rotate(dir)
  if self.busy then return { status = "busy" } end
  if not self.candidate then
    -- Always start from the real UI state so manual changes are respected (E02).
    local levels, current = self.readCurrent()
    local idx = indexOf(levels, current)
    if not idx then return { status = "unknown" } end
    self.levels, self.base, self.candidate = levels, idx, idx
  end
  local target = self.candidate + dir
  local atLimit = false
  if target < 1 then target, atLimit = 1, true end
  if target > #self.levels then target, atLimit = #self.levels, true end
  self.candidate = target
  return { status = "preview", level = self.levels[target], from = self.levels[self.base], atLimit = atLimit }
end

function M:hasPending() return self.candidate ~= nil end

-- Returns the level name to apply, or nil if nothing to do (no change / nothing pending).
-- Caller must call finish() when the UI operation is done.
function M:commit()
  if self.busy or not self.candidate then return nil end
  local target, base = self.candidate, self.base
  local name = self.levels[target]
  self.candidate, self.base = nil, nil
  if target == base then return nil end
  self.busy = true
  return name
end

function M:finish() self.busy = false end

-- Drop a pending preview (window/app/model changed) — stale selections never get applied (E03).
function M:cancel() self.candidate, self.base = nil, nil end

return M
