-- Pure text helpers used to recognise model/effort labels in accessibility text.
local M = {}

local function escape(s) return (s:gsub("([%^%$%(%)%%%.%[%]%*%+%-%?])", "%%%1")) end

-- True if `needle` appears in `text` as whole word(s), case-insensitive.
function M.containsWord(text, needle)
  if type(text) ~= "string" or type(needle) ~= "string" or needle == "" then return false end
  local t, n = " " .. text:lower() .. " ", escape(needle:lower())
  return t:find("[^%w]" .. n .. "[^%w]") ~= nil
end

-- Returns the level from `levels` mentioned in `text`; longest name wins
-- so "Extra High" beats "High".
function M.findLevel(text, levels)
  local best
  for _, lvl in ipairs(levels or {}) do
    if M.containsWord(text, lvl) and (not best or #lvl > #best) then best = lvl end
  end
  return best
end

-- True if text matches any of the patterns (plain words, case-insensitive).
function M.matchesAny(text, patterns)
  for _, p in ipairs(patterns or {}) do
    if M.containsWord(text, p) then return true end
  end
  return false
end

return M
