---@class slopsplain.Config
---Folder holding the tours of a working directory.
---@field dir fun(cwd: string): string
---@field diagram slopsplain.DiagramConfig
---@field claude slopsplain.ClaudeConfig
---Seconds after which the pending indicator gives up on an answer.
---@field pending_timeout_s integer

---@class slopsplain.DiagramConfig
---Show the diagram pane when a tour opens.
---@field enabled boolean
---Width of the diagram pane, in columns.
---@field width integer

---@class slopsplain.ClaudeConfig
---Pause between the IDE handshake of a freshly started Claude and sending the question, since
---the prompt accepts input slightly after the handshake.
---@field ready_delay_ms integer
---How long to wait for a freshly started Claude to connect.
---@field connect_timeout_ms integer

local M = {}

---@type slopsplain.Config
local defaults = {
  dir = function(cwd)
    return vim.fn.stdpath("cache") .. "/slopsplain/" .. cwd:gsub("/", "%%")
  end,
  diagram = { enabled = true, width = 30 },
  claude = { ready_delay_ms = 1500, connect_timeout_ms = 30000 },
  pending_timeout_s = 600,
}

---@type table
local user = {}

local function positive(v)
  return type(v) == "number" and v > 0 and math.floor(v) == v
end

---@param c slopsplain.Config
local function validate(c)
  vim.validate("dir", c.dir, "function")
  vim.validate("diagram.enabled", c.diagram.enabled, "boolean")
  vim.validate("diagram.width", c.diagram.width, positive, "positive integer")
  vim.validate("claude.ready_delay_ms", c.claude.ready_delay_ms, positive, "positive integer")
  vim.validate("claude.connect_timeout_ms", c.claude.connect_timeout_ms, positive, "positive integer")
  vim.validate("pending_timeout_s", c.pending_timeout_s, positive, "positive integer")
end

---Sets the options given to setup(). Fails on an invalid option, so a typo shows at startup.
---@param opts table?
function M.set(opts)
  local merged = vim.tbl_deep_extend("force", defaults, vim.g.slopsplain or {}, opts or {})
  validate(merged)
  user = opts or {}
end

---Returns the effective configuration: defaults, then vim.g.slopsplain, then the options of setup().
---@return slopsplain.Config
function M.get()
  local merged = vim.tbl_deep_extend("force", defaults, vim.g.slopsplain or {}, user)
  validate(merged)
  return merged
end

return M
