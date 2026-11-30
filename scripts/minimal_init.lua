-- Neovim init for the test suite: this plugin and mini.test, nothing else.
vim.opt.runtimepath:prepend(vim.fn.getcwd())
vim.opt.runtimepath:append(vim.fn.getcwd() .. "/deps/mini.nvim")
vim.cmd("runtime plugin/slopsplain.lua")

if #vim.api.nvim_list_uis() == 0 then
  require("mini.test").setup()
end
