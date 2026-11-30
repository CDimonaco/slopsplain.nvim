-- The bridge to the Claude Code session that claudecode.nvim runs inside Neovim.
local config = require("slopsplain.config")

local M = {}

local root = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":h:h:h")

---The document that tells the agent how to answer: the tour format and how to open a tour.
M.protocol = root .. "/doc/agent-protocol.md"

---@return boolean
function M.available()
  return (pcall(require, "claudecode.terminal"))
end

---Starts Claude hidden when it is not running, so it boots while the question is typed.
function M.start()
  local terminal = require("claudecode.terminal")
  if not terminal.get_active_terminal_bufnr() then
    terminal.ensure_visible()
    terminal.hide_float()
  end
end

---Types text at the Claude prompt and submits it, once Claude is connected.
---@param text string
---@param on_error fun(msg: string)
function M.send(text, on_error)
  local terminal = require("claudecode.terminal")
  local claudecode = require("claudecode")
  local c = config.get().claude
  local waited = 0
  local function try()
    if claudecode.is_claude_connected() then
      -- A Claude that was already running takes input at once; a fresh one needs the pause.
      vim.defer_fn(function()
        if not terminal.send_to_terminal(text) then
          on_error("could not write to the Claude terminal")
        end
      end, waited > 0 and c.ready_delay_ms or 0)
    elseif waited >= c.connect_timeout_ms then
      on_error(("Claude did not connect within %d s, open it with :ClaudeCode"):format(c.connect_timeout_ms / 1000))
    else
      waited = waited + 200
      vim.defer_fn(try, 200)
    end
  end
  try()
end

return M
