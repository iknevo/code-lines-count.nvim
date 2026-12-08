-- The floating results window.
local group = require("code-lines-count.group")

local M = {}

local api = vim.api
local ns = api.nvim_create_namespace("code-lines-count")

local PAD = 2 -- left/right padding inside the window
local ROW_BAR = 12 -- width of the per-row bar

-- Window state. One window at a time.
local S = {
  buf = nil,
  win = nil,
  prev_win = nil,
  root = nil,
  opts = nil,
  actions = nil,
  result = nil,
  status = nil, -- { msg, done, total } while working
  view = "language",
  stack = {}, -- pages: { kind = "language" | "lang_files" | "dir", lang?, prefix?, rows?, cursor? }
  row_at = {}, -- line number -> row
  first_row = nil,
  last_row = nil,
  ncolors = 8,
}

---------------------------------------------------------------------------
-- Highlights: derived from the current colorscheme so it always fits.
---------------------------------------------------------------------------

-- Syntax groups whose foregrounds make up the series palette, in order.
local PALETTE_SOURCES = {
  "Function", "String", "Keyword", "Constant", "Type", "Special", "DiagnosticError", "Identifier",
}
local FALLBACK_COLORS = {
  0x7aa2f7, 0x9ece6a, 0xbb9af7, 0xff9e64, 0xe0af68, 0x7dcfff, 0xf7768e, 0x73daca,
}

local function hl_attr(name, attr)
  local ok, hl = pcall(api.nvim_get_hl, 0, { name = name, link = false })
  return ok and hl and hl[attr] or nil
end

local function set_highlights()
  local function set(name, val)
    val.default = true
    api.nvim_set_hl(0, name, val)
  end

  local normal_fg = hl_attr("NormalFloat", "fg") or hl_attr("Normal", "fg")
  local colors, seen = {}, { [normal_fg or -1] = true }
  for _, name in ipairs(PALETTE_SOURCES) do
    local fg = hl_attr(name, "fg")
    if fg and not seen[fg] then
      seen[fg] = true
      colors[#colors + 1] = fg
    end
  end
  for _, c in ipairs(FALLBACK_COLORS) do
    if #colors >= 8 then
      break
    end
    if not seen[c] then
      seen[c] = true
      colors[#colors + 1] = c
    end
  end
  S.ncolors = math.min(#colors, 8)
  for i = 1, S.ncolors do
    set("CodeLinesColor" .. i, { fg = colors[i] })
  end

  local muted = hl_attr("Comment", "fg")
  local accent = hl_attr("Title", "fg") or colors[1]
  local subtle = hl_attr("FloatBorder", "fg") or hl_attr("NonText", "fg") or muted

  set("CodeLinesNormal", { link = "NormalFloat" })
  set("CodeLinesBorder", { link = "FloatBorder" })
  set("CodeLinesTitle", { fg = accent, bold = true })
  set("CodeLinesCursorLine", { link = "CursorLine" })
  set("CodeLinesRoot", { link = "Directory" })
  set("CodeLinesTotal", { fg = accent, bold = true })
  set("CodeLinesText", { fg = normal_fg })
  set("CodeLinesNumber", { fg = normal_fg, bold = true })
  set("CodeLinesMuted", { fg = muted, italic = false })
  set("CodeLinesSubtle", { fg = subtle })
  set("CodeLinesOther", { fg = muted })
  set("CodeLinesKey", { link = "Special" })
  set("CodeLinesTabActive", {
    fg = accent,
    bg = hl_attr("Visual", "bg") or hl_attr("CursorLine", "bg"),
    bold = true,
  })
  set("CodeLinesTabInactive", { fg = muted })
end

local augroup = api.nvim_create_augroup("code-lines-count", { clear = true })
api.nvim_create_autocmd("ColorScheme", { group = augroup, callback = set_highlights })

---------------------------------------------------------------------------
-- Text helpers
---------------------------------------------------------------------------

local function commas(n)
  local s = tostring(n):reverse():gsub("(%d%d%d)", "%1,"):reverse()
  return (s:gsub("^,", ""))
end

local function plural(n, word)
  return commas(n) .. " " .. word .. (n == 1 and "" or "s")
end

local dw = vim.fn.strdisplaywidth

local function lpad(s, w)
  return string.rep(" ", math.max(0, w - dw(s))) .. s
end

-- Pad or truncate `s` to display width `w`. `keep_end` truncates from the left (paths).
local function fit(s, w, keep_end)
  local width = dw(s)
  if width <= w then
    return s .. string.rep(" ", w - width)
  end
  local n = vim.fn.strchars(s)
  if keep_end then
    s = "…" .. vim.fn.strcharpart(s, n - (w - 1))
  else
    s = vim.fn.strcharpart(s, 0, w - 1) .. "…"
  end
  return s .. string.rep(" ", math.max(0, w - dw(s)))
end

-- A line built from segments { text, hl_group? }.
local function line(segments)
  local parts, hls, col = {}, {}, 0
  for _, seg in ipairs(segments) do
    if seg[2] then
      hls[#hls + 1] = { col, col + #seg[1], seg[2] }
    end
    parts[#parts + 1] = seg[1]
    col = col + #seg[1]
  end
  return { text = table.concat(parts), hls = hls }
end

local function seg_width(segs)
  local w = 0
  for _, s in ipairs(segs) do
    w = w + dw(s[1])
  end
  return w
end

-- Left segments, then right segments flush against the right padding.
local function line_lr(left, right, width)
  local gap = width - PAD - seg_width(left) - seg_width(right)
  local segs = vim.list_extend({}, left)
  segs[#segs + 1] = { string.rep(" ", math.max(1, gap)) }
  vim.list_extend(segs, right)
  return line(segs)
end

local BLANK = { text = "", hls = {} }

local function icon(name)
  if S.opts.icons == false then
    return ({ root = "", source = "", lang = "●", dir = "▸", file = "•", lang_tab = "", dir_tab = "", count = "" })[name]
  end
  return ({
    root = "󰉋 ",
    source = "󰊢 ",
    lang = "●",
    dir = "󰉋",
    file = "",
    lang_tab = "󰗊 ",
    dir_tab = "󰉓 ",
    count = "󰔟 ",
  })[name]
end

-- File icon from mini.icons / nvim-web-devicons when available.
local function file_icon(path)
  if S.opts.icons == false then
    return icon("file")
  end
  if _G.MiniIcons then
    local ok, glyph = pcall(_G.MiniIcons.get, "file", path)
    if ok and glyph then
      return glyph
    end
  end
  local ok, devicons = pcall(require, "nvim-web-devicons")
  if ok then
    local name = path:match("[^/]+$") or path
    local glyph = devicons.get_icon(name, name:match("%.([^.]+)$"), { default = true })
    if glyph then
      return glyph
    end
  end
  return icon("file")
end

local function color_for(rank)
  if rank <= S.ncolors then
    return "CodeLinesColor" .. rank
  end
  return "CodeLinesOther"
end

---------------------------------------------------------------------------
-- Pages
---------------------------------------------------------------------------

local function win_width()
  local cols = vim.o.columns
  local w = S.opts.window.width
  if w <= 1 then
    w = math.floor(cols * w)
  end
  return math.max(40, math.min(w, cols - 4))
end

local function root_page()
  if S.view == "directory" then
    return { kind = "dir", prefix = "" }
  end
  return { kind = "language" }
end

local function page_rows(page)
  if not page.rows then
    local files = S.result.files
    if page.kind == "language" then
      page.rows = group.by_language(files)
    elseif page.kind == "lang_files" then
      page.rows = group.language_files(files, page.lang)
    else
      page.rows = group.by_directory(files, page.prefix)
    end
  end
  return page.rows
end

-- Breadcrumb pieces for the current page, e.g. { "lua", "plugins" }.
local function crumbs()
  local page = S.stack[#S.stack]
  if page.kind == "lang_files" then
    return { page.lang }
  elseif page.kind == "dir" and page.prefix ~= "" then
    return vim.split(page.prefix:gsub("/$", ""), "/", { plain = true })
  end
  return {}
end

---------------------------------------------------------------------------
-- Rendering
---------------------------------------------------------------------------

-- Languages of the whole project, ranked (cached per result).
local function language_rows()
  if not S.result._languages then
    S.result._languages = group.by_language(S.result.files)
  end
  return S.result._languages
end

local function language_color(name)
  for i, r in ipairs(language_rows()) do
    if r.key == name then
      return color_for(i)
    end
  end
  return "CodeLinesOther"
end

-- Shortens a directory path to width `w`, keeping its first segments and the
-- last one: "apps/nextjs-app/src/components/layouts" -> "apps/nextjs-app/…/layouts".
local function shorten_dir(dir, w)
  if w < 2 then
    return ""
  end
  if dw(dir) <= w then
    return dir
  end
  local parts = vim.split(dir, "/", { plain = true })
  local last = parts[#parts]
  local candidates = {}
  if #parts > 3 then
    candidates[#candidates + 1] = parts[1] .. "/" .. parts[2] .. "/…/" .. last
  end
  if #parts > 2 then
    -- The second segment often tells monorepo packages apart (apps/<name>/...).
    candidates[#candidates + 1] = "…/" .. parts[2] .. "/…/" .. last
    candidates[#candidates + 1] = parts[1] .. "/…/" .. last
  end
  candidates[#candidates + 1] = "…/" .. last
  for _, c in ipairs(candidates) do
    if dw(c) <= w then
      return c
    end
  end
  return vim.fn.strcharpart(last, 0, w - 1) .. "…"
end

-- Label segments for a row, padded to display width `w`.
-- Files with a directory show the name first and the directory dimmed after it.
local function label_segments(r, w)
  if r.kind ~= "file" or not r.label:find("/") then
    local hl = r.kind == "dir" and "CodeLinesRoot" or "CodeLinesText"
    return { { fit(r.label, w, r.kind == "file"), hl } }
  end
  local dir, name = r.label:match("^(.*)/([^/]+)$")
  if dw(name) >= w - 3 then
    return { { fit(name, w), "CodeLinesText" } }
  end
  local d = shorten_dir(dir, w - dw(name) - 2)
  local used = dw(name) + 2 + dw(d)
  return {
    { name, "CodeLinesText" },
    { "  " },
    { d, "CodeLinesMuted" },
    { string.rep(" ", math.max(0, w - used)) },
  }
end

local function tabs_line(width)
  local lang_active = S.view == "language"
  local left = {
    { string.rep(" ", PAD) },
    { " " .. icon("lang_tab") .. "Languages ", lang_active and "CodeLinesTabActive" or "CodeLinesTabInactive" },
    { " " },
    { " " .. icon("dir_tab") .. "Directories ", lang_active and "CodeLinesTabInactive" or "CodeLinesTabActive" },
  }
  local parts = crumbs()
  if #parts == 0 then
    return line(left)
  end
  -- Breadcrumb on the right: "‹ lua › plugins"
  local right = { { "‹ ", "CodeLinesKey" } }
  local room = width - PAD - seg_width(left) - 4
  local text = table.concat(parts, " › ")
  if dw(text) > room then
    text = "…" .. vim.fn.strcharpart(text, vim.fn.strchars(text) - (room - 1))
  end
  right[#right + 1] = { text, "CodeLinesText" }
  return line_lr(left, right, width)
end

local function build_lines(width)
  local inner = width - 2 * PAD
  local pad = string.rep(" ", PAD)
  local L = { BLANK }

  -- Root + source.
  local root_text = vim.fn.fnamemodify(S.root, ":~")
  local source = S.result and S.result.source
  local right = source and { { icon("source") .. source, "CodeLinesMuted" } } or {}
  local room = inner - seg_width(right) - 3 - dw(icon("root"))
  if dw(root_text) > room then
    root_text = "…" .. vim.fn.strcharpart(root_text, vim.fn.strchars(root_text) - (room - 1))
  end
  L[#L + 1] = line_lr({ { pad }, { icon("root") .. root_text, "CodeLinesRoot" } }, right, width)
  L[#L + 1] = BLANK

  -- Still working: show progress.
  if S.status or not S.result then
    local st = S.status or { msg = "" }
    L[#L + 1] = line({ { pad }, { icon("count") .. st.msg, "CodeLinesMuted" } })
    L[#L + 1] = BLANK
    local filled = 0
    if st.total and st.total > 0 then
      filled = math.floor(st.done / st.total * inner)
    end
    L[#L + 1] = line({
      { pad },
      { string.rep("▀", filled), "CodeLinesColor1" },
      { string.rep("▀", inner - filled), "CodeLinesSubtle" },
    })
    L[#L + 1] = BLANK
    return L
  end

  -- Totals.
  local t = S.result.totals
  L[#L + 1] = line({ { pad }, { commas(t.code), "CodeLinesTotal" }, { "  lines of code", "CodeLinesText" } })
  L[#L + 1] = line({
    { pad },
    { commas(t.files), "CodeLinesText" },
    { (t.files == 1 and " file" or " files") .. "  ·  ", "CodeLinesMuted" },
    { commas(t.comment), "CodeLinesText" },
    { " comments  ·  ", "CodeLinesMuted" },
    { commas(t.blank), "CodeLinesText" },
    { " blanks", "CodeLinesMuted" },
  })
  L[#L + 1] = BLANK

  local page = S.stack[#S.stack]
  local rows = page_rows(page)
  local sum, max = 0, 0
  for _, r in ipairs(rows) do
    sum = sum + r.code
    max = math.max(max, r.code)
  end

  -- In a language's file list, every row takes the language's color.
  local row_color = color_for
  if page.kind == "lang_files" then
    local hl = language_color(page.lang)
    row_color = function()
      return hl
    end
  end
  L[#L + 1] = tabs_line(width)
  L[#L + 1] = line({ { pad }, { string.rep("─", inner), "CodeLinesSubtle" } })

  if #rows == 0 then
    L[#L + 1] = BLANK
    L[#L + 1] = line({ { pad }, { "No code files found.", "CodeLinesMuted" } })
    L[#L + 1] = BLANK
    return L
  end

  -- Rows: icon  name  files  code  bar  pct
  local files_w, code_w, pct_w = 10, 9, 6
  -- The per-row bar shrinks, then disappears, on narrow screens.
  local bar_w = inner >= 66 and ROW_BAR or inner >= 56 and 6 or 0
  local name_w = math.max(8, inner - 2 - files_w - code_w - (bar_w > 0 and bar_w + 2 or 0) - 1 - pct_w)
  S.first_row = #L + 1
  for i, r in ipairs(rows) do
    local color = row_color(i)
    local glyph = r.kind == "lang" and icon("lang") or r.kind == "dir" and icon("dir") or file_icon(r.key)
    local pct = sum > 0 and r.code * 100 / sum or 0
    local pct_text = pct >= 10 and ("%d%%"):format(math.floor(pct + 0.5)) or ("%.1f%%"):format(pct)
    local filled = max > 0 and math.floor(r.code / max * bar_w + 0.5) or 0
    if r.code > 0 and filled == 0 then
      filled = 1
    end
    local segs = {
      { pad },
      { glyph, color },
      { " " .. string.rep(" ", math.max(0, 1 - dw(glyph))) },
    }
    -- File rows have no "N files" column, so their label gets that space too.
    local is_file = r.kind == "file"
    vim.list_extend(segs, label_segments(r, name_w + (is_file and files_w or 0)))
    if not is_file then
      segs[#segs + 1] = { lpad(plural(r.files, "file"), files_w), "CodeLinesMuted" }
    end
    vim.list_extend(segs, {
      { lpad(commas(r.code), code_w), "CodeLinesNumber" },
    })
    if bar_w > 0 then
      vim.list_extend(segs, {
        { "  " },
        { string.rep("━", filled), color },
        { string.rep("━", bar_w - filled), "CodeLinesSubtle" },
      })
    end
    vim.list_extend(segs, {
      { " " },
      { lpad(pct_text, pct_w), "CodeLinesMuted" },
    })
    local l = line(segs)
    l.row = r
    L[#L + 1] = l
  end
  S.last_row = #L
  L[#L + 1] = BLANK
  return L
end

local function footer()
  local keys = {
    { "Tab", "view" },
    { "Enter", "open" },
    { "BS", "back" },
    { "r", "refresh" },
    { "q", "close" },
  }
  local chunks = { { " " } }
  for i, k in ipairs(keys) do
    chunks[#chunks + 1] = { k[1], "CodeLinesKey" }
    chunks[#chunks + 1] = { " " .. k[2] .. (i < #keys and "   " or " "), "CodeLinesMuted" }
  end
  return chunks
end

local function render()
  if not (S.win and api.nvim_win_is_valid(S.win)) then
    return
  end
  set_highlights()
  local width = win_width()
  S.first_row, S.last_row = nil, nil
  local L = build_lines(width)

  local text = {}
  S.row_at = {}
  for i, l in ipairs(L) do
    text[i] = l.text
    if l.row then
      S.row_at[i] = l.row
    end
  end

  vim.bo[S.buf].modifiable = true
  api.nvim_buf_set_lines(S.buf, 0, -1, false, text)
  vim.bo[S.buf].modifiable = false
  api.nvim_buf_clear_namespace(S.buf, ns, 0, -1)
  for i, l in ipairs(L) do
    for _, h in ipairs(l.hls) do
      api.nvim_buf_set_extmark(S.buf, ns, i - 1, h[1], { end_col = h[2], hl_group = h[3] })
    end
  end

  local max_h = math.max(5, math.floor(vim.o.lines * S.opts.window.height))
  local height = math.min(#L, max_h)
  api.nvim_win_set_config(S.win, {
    relative = "editor",
    width = width,
    height = height,
    row = math.floor((vim.o.lines - height) / 2) - 1,
    col = math.floor((vim.o.columns - width) / 2),
  })

  local page = S.stack[#S.stack]
  local target = (page and page.cursor) or S.first_row or 1
  api.nvim_win_call(S.win, function()
    -- Keep the header in view when the list is long.
    vim.fn.winrestview({ topline = 1 })
  end)
  api.nvim_win_set_cursor(S.win, { math.min(target, #L), 0 })
end

---------------------------------------------------------------------------
-- Actions
---------------------------------------------------------------------------

function M.close()
  local win = S.win
  S.win = nil
  if win and api.nvim_win_is_valid(win) then
    api.nvim_win_close(win, true)
  end
  if S.actions and S.actions.cancel then
    S.actions.cancel()
  end
end

local function current_row()
  local lnum = api.nvim_win_get_cursor(S.win)[1]
  return S.row_at[lnum], lnum
end

local function open_file(rel)
  local abs = S.root .. "/" .. rel
  local prev = S.prev_win
  M.close()
  if prev and api.nvim_win_is_valid(prev) then
    api.nvim_set_current_win(prev)
  end
  vim.cmd.edit(vim.fn.fnameescape(abs))
end

local function select()
  if S.status or not S.result then
    return
  end
  local row, lnum = current_row()
  if not row then
    return
  end
  S.stack[#S.stack].cursor = lnum
  if row.kind == "lang" then
    S.stack[#S.stack + 1] = { kind = "lang_files", lang = row.key }
  elseif row.kind == "dir" then
    S.stack[#S.stack + 1] = { kind = "dir", prefix = row.key }
  else
    return open_file(row.key)
  end
  render()
end

local function back()
  if #S.stack > 1 then
    S.stack[#S.stack] = nil
    render()
  end
end

local function toggle()
  S.view = S.view == "language" and "directory" or "language"
  S.stack = { root_page() }
  render()
end

local function setup_buffer(buf)
  local function map(lhs, fn)
    vim.keymap.set("n", lhs, fn, { buffer = buf, nowait = true, silent = true })
  end
  map("q", M.close)
  map("<Esc>", M.close)
  map("<Tab>", toggle)
  map("<S-Tab>", toggle)
  map("<CR>", select)
  map("l", select)
  map("<BS>", back)
  map("-", back)
  map("h", back)
  map("r", function()
    if S.actions and S.actions.refresh then
      S.actions.refresh()
    end
  end)

  api.nvim_create_autocmd("BufLeave", {
    buffer = buf,
    once = true,
    callback = function()
      vim.schedule(M.close)
    end,
  })
  -- Keep the cursor on the table rows.
  api.nvim_create_autocmd("CursorMoved", {
    buffer = buf,
    callback = function()
      if not (S.first_row and S.win and api.nvim_win_is_valid(S.win)) then
        return
      end
      local lnum = api.nvim_win_get_cursor(S.win)[1]
      local clamped = math.max(S.first_row, math.min(lnum, S.last_row or lnum))
      if clamped ~= lnum then
        api.nvim_win_set_cursor(S.win, { clamped, 0 })
      end
    end,
  })
end

--- Open (or reuse) the window for `root`.
function M.open(root, opts, actions)
  local reuse = S.win and api.nvim_win_is_valid(S.win)
  if not reuse or S.root ~= root then
    S.view = opts.default_view == "directory" and "directory" or "language"
    S.stack = { root_page() }
  end
  S.root, S.opts, S.actions = root, opts, actions
  S.result = nil
  S.status = nil
  set_highlights()
  if reuse then
    return
  end

  S.prev_win = api.nvim_get_current_win()
  S.buf = api.nvim_create_buf(false, true)
  vim.bo[S.buf].bufhidden = "wipe"
  vim.bo[S.buf].filetype = "codelines"
  vim.bo[S.buf].modifiable = false

  local width = win_width()
  local title_icon = opts.icons == false and "" or " "
  S.win = api.nvim_open_win(S.buf, true, {
    relative = "editor",
    width = width,
    height = 5,
    row = math.floor((vim.o.lines - 5) / 2) - 1,
    col = math.floor((vim.o.columns - width) / 2),
    style = "minimal",
    border = opts.window.border,
    title = { { " " .. title_icon .. "Lines of Code ", "CodeLinesTitle" } },
    title_pos = "center",
    footer = footer(),
    footer_pos = "center",
  })
  vim.wo[S.win].cursorline = true
  vim.wo[S.win].wrap = false
  vim.wo[S.win].winhighlight = table.concat({
    "Normal:CodeLinesNormal",
    "NormalFloat:CodeLinesNormal",
    "FloatBorder:CodeLinesBorder",
    "CursorLine:CodeLinesCursorLine",
  }, ",")
  setup_buffer(S.buf)
end

--- Show a progress message while counting.
---@param msg string
---@param done? integer
---@param total? integer
function M.progress(msg, done, total)
  S.status = { msg = msg, done = done, total = total }
  render()
end

--- Show the final result.
function M.show(result)
  S.status = nil
  S.result = result
  for _, page in ipairs(S.stack) do
    page.rows = nil
  end
  render()
end

return M
