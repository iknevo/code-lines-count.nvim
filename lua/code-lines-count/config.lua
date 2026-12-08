local M = {}

---@class CodeLinesConfig
M.defaults = {
  -- Markers used to find the project root (walking up from cwd).
  root_markers = { ".git" },
  -- Lua patterns matched against paths relative to the root. Any match = skipped.
  -- These apply on top of .gitignore, so they catch vendored/generated files
  -- that are committed anyway.
  exclude = {
    "^node_modules/", "/node_modules/",
    "^vendor/", "/vendor/",
    "^dist/", "/dist/",
    "^build/", "/build/",
    "^target/", "/target/",
    "^%.venv/", "/%.venv/",
    "^venv/", "/venv/",
    "__pycache__/",
    "^%.git/",
    "%.min%.js$", "%.min%.css$", "%.map$",
    "package%-lock%.json$", "pnpm%-lock%.yaml$", "yarn%.lock$", "bun%.lockb?$",
    "Cargo%.lock$", "go%.sum$", "poetry%.lock$", "Gemfile%.lock$",
    "composer%.lock$", "lazy%-lock%.json$", "flake%.lock$",
  },
  -- Languages (as shown in the window) that are not counted.
  exclude_languages = { "JSON", "YAML", "TOML", "Markdown", "Text", "XML", "SVG", "CSV" },
  -- Files larger than this (bytes) are skipped.
  max_file_size = 1024 * 1024,
  window = {
    width = 80, -- columns, or a fraction of the editor width if <= 1
    height = 0.7, -- max fraction of the editor height
    border = "rounded",
  },
  -- Nerd Font icons (file icons come from mini.icons / nvim-web-devicons if installed).
  icons = true,
  -- "language" or "directory"
  default_view = "language",
}

M.options = vim.deepcopy(M.defaults)

function M.setup(opts)
  M.options = vim.tbl_deep_extend("force", vim.deepcopy(M.defaults), opts or {})
  -- Lists should replace, not merge index-by-index.
  if opts then
    for _, key in ipairs({ "root_markers", "exclude", "exclude_languages" }) do
      if opts[key] then
        M.options[key] = vim.deepcopy(opts[key])
      end
    end
  end
end

return M
