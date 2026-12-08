-- Language detection and comment syntax.
--
-- Each language has:
--   name  : shown in the window
--   line  : list of line-comment markers
--   block : list of { open, close } block-comment pairs
local M = {}

local C = { line = { "//" }, block = { { "/*", "*/" } } }
local HASH = { line = { "#" }, block = {} }
local NONE = { line = {}, block = {} }

local function lang(name, syntax)
  return { name = name, line = syntax.line, block = syntax.block }
end

local L = {
  c = lang("C", C),
  header = lang("C/C++ Header", C),
  cpp = lang("C++", C),
  csharp = lang("C#", C),
  java = lang("Java", C),
  kotlin = lang("Kotlin", C),
  scala = lang("Scala", C),
  groovy = lang("Groovy", C),
  swift = lang("Swift", C),
  objc = lang("Objective-C", C),
  go = lang("Go", C),
  rust = lang("Rust", C),
  zig = lang("Zig", { line = { "//" }, block = {} }),
  dart = lang("Dart", C),
  js = lang("JavaScript", C),
  jsx = lang("JSX", C),
  ts = lang("TypeScript", C),
  tsx = lang("TSX", C),
  vue = lang("Vue", { line = { "//" }, block = { { "<!--", "-->" }, { "/*", "*/" } } }),
  svelte = lang("Svelte", { line = { "//" }, block = { { "<!--", "-->" }, { "/*", "*/" } } }),
  astro = lang("Astro", { line = { "//" }, block = { { "<!--", "-->" }, { "/*", "*/" } } }),
  css = lang("CSS", { line = {}, block = { { "/*", "*/" } } }),
  scss = lang("SCSS", C),
  less = lang("Less", C),
  html = lang("HTML", { line = {}, block = { { "<!--", "-->" } } }),
  php = lang("PHP", { line = { "//", "#" }, block = { { "/*", "*/" } } }),
  proto = lang("Protobuf", C),
  solidity = lang("Solidity", C),
  gleam = lang("Gleam", { line = { "//" }, block = {} }),
  lua = lang("Lua", { line = { "--" }, block = { { "--[[", "]]" } } }),
  python = lang("Python", HASH),
  ruby = lang("Ruby", { line = { "#" }, block = { { "=begin", "=end" } } }),
  perl = lang("Perl", HASH),
  r = lang("R", HASH),
  julia = lang("Julia", { line = { "#" }, block = { { "#=", "=#" } } }),
  shell = lang("Shell", HASH),
  fish = lang("Fish", HASH),
  powershell = lang("PowerShell", { line = { "#" }, block = { { "<#", "#>" } } }),
  elixir = lang("Elixir", HASH),
  erlang = lang("Erlang", { line = { "%" }, block = {} }),
  haskell = lang("Haskell", { line = { "--" }, block = { { "{-", "-}" } } }),
  elm = lang("Elm", { line = { "--" }, block = { { "{-", "-}" } } }),
  ocaml = lang("OCaml", { line = {}, block = { { "(*", "*)" } } }),
  fsharp = lang("F#", { line = { "//" }, block = { { "(*", "*)" } } }),
  clojure = lang("Clojure", { line = { ";" }, block = {} }),
  lisp = lang("Lisp", { line = { ";" }, block = { { "#|", "|#" } } }),
  sql = lang("SQL", { line = { "--" }, block = { { "/*", "*/" } } }),
  vim = lang("Vim script", { line = { '"' }, block = {} }),
  nix = lang("Nix", { line = { "#" }, block = { { "/*", "*/" } } }),
  terraform = lang("Terraform", { line = { "#", "//" }, block = { { "/*", "*/" } } }),
  graphql = lang("GraphQL", HASH),
  make = lang("Makefile", HASH),
  cmake = lang("CMake", HASH),
  docker = lang("Dockerfile", HASH),
  just = lang("Justfile", HASH),
  tex = lang("TeX", { line = { "%" }, block = {} }),
  asm = lang("Assembly", { line = { ";", "#" }, block = {} }),
  handlebars = lang("Handlebars", { line = {}, block = { { "{{!--", "--}}" }, { "{{!", "}}" }, { "<!--", "-->" } } }),
  -- Non-code formats: detected so they can be excluded by name.
  json = lang("JSON", NONE),
  yaml = lang("YAML", HASH),
  toml = lang("TOML", HASH),
  markdown = lang("Markdown", NONE),
  text = lang("Text", NONE),
  xml = lang("XML", { line = {}, block = { { "<!--", "-->" } } }),
  svg = lang("SVG", { line = {}, block = { { "<!--", "-->" } } }),
  csv = lang("CSV", NONE),
}

local by_ext = {
  c = L.c, h = L.header, hh = L.header, hpp = L.header, hxx = L.header,
  cc = L.cpp, cpp = L.cpp, cxx = L.cpp, ["c++"] = L.cpp,
  cs = L.csharp, java = L.java, kt = L.kotlin, kts = L.kotlin, scala = L.scala, sc = L.scala,
  groovy = L.groovy, gradle = L.groovy, swift = L.swift, m = L.objc, mm = L.objc,
  go = L.go, rs = L.rust, zig = L.zig, dart = L.dart,
  js = L.js, mjs = L.js, cjs = L.js, jsx = L.jsx, ts = L.ts, mts = L.ts, cts = L.ts, tsx = L.tsx,
  vue = L.vue, svelte = L.svelte, astro = L.astro,
  css = L.css, scss = L.scss, sass = L.scss, less = L.less,
  html = L.html, htm = L.html, php = L.php, proto = L.proto, sol = L.solidity, gleam = L.gleam,
  lua = L.lua, py = L.python, pyi = L.python, rb = L.ruby, rake = L.ruby, pl = L.perl, pm = L.perl,
  r = L.r, jl = L.julia,
  sh = L.shell, bash = L.shell, zsh = L.shell, ksh = L.shell, fish = L.fish,
  ps1 = L.powershell, psm1 = L.powershell,
  ex = L.elixir, exs = L.elixir, erl = L.erlang, hrl = L.erlang,
  hs = L.haskell, elm = L.elm, ml = L.ocaml, mli = L.ocaml, fs = L.fsharp, fsx = L.fsharp,
  clj = L.clojure, cljs = L.clojure, cljc = L.clojure, edn = L.clojure,
  lisp = L.lisp, el = L.lisp, scm = L.lisp, rkt = L.lisp,
  sql = L.sql, vim = L.vim, nix = L.nix, tf = L.terraform, hcl = L.terraform,
  graphql = L.graphql, gql = L.graphql, cmake = L.cmake, mk = L.make, just = L.just,
  tex = L.tex, sty = L.tex, hbs = L.handlebars, handlebars = L.handlebars, asm = L.asm, s = L.asm,
  json = L.json, jsonc = L.json, json5 = L.json, yaml = L.yaml, yml = L.yaml, toml = L.toml,
  md = L.markdown, markdown = L.markdown, mdx = L.markdown, rst = L.text, txt = L.text,
  xml = L.xml, svg = L.svg, csv = L.csv, tsv = L.csv,
}

local by_name = {
  makefile = L.make, gnumakefile = L.make, ["cmakelists.txt"] = L.cmake,
  dockerfile = L.docker, containerfile = L.docker, justfile = L.just,
  rakefile = L.ruby, gemfile = L.ruby, ["build.gradle"] = L.groovy,
  [".bashrc"] = L.shell, [".bash_profile"] = L.shell, [".zshrc"] = L.shell, [".profile"] = L.shell,
}

-- Filetypes from vim.filetype.match that are not code, so they're not counted
-- when the fallback is used.
local skip_ft = {
  text = true, help = true, gitignore = true, gitattributes = true, gitconfig = true,
  gitcommit = true, editorconfig = true, conf = true, dosini = true, cfg = true,
  log = true, diff = true, git = true, ignore = true, env = true, dotenv = true,
  json = true, jsonc = true, json5 = true, yaml = true, toml = true, xml = true,
  markdown = true, csv = true, tsv = true, requirements = true, npmrc = true,
}

-- Cache for fallback detections, keyed by filetype.
local ft_cache = {}

--- Detect the language of a path (relative or absolute).
---@return table|nil { name, line, block }
function M.detect(path)
  local base = path:match("[^/]+$") or path
  local lower = base:lower()
  local l = by_name[lower]
  if l then
    return l
  end
  if lower:match("^dockerfile%.") or lower:match("%.dockerfile$") then
    return L.docker
  end
  local ext = lower:match("%.([^.]+)$")
  if ext and by_ext[ext] then
    return by_ext[ext]
  end
  -- Fallback: let Neovim guess. No comment rules are known for these.
  local ok, ft = pcall(vim.filetype.match, { filename = base })
  if ok and ft and ft ~= "" and not skip_ft[ft] then
    if not ft_cache[ft] then
      ft_cache[ft] = { name = ft:sub(1, 1):upper() .. ft:sub(2), line = {}, block = {} }
    end
    return ft_cache[ft]
  end
  return nil
end

return M
