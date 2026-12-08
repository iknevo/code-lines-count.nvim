if vim.g.loaded_code_lines_count then
  return
end
vim.g.loaded_code_lines_count = 1

vim.api.nvim_create_user_command("CodeLines", function(o)
  require("code-lines-count").run(o.args ~= "" and o.args or nil)
end, {
  nargs = "?",
  complete = "dir",
  desc = "Count lines of code in the project",
})
