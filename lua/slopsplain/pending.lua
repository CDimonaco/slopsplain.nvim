-- The pending indicator: a one-line float at the bottom right with a spinner, shown from the
-- moment a question is sent until the answer opens as a tour.
local M = {}

local frames = { "⠋", "⠙", "⠹", "⠸", "⠼", "⠴", "⠦", "⠧", "⠇", "⠏" }
local MAX_LABEL = 60

---@type { win: integer, timer: uv.uv_timer_t }?
local state

function M.stop()
  if not state then
    return
  end
  state.timer:stop()
  state.timer:close()
  if vim.api.nvim_win_is_valid(state.win) then
    vim.api.nvim_win_close(state.win, true)
  end
  state = nil
end

---Shows label with a spinner and the seconds waited, replacing any indicator already shown.
---@param label string
---@param timeout_s integer gives up after this many seconds, for an answer that never opens a tour
function M.start(label, timeout_s)
  M.stop()
  if vim.fn.strdisplaywidth(label) > MAX_LABEL then
    label = vim.fn.strcharpart(label, 0, MAX_LABEL - 1) .. "…"
  end
  local buf = vim.api.nvim_create_buf(false, true)
  local win = vim.api.nvim_open_win(buf, false, {
    relative = "editor",
    anchor = "SE",
    row = vim.o.lines - 2,
    col = vim.o.columns - 1,
    width = vim.fn.strdisplaywidth(label) + 9,
    height = 1,
    border = require("slopsplain.config").get().window.border,
    style = "minimal",
    focusable = false,
    zindex = 60,
  })
  local timer = assert(vim.uv.new_timer())
  local started, n = vim.uv.now(), 0
  state = { win = win, timer = timer }
  timer:start(
    0,
    100,
    vim.schedule_wrap(function()
      if not state or state.timer ~= timer then
        return
      end
      local secs = math.floor((vim.uv.now() - started) / 1000)
      if secs >= timeout_s then
        M.stop()
        return
      end
      n = n % #frames + 1
      vim.api.nvim_buf_set_lines(buf, 0, -1, false, { ("%s %s %ds"):format(frames[n], label, secs) })
    end)
  )
end

---@return string? text the indicator shows, nil when hidden
function M.text()
  if state and vim.api.nvim_win_is_valid(state.win) then
    return vim.api.nvim_buf_get_lines(vim.api.nvim_win_get_buf(state.win), 0, 1, false)[1]
  end
end

return M
