local M = {}

function M.check()
  vim.health.start("code-lines-count")
  if vim.fn.has("nvim-0.10") == 1 then
    vim.health.ok("Neovim " .. tostring(vim.version()))
  else
    vim.health.error("Neovim 0.10+ is required (vim.system, vim.fs.root, float footers)")
  end
  local tools = {
    { "git", "lists files with .gitignore applied (preferred)" },
    { "rg", "fallback outside git repos" },
    { "fd", "second fallback outside git repos" },
  }
  local any = false
  for _, t in ipairs(tools) do
    if vim.fn.executable(t[1]) == 1 then
      any = true
      vim.health.ok(t[1] .. " found: " .. t[2])
    else
      vim.health.warn(t[1] .. " not found: " .. t[2])
    end
  end
  if not any then
    vim.health.warn("No git/rg/fd: using a pure Lua walk with only the `exclude` patterns")
  end
end

return M
