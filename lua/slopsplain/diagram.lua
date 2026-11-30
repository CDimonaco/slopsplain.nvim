-- The diagram pane: a narrow float at the right edge listing the open tour's steps, one line each.
-- The current step is expanded with what enters and what leaves it. Clicking a step, or <CR> on
-- it, jumps there; arrows and j/k move between steps.
local config = require("slopsplain.config")

local M = {}

local ns = vim.api.nvim_create_namespace("slopsplain_diagram")
local buf, win ---@type integer?, integer?
-- line_step maps every line to its step, step_line every step to its header line.
local line_step, step_line = {}, {}
---@type fun(step: integer)?
local on_select

---@param select fun(step: integer) called with the step chosen in the pane
function M.setup(select)
  on_select = select
end

---@return boolean
function M.is_open()
  return win ~= nil and vim.api.nvim_win_is_valid(win)
end

function M.close()
  if M.is_open() then
    vim.api.nvim_win_close(win --[[@as integer]], true)
  end
  win = nil
end

function M.focus()
  if M.is_open() then
    vim.api.nvim_set_current_win(win --[[@as integer]])
  end
end

---@return string[] lines of the pane, empty when it is closed
function M.lines()
  if not M.is_open() then
    return {}
  end
  return vim.api.nvim_buf_get_lines(buf --[[@as integer]], 0, -1, false)
end

local function jump()
  local step = line_step[vim.api.nvim_win_get_cursor(0)[1]]
  if step and on_select then
    on_select(step)
  end
end

-- move puts the cursor on the header line of the step delta away from the one under it.
local function move(delta)
  local step = line_step[vim.api.nvim_win_get_cursor(0)[1]] or 1
  local target = step_line[math.max(1, math.min(#step_line, step + delta))]
  vim.api.nvim_win_set_cursor(0, { target, 0 })
end

local function ensure_buf()
  if buf and vim.api.nvim_buf_is_valid(buf) then
    return
  end
  buf = vim.api.nvim_create_buf(false, true)
  vim.bo[buf].filetype = "slopsplain_diagram"
  local keys = config.get().diagram.keys
  local actions = {
    open = jump,
    next = function()
      move(1)
    end,
    prev = function()
      move(-1)
    end,
    leave = function()
      vim.cmd.wincmd("p")
    end,
  }
  for name, fn in pairs(actions) do
    for _, lhs in ipairs(config.lhs(keys[name])) do
      vim.keymap.set("n", lhs, fn, { buffer = buf, nowait = true })
    end
  end
end

local function cut(s, width)
  if vim.fn.strdisplaywidth(s) <= width then
    return s
  end
  return vim.fn.strcharpart(s, 0, width - 1) .. "…"
end

---Draws tour with step i current, at the right edge of the editor.
---@param tour slopsplain.Tour
---@param i integer
---@param crumbs string path of the tours below this one, empty for a top-level tour
---@param width integer
function M.render(tour, i, crumbs, width)
  ensure_buf()
  local c = config.get()
  local lines, hls = {}, {}
  line_step, step_line = {}, {}
  local inner = width - 2

  if crumbs ~= "" then
    table.insert(lines, cut(crumbs .. " >", inner))
    table.insert(hls, { #lines, c.highlights.done })
  end

  local cur = 1
  for k, s in ipairs(tour.steps) do
    local mark = k < i and "✓" or k == i and "●" or "○"
    table.insert(lines, cut(("%s %d %s"):format(mark, k, s.node or s.title), inner))
    line_step[#lines] = k
    step_line[k] = #lines
    table.insert(hls, { #lines, k < i and c.highlights.done or k == i and c.highlights.current or nil })
    if k == i then
      cur = #lines
      for _, field in ipairs({ { "in", "→ " }, { "out", "← " } }) do
        if s[field[1]] then
          table.insert(lines, "  " .. cut(field[2] .. s[field[1]], inner - 2))
          line_step[#lines] = k
        end
      end
    end
  end

  vim.bo[buf].modifiable = true
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
  vim.bo[buf].modifiable = false
  vim.api.nvim_buf_clear_namespace(buf, ns, 0, -1)
  for _, h in ipairs(hls) do
    if h[2] then
      vim.api.nvim_buf_set_extmark(buf, ns, h[1] - 1, 0, { line_hl_group = h[2] })
    end
  end

  local win_config = {
    relative = "editor",
    anchor = "NE",
    row = 1,
    col = vim.o.columns - 1,
    width = width,
    height = math.min(#lines, vim.o.lines - 4),
    border = c.window.border,
    title = " " .. cut(tour.title, width - 2) .. " ",
    style = "minimal",
  }
  if M.is_open() then
    vim.api.nvim_win_set_config(win --[[@as integer]], win_config)
  else
    win = vim.api.nvim_open_win(buf --[[@as integer]], false, win_config)
  end
  -- Keep the cursor where it is while the person navigates the pane; follow the tour otherwise.
  if vim.api.nvim_get_current_win() ~= win then
    vim.api.nvim_win_set_cursor(win --[[@as integer]], { cur, 0 })
    vim.api.nvim_win_call(win --[[@as integer]], function()
      vim.cmd("normal! zz")
    end)
  end
end

return M
