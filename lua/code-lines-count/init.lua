local config = require("code-lines-count.config")
local files = require("code-lines-count.files")
local languages = require("code-lines-count.languages")
local counter = require("code-lines-count.counter")

local M = {}

local uv = vim.uv or vim.loop

-- Incremented on every run so a stale run stops when a new one starts.
local generation = 0

function M.setup(opts)
  config.setup(opts)
end

-- Counts one file. Returns nil if it should be skipped.
local function count_file(root, rel, opts, skip_lang)
  local lang = languages.detect(rel)
  if not lang or skip_lang[lang.name:lower()] then
    return nil
  end
  local abs = root .. "/" .. rel
  local stat = uv.fs_stat(abs)
  if not stat or stat.type ~= "file" or stat.size > opts.max_file_size then
    return nil
  end
  local f = io.open(abs, "rb")
  if not f then
    return nil
  end
  local text = f:read("*a") or ""
  f:close()
  -- Binary check: NUL byte in the first 8 KB.
  if text:sub(1, 8192):find("\0", 1, true) then
    return nil
  end
  local code, comment, blank = counter.count(text, lang)
  return { path = rel, lang = lang.name, code = code, comment = comment, blank = blank }
end

-- Counts all files. `yield(done, total)` is called every `batch` files when given.
local function count_all(root, list, opts, yield)
  local skip_lang = {}
  for _, name in ipairs(opts.exclude_languages or {}) do
    skip_lang[name:lower()] = true
  end
  local result = {
    root = root,
    totals = { code = 0, comment = 0, blank = 0, files = 0 },
    files = {},
  }
  local t = result.totals
  for i, rel in ipairs(list) do
    local entry = count_file(root, rel, opts, skip_lang)
    if entry then
      result.files[#result.files + 1] = entry
      t.code = t.code + entry.code
      t.comment = t.comment + entry.comment
      t.blank = t.blank + entry.blank
      t.files = t.files + 1
    end
    if yield and i % 200 == 0 then
      yield(i, #list)
    end
  end
  return result
end

--- Count synchronously and return the result table (handy for scripts and tests).
---@param path string|nil
function M.count_sync(path)
  local opts = config.options
  local root = files.root(path, opts.root_markers)
  local result
  files.list(root, { exclude = opts.exclude, sync = true }, function(list, source)
    result = count_all(root, list, opts)
    result.source = source
  end)
  return result
end

--- Count asynchronously, showing progress and then the result in the float.
---@param path string|nil
function M.run(path)
  local ui = require("code-lines-count.ui")
  local opts = config.options
  local root = files.root(path, opts.root_markers)
  generation = generation + 1
  local gen = generation

  ui.open(root, opts, {
    refresh = function()
      M.run(root)
    end,
    -- Window closed: stop any counting still in flight.
    cancel = function()
      if gen == generation then
        generation = generation + 1
      end
    end,
  })
  ui.progress("Listing files…")

  files.list(root, { exclude = opts.exclude }, function(list, source)
    if gen ~= generation then
      return
    end
    local co
    co = coroutine.create(function()
      local result = count_all(root, list, opts, function(done, total)
        ui.progress(("Counting… %d/%d files"):format(done, total), done, total)
        vim.schedule(function()
          if gen == generation and coroutine.status(co) == "suspended" then
            local ok, err = coroutine.resume(co)
            if not ok then
              vim.notify("code-lines-count: " .. tostring(err), vim.log.levels.ERROR)
            end
          end
        end)
        coroutine.yield()
      end)
      result.source = source
      if gen == generation then
        ui.show(result)
      end
    end)
    local ok, err = coroutine.resume(co)
    if not ok then
      vim.notify("code-lines-count: " .. tostring(err), vim.log.levels.ERROR)
    end
  end)
end

return M
