# code-lines-count.nvim

Count the **actual** lines of code in your project: no blank lines, no comments, no `node_modules`, build output, or lockfiles. The results open in a floating window, broken down by language or by directory.

![code-lines-count.nvim demo](assets/demo.gif)

## Requirements

- Neovim 0.10+
- A [Nerd Font](https://www.nerdfonts.com/) for icons (or set `icons = false`)
- Recommended: `git`. Outside a git repo, `rg` or `fd` are used, and as a last resort a pure Lua directory walk.

## Install

lazy.nvim:

```lua
{
  "iknevo/code-lines-count.nvim",
  cmd = "CodeLines",
  opts = {},
}
```

You don't have to call `setup()`. The `:CodeLines` command is always available.

## Usage

| Command | |
| --- | --- |
| `:CodeLines` | Count the project of the current working directory (its git root, or the cwd itself) |
| `:CodeLines {dir}` | Count a specific directory |

Keys in the window:

| Key | Action |
| --- | --- |
| `<Tab>` | Switch between language and directory views |
| `<CR>` / `l` | Drill into a language or directory, or open a file |
| `<BS>` / `-` / `h` | Go back up |
| `r` | Recount |
| `q` / `<Esc>` | Close |

From Lua, `require("code-lines-count").count_sync(path)` returns the raw result table: `{ root, source, totals, files }`.

## What gets counted

1. **Files.** In a git repo, the files come from `git ls-files --cached --others --exclude-standard`: tracked files plus new files that aren't ignored. Everything in `.gitignore` is skipped automatically. On top of that, the `exclude` patterns drop vendored or generated files even if they're committed: `node_modules/`, `dist/`, `build/`, `vendor/`, `target/`, `.venv/`, lockfiles and `*.min.js`.
2. **Languages.** About 60 languages are recognized by extension or filename. Others fall back to Neovim's filetype detection. Data and docs formats (JSON, YAML, TOML, Markdown...) are skipped by default.
3. **Lines.** Each line is classified as one of:
   - **code:** contains code, including code followed by a trailing comment. This is the main number.
   - **comment:** only comment text (line comments, or lines inside a block comment).
   - **blank:** whitespace only.

Files over `max_file_size` and binary files (containing a NUL byte) are skipped.

### Limitations

- Comment markers inside strings aren't recognized as strings. For example, `"/*"` in a JS string opens a block comment. `cloc` makes the same tradeoff.
- Python docstrings count as code.
- Languages found only through the filetype fallback have no comment rules, so all their non-blank lines count as code.

## Configuration

These are the defaults:

```lua
require("code-lines-count").setup({
  root_markers = { ".git" },
  -- Lua patterns matched against root-relative paths. Replaces the default list.
  exclude = {
    "^node_modules/", "/node_modules/", "^vendor/", "/vendor/", "^dist/", "/dist/",
    "^build/", "/build/", "^target/", "/target/", "^%.venv/", "/%.venv/",
    "^venv/", "/venv/", "__pycache__/", "^%.git/",
    "%.min%.js$", "%.min%.css$", "%.map$",
    "package%-lock%.json$", "pnpm%-lock%.yaml$", "yarn%.lock$", "bun%.lockb?$",
    "Cargo%.lock$", "go%.sum$", "poetry%.lock$", "Gemfile%.lock$",
    "composer%.lock$", "lazy%-lock%.json$", "flake%.lock$",
  },
  -- Language names (as shown in the window) that are not counted.
  exclude_languages = { "JSON", "YAML", "TOML", "Markdown", "Text", "XML", "SVG", "CSV" },
  max_file_size = 1024 * 1024,
  -- width: columns, or a fraction of the editor width if <= 1
  window = { width = 80, height = 0.7, border = "rounded" },
  -- Nerd Font icons; file icons come from mini.icons / nvim-web-devicons if installed
  icons = true,
  default_view = "language", -- or "directory"
})
```

To add patterns while keeping the defaults:

```lua
local defaults = require("code-lines-count.config").defaults.exclude
require("code-lines-count").setup({
  exclude = vim.list_extend(vim.deepcopy(defaults), { "^generated/", "%.pb%.go$" }),
})
```
