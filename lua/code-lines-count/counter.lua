-- Counts code / comment / blank lines in a piece of text.
--
-- Rules:
--   blank   : only whitespace
--   comment : only comment text (line comment, or inside / opening a block comment)
--   code    : anything else, including code with a trailing comment
--
-- Limitation: comment markers inside string literals are not recognised as
-- strings (same tradeoff as cloc).
local M = {}

local find, sub = string.find, string.sub

-- Finds the earliest comment marker at or after `i`.
-- Returns pos, kind ("line" | "block"), close_marker, open_len.
-- Block markers win ties (e.g. Lua `--[[` vs `--`).
local function next_marker(s, i, lang)
  local best, kind, close, len
  for _, pair in ipairs(lang.block) do
    local p = find(s, pair[1], i, true)
    if p and (not best or p < best) then
      best, kind, close, len = p, "block", pair[2], #pair[1]
    end
  end
  for _, m in ipairs(lang.line) do
    local p = find(s, m, i, true)
    if p and (not best or p < best) then
      best, kind, close, len = p, "line", nil, #m
    end
  end
  return best, kind, close, len
end

--- Classify one line. `state.close` holds the closing marker of an open block comment.
---@return "code"|"comment"|"blank"
local function classify(line, lang, state)
  local first = find(line, "%S")
  if not first then
    return "blank"
  end
  local has_code = false
  local i = first
  local n = #line
  while i <= n do
    if state.close then
      local e = find(line, state.close, i, true)
      if not e then
        break
      end
      i = e + #state.close
      state.close = nil
    else
      local ws = find(line, "%S", i)
      if not ws then
        break
      end
      i = ws
      local pos, kind, close, len = next_marker(line, i, lang)
      if pos ~= i then
        -- Real code before the next marker (or no marker at all).
        has_code = true
      end
      if not pos then
        break
      end
      if kind == "line" then
        break
      end
      state.close = close
      i = pos + len
    end
  end
  return has_code and "code" or "comment"
end

--- Count lines in `text` for language `lang`.
---@return integer code, integer comment, integer blank
function M.count(text, lang)
  local code, comment, blank = 0, 0, 0
  local state = { close = nil }
  local has_markers = #lang.line > 0 or #lang.block > 0
  local pos = 1
  local len = #text
  while pos <= len do
    local nl = find(text, "\n", pos, true)
    local line
    if nl then
      line = sub(text, pos, nl - 1)
      pos = nl + 1
    else
      line = sub(text, pos)
      pos = len + 1
    end
    local kind
    if not has_markers then
      kind = find(line, "%S") and "code" or "blank"
    else
      kind = classify(line, lang, state)
    end
    if kind == "code" then
      code = code + 1
    elseif kind == "comment" then
      comment = comment + 1
    else
      blank = blank + 1
    end
  end
  return code, comment, blank
end

return M
