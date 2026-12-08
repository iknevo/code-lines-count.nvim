-- Run with: nvim -l tests/run.lua   (from the repo root)
local root = vim.fs.dirname(vim.fs.dirname(vim.fs.normalize(vim.fn.fnamemodify(arg[0], ":p"))))
vim.opt.rtp:prepend(root)

local counter = require("code-lines-count.counter")
local languages = require("code-lines-count.languages")
local files = require("code-lines-count.files")
local clc = require("code-lines-count")

local failures, passed = 0, 0

local function check(name, got, want)
  if vim.deep_equal(got, want) then
    passed = passed + 1
  else
    failures = failures + 1
    print(("FAIL %s\n  want %s\n  got  %s"):format(name, vim.inspect(want), vim.inspect(got)))
  end
end

local function read(path)
  local f = assert(io.open(path, "rb"))
  local s = f:read("*a")
  f:close()
  return s
end

local function count_fixture(name)
  local lang = assert(languages.detect(name), "no language for " .. name)
  local code, comment, blank = counter.count(read(root .. "/tests/fixtures/" .. name), lang)
  return { code = code, comment = comment, blank = blank }
end

-- Counter on fixtures ------------------------------------------------------
check("lua", count_fixture("sample.lua"), { code = 4, comment = 4, blank = 1 })
check("js", count_fixture("sample.js"), { code = 4, comment = 6, blank = 1 })
check("python", count_fixture("sample.py"), { code = 4, comment = 2, blank = 1 })
check("go", count_fixture("sample.go"), { code = 3, comment = 3, blank = 1 })
check("shell", count_fixture("sample.sh"), { code = 1, comment = 2, blank = 1 })

-- Counter edge cases --------------------------------------------------------
local function count(text, file)
  local c, m, b = counter.count(text, languages.detect(file))
  return { c, m, b }
end
check("no trailing newline", count("a = 1\nb = 2", "x.py"), { 2, 0, 0 })
check("CRLF", count("a = 1\r\n\r\n# c\r\n", "x.py"), { 1, 1, 1 })
check("empty file", count("", "x.py"), { 0, 0, 0 })
check("code after block close", count("/* a\n b */ x();\n", "x.c"), { 1, 1, 0 })
check("blank inside block", count("/*\n\n*/\n", "x.c"), { 0, 2, 1 })
check("julia block before line", count("#= a\nb =#\nx = 1\n", "x.jl"), { 1, 2, 0 })

-- Language detection -------------------------------------------------------
check("detect Makefile", languages.detect("sub/Makefile").name, "Makefile")
check("detect tsx", languages.detect("a/b.tsx").name, "TSX")
check("detect json", languages.detect("package.json").name, "JSON")
check("detect unknown", languages.detect("foo.zzzqqq"), nil)

-- File listing + exclusion (git and non-git) -------------------------------
local function write(path, text)
  vim.fn.mkdir(vim.fs.dirname(path), "p")
  local f = assert(io.open(path, "wb"))
  f:write(text)
  f:close()
end

local function make_project(dir)
  write(dir .. "/src/main.lua", "local a = 1\n-- c\nreturn a\n")
  write(dir .. "/src/util.js", "export const x = 1;\n")
  write(dir .. "/node_modules/pkg/index.js", "module.exports = 1;\n")
  write(dir .. "/dist/bundle.js", "var a=1;\n")
  write(dir .. "/app.min.js", "var a=1;\n")
  write(dir .. "/package.json", '{ "name": "x" }\n')
  write(dir .. "/package-lock.json", "{}\n")
  write(dir .. "/logo.lua", "x\0binary\n")
  write(dir .. "/.gitignore", "node_modules/\n")
end

local function paths(result)
  local list = {}
  for _, f in ipairs(result.files) do
    list[#list + 1] = f.path
  end
  table.sort(list)
  return list
end

local want_paths = { "src/main.lua", "src/util.js" }

local git_dir = vim.fn.tempname()
make_project(git_dir)
vim.system({ "git", "init", "-q" }, { cwd = git_dir }):wait()
local r = clc.count_sync(git_dir)
check("git source", r.source, "git")
check("git paths", paths(r), want_paths)
check("git totals", r.totals, { code = 3, comment = 1, blank = 0, files = 2 })

local plain_dir = vim.fn.tempname()
make_project(plain_dir)
r = clc.count_sync(plain_dir)
check("plain paths (" .. r.source .. ")", paths(r), want_paths)

-- Pure Lua walk fallback.
local walked = {}
local ok_walk = pcall(function()
  local saved = vim.fn.executable
  vim.fn.executable = function()
    return 0
  end
  files.list(plain_dir, { exclude = require("code-lines-count.config").options.exclude, sync = true }, function(list, source)
    walked = { list = list, source = source }
  end)
  vim.fn.executable = saved
end)
check("walk ran", ok_walk, true)
check("walk source", walked.source, "walk")
local walked_code = {}
for _, p in ipairs(walked.list or {}) do
  if not p:match("^node_modules/") and not p:match("^dist/") then
    walked_code[#walked_code + 1] = p
  end
end
check("walk excluded node_modules/dist", #walked_code, #(walked.list or {}))

-- Grouping -----------------------------------------------------------------
local group = require("code-lines-count.group")
local sample = {
  { path = "a/x.lua", lang = "Lua", code = 10, comment = 0, blank = 0 },
  { path = "a/b/y.lua", lang = "Lua", code = 5, comment = 0, blank = 0 },
  { path = "z.js", lang = "JavaScript", code = 20, comment = 0, blank = 0 },
}
local by_lang = group.by_language(sample)
check("by_language order", { by_lang[1].label, by_lang[2].label }, { "JavaScript", "Lua" })
check("by_language sum", by_lang[2].code, 15)
local top = group.by_directory(sample, "")
check("by_directory top", { top[1].label, top[2].label }, { "z.js", "a/" })
local sub = group.by_directory(sample, "a/")
check("by_directory a/", { sub[1].label, sub[2].label, sub[2].key }, { "x.lua", "b/", "a/b/" })

local chain = {
  { path = "apps/web/src/a.ts", lang = "TypeScript", code = 3, comment = 0, blank = 0 },
  { path = "apps/web/src/b/c.ts", lang = "TypeScript", code = 2, comment = 0, blank = 0 },
  { path = "apps/web/src2.ts", lang = "TypeScript", code = 1, comment = 0, blank = 0 },
  { path = "lib/x.ts", lang = "TypeScript", code = 1, comment = 0, blank = 0 },
}
local collapsed = group.by_directory(chain, "")
check("collapse chain", { collapsed[1].label, collapsed[1].key }, { "apps/web/", "apps/web/" })
check("collapse leaf dir", { collapsed[2].label, collapsed[2].key }, { "lib/", "lib/" })
local inner = group.by_directory(chain, "apps/web/")
check("inside collapsed", { inner[1].label, inner[2].label }, { "src/", "src2.ts" })
check("detect hbs", languages.detect("a.hbs").name, "Handlebars")
check("fallback skips env", languages.detect(".env"), nil)

vim.fn.delete(git_dir, "rf")
vim.fn.delete(plain_dir, "rf")

print(("%d passed, %d failed"):format(passed, failures))
os.exit(failures == 0 and 0 or 1)
