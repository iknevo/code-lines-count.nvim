-- Turns a flat list of counted files into rows for each view.
-- A row is { kind = "lang"|"dir"|"file", key, label, files, code, comment, blank }.
local M = {}

local function sort_rows(rows)
  table.sort(rows, function(a, b)
    if a.code ~= b.code then
      return a.code > b.code
    end
    return a.label < b.label
  end)
  return rows
end

local function add(row, f)
  row.files = row.files + 1
  row.code = row.code + f.code
  row.comment = row.comment + f.comment
  row.blank = row.blank + f.blank
end

local function file_row(f, label)
  return {
    kind = "file",
    key = f.path,
    label = label,
    files = 1,
    code = f.code,
    comment = f.comment,
    blank = f.blank,
  }
end

--- One row per language.
function M.by_language(files)
  local map, rows = {}, {}
  for _, f in ipairs(files) do
    local row = map[f.lang]
    if not row then
      row = { kind = "lang", key = f.lang, label = f.lang, files = 0, code = 0, comment = 0, blank = 0 }
      map[f.lang] = row
      rows[#rows + 1] = row
    end
    add(row, f)
  end
  return sort_rows(rows)
end

--- One row per file of language `lang`.
function M.language_files(files, lang)
  local rows = {}
  for _, f in ipairs(files) do
    if f.lang == lang then
      rows[#rows + 1] = file_row(f, f.path)
    end
  end
  return sort_rows(rows)
end

--- Deepest directory under `prefix` that contains every file below `prefix`
--- (so a chain of single-child directories can be shown as one row).
function M.common_dir(files, prefix)
  local common
  local plen = #prefix
  for _, f in ipairs(files) do
    if f.path:sub(1, plen) == prefix then
      local dir = f.path:match("^(.*/)") or ""
      if not common then
        common = dir
      else
        local i = 1
        local n = math.min(#common, #dir)
        while i <= n and common:byte(i) == dir:byte(i) do
          i = i + 1
        end
        common = common:sub(1, i - 1)
      end
    end
  end
  -- Cut back to a whole segment.
  common = (common or prefix):match("^(.*/)") or prefix
  if #common < plen then
    return prefix
  end
  return common
end

--- Direct children (subdirectories and files) of directory `prefix` ("" or "src/lua/").
function M.by_directory(files, prefix)
  local map, rows = {}, {}
  local plen = #prefix
  for _, f in ipairs(files) do
    if f.path:sub(1, plen) == prefix then
      local rest = f.path:sub(plen + 1)
      local dir = rest:match("^([^/]+)/")
      if dir then
        local row = map[dir]
        if not row then
          row = {
            kind = "dir",
            key = prefix .. dir .. "/",
            label = dir .. "/",
            files = 0,
            code = 0,
            comment = 0,
            blank = 0,
          }
          map[dir] = row
          rows[#rows + 1] = row
        end
        add(row, f)
      else
        rows[#rows + 1] = file_row(f, rest)
      end
    end
  end
  for _, row in ipairs(rows) do
    if row.kind == "dir" then
      local key = M.common_dir(files, row.key)
      row.label = row.label .. key:sub(#row.key + 1)
      row.key = key
    end
  end
  return sort_rows(rows)
end

return M
