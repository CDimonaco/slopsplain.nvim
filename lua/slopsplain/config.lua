---A key: one left-hand side, a list of them, or false for none.
---@alias slopsplain.Key string|string[]|false

---@class slopsplain.Config
---Folder holding the tours of a working directory.
---@field dir fun(cwd: string): string
---Global keys, set by setup(). false sets none.
---@field keys slopsplain.Keys|false
---@field window slopsplain.WindowConfig
---@field diagram slopsplain.DiagramConfig
---@field answer slopsplain.AnswerConfig
---@field highlights slopsplain.Highlights
---@field claude slopsplain.ClaudeConfig
---Seconds after which the pending indicator gives up on an answer.
---@field pending_timeout_s integer

---@class slopsplain.Keys
---@field next slopsplain.Key
---@field prev slopsplain.Key
---@field back slopsplain.Key
---@field ask slopsplain.Key Normal and Visual mode
---@field quick slopsplain.Key Normal and Visual mode
---@field pick slopsplain.Key
---@field diagram slopsplain.Key
---@field focus slopsplain.Key
---@field quit slopsplain.Key

---@class slopsplain.WindowConfig
---Largest width of the tour window, in columns; it never takes more than 45% of the screen.
---@field width integer
---Border of every float the plugin opens, as in nvim_open_win().
---@field border string|string[]

---@class slopsplain.DiagramConfig
---Show the diagram pane when a tour opens.
---@field enabled boolean
---Width of the diagram pane, in columns.
---@field width integer
---Keys inside the diagram pane.
---@field keys { next: slopsplain.Key, prev: slopsplain.Key, open: slopsplain.Key, leave: slopsplain.Key }

---@class slopsplain.AnswerConfig
---Largest width of the quick answer box, in columns; it never takes more than half the screen.
---@field width integer
---Keys inside the quick answer box.
---@field keys { close: slopsplain.Key }

---@class slopsplain.Highlights
---Lines of the current step in the code.
---@field step string
---Current step in the diagram.
---@field current string
---Steps already seen, in the diagram.
---@field done string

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
  keys = {
    next = "<leader>tn",
    prev = "<leader>tp",
    back = "<leader>tb",
    ask = "<leader>ta",
    quick = "<leader>tk",
    pick = "<leader>to",
    diagram = "<leader>td",
    focus = "<leader>tf",
    quit = "<leader>tq",
  },
  window = { width = 80, border = "rounded" },
  diagram = {
    enabled = true,
    width = 30,
    keys = { next = { "<Down>", "j" }, prev = { "<Up>", "k" }, open = { "<CR>", "<LeftRelease>" }, leave = "q" },
  },
  answer = { width = 80, keys = { close = { "q", "<Esc>" } } },
  highlights = { step = "Visual", current = "IncSearch", done = "Comment" },
  claude = { ready_delay_ms = 1500, connect_timeout_ms = 30000 },
  pending_timeout_s = 600,
}

---@type table
local user = {}

local function positive(v)
  return type(v) == "number" and v > 0 and math.floor(v) == v
end

local function key(v)
  if v == false or type(v) == "string" then
    return true
  end
  return vim.islist(v) and #vim.tbl_filter(function(x)
    return type(x) ~= "string"
  end, v) == 0
end

local function validate_keys(prefix, keys)
  for name, v in pairs(keys) do
    vim.validate(prefix .. name, v, key, "a key, a list of keys, or false")
  end
end

---@param c slopsplain.Config
local function validate(c)
  vim.validate("dir", c.dir, "function")
  vim.validate("keys", c.keys, { "table", "boolean" })
  if c.keys then
    validate_keys("keys.", c.keys)
  end
  vim.validate("window.width", c.window.width, positive, "positive integer")
  vim.validate("window.border", c.window.border, { "string", "table" })
  vim.validate("diagram.enabled", c.diagram.enabled, "boolean")
  vim.validate("diagram.width", c.diagram.width, positive, "positive integer")
  validate_keys("diagram.keys.", c.diagram.keys)
  vim.validate("answer.width", c.answer.width, positive, "positive integer")
  validate_keys("answer.keys.", c.answer.keys)
  for name, group in pairs(c.highlights) do
    vim.validate("highlights." .. name, group, "string")
  end
  vim.validate("claude.ready_delay_ms", c.claude.ready_delay_ms, positive, "positive integer")
  vim.validate("claude.connect_timeout_ms", c.claude.connect_timeout_ms, positive, "positive integer")
  vim.validate("pending_timeout_s", c.pending_timeout_s, positive, "positive integer")
end

local function merge(...)
  return vim.tbl_deep_extend("force", defaults, ...)
end

---Sets the options given to setup(). Fails on an invalid option, so a typo shows at startup.
---@param opts table?
function M.set(opts)
  validate(merge(vim.g.slopsplain or {}, opts or {}))
  user = opts or {}
end

---Returns the effective configuration: defaults, then vim.g.slopsplain, then the options of setup().
---@return slopsplain.Config
function M.get()
  local merged = merge(vim.g.slopsplain or {}, user)
  validate(merged)
  return merged
end

---Turns a key option into a list of left-hand sides.
---@param v slopsplain.Key
---@return string[]
function M.lhs(v)
  if not v then
    return {}
  end
  return type(v) == "string" and { v } or v --[[@as string[] ]]
end

return M
