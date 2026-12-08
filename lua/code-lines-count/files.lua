-- Project root detection and file listing.
local M = {}

local uv = vim.uv or vim.loop

--- Resolve the project root.
---@param path string|nil explicit path (from :CodeLines {path})
---@param markers string[]
function M.root(path, markers)
  if path and path ~= "" then
    local abs = vim.fs.normalize(vim.fn.fnamemodify(vim.fn.expand(path), ":p"))
    return (abs:gsub("(.)/$", "%1"))
  end
  local cwd = uv.cwd()
  return vim.fs.root(cwd, markers) or cwd
end

local function split(out, sep)
  local list = {}
  for item in (out or ""):gmatch("[^" .. sep .. "]+") do
    list[#list + 1] = item
  end
  return list
end

-- Runs `cmd` in `cwd` and calls `cb(result)` (async on the main loop, or sync).
local function exec(cmd, cwd, sync, cb)
  if sync then
    cb(vim.system(cmd, { cwd = cwd, text = true }):wait())
  else
    vim.system(cmd, { cwd = cwd, text = true }, vim.schedule_wrap(cb))
  end
end

local function is_excluded(rel, patterns)
  for _, p in ipairs(patterns) do
    if rel:find(p) then
      return true
    end
  end
  return false
end

-- Pure Lua walk, for when no git/rg/fd is around.
local function walk(root, patterns)
  local list = {}
  local ok = pcall(function()
    for name, type in
      vim.fs.dir(root, {
        depth = math.huge,
        skip = function(dir)
          return dir ~= ".git" and not dir:match("/%.git$") and not is_excluded(dir .. "/", patterns)
        end,
      })
    do
      if type == "file" then
        list[#list + 1] = name
      end
    end
  end)
  return ok and list or {}
end

--- List candidate files under `root`, relative to it, with `exclude` patterns applied.
---@param root string
---@param opts { exclude: string[], sync?: boolean }
---@param cb fun(files: string[], source: string)
function M.list(root, opts, cb)
  local patterns = opts.exclude or {}
  local function done(files, source)
    local kept = {}
    for _, rel in ipairs(files) do
      rel = rel:gsub("^%./", "")
      if not is_excluded(rel, patterns) then
        kept[#kept + 1] = rel
      end
    end
    cb(kept, source)
  end

  -- Candidate sources, tried in order. Each returns true if it handled the request.
  local sources = {}
  if vim.fn.executable("git") == 1 then
    sources[#sources + 1] = function(next)
      exec({ "git", "ls-files", "-z", "--cached", "--others", "--exclude-standard" }, root, opts.sync, function(r)
        if r.code == 0 then
          done(split(r.stdout, "%z"), "git")
        else
          next()
        end
      end)
    end
  end
  if vim.fn.executable("rg") == 1 then
    sources[#sources + 1] = function(next)
      exec({ "rg", "--files", "--hidden", "-g", "!.git" }, root, opts.sync, function(r)
        -- rg exits 1 when it finds no files; that's still a valid answer.
        if r.code == 0 or r.code == 1 then
          done(split(r.stdout, "\n"), "rg")
        else
          next()
        end
      end)
    end
  end
  if vim.fn.executable("fd") == 1 then
    sources[#sources + 1] = function(next)
      exec({ "fd", "--type", "f", "--hidden", "--exclude", ".git" }, root, opts.sync, function(r)
        if r.code == 0 then
          done(split(r.stdout, "\n"), "fd")
        else
          next()
        end
      end)
    end
  end
  sources[#sources + 1] = function()
    done(walk(root, patterns), "walk")
  end

  local i = 0
  local function next()
    i = i + 1
    sources[i](next)
  end
  next()
end

return M
