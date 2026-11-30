local M = {}

function M.check()
  vim.health.start("slopsplain.nvim")

  if vim.fn.has("nvim-0.11") == 1 then
    vim.health.ok("Neovim 0.11 or later")
  else
    vim.health.error("Neovim 0.11 or later is required")
  end

  local ok, err = pcall(require("slopsplain.config").get)
  if ok then
    vim.health.ok("configuration is valid")
  else
    vim.health.error("invalid configuration: " .. tostring(err))
  end

  if require("slopsplain.claude").available() then
    vim.health.ok("claudecode.nvim found: :Slop ask works")
  else
    vim.health.warn("claudecode.nvim not found: tours open, but :Slop ask is disabled")
  end

  if vim.fn.executable("git") == 1 then
    vim.health.ok("git found: tours written on another commit are flagged")
  else
    vim.health.warn("git not found: tours written on another commit are not flagged")
  end

  if ok then
    vim.health.info("tours of this directory: " .. require("slopsplain").dir())
  end
end

return M
