-- Neovim config for recording the demo with vhs (demo/demo.tape). Claude is replaced by a stub
-- that answers every question after a short pause with the tours in demo/tours and the note in
-- demo/answer.md, so the recording is the same on every run.
local root = vim.fn.getcwd()

vim.opt.runtimepath:prepend(root)
vim.g.mapleader = " "
vim.o.showcmd = false
vim.o.swapfile = false
vim.o.number = true
vim.o.signcolumn = "no"
vim.o.laststatus = 3
vim.o.cmdheight = 1
-- The terminal vhs records in misreads 24-bit colors and the background query: use 256 colors
-- and say the background is dark.
vim.o.termguicolors = false
vim.o.background = "dark"
vim.cmd.colorscheme("default")
vim.o.mouse = ""
vim.g.slopsplain = {
  dir = function()
    return root .. "/demo/tours"
  end,
}
vim.cmd("runtime plugin/slopsplain.lua")

package.loaded["claudecode"] = {
  is_claude_connected = function()
    return true
  end,
}
package.loaded["claudecode.terminal"] = {
  get_active_terminal_bufnr = function()
    return 1
  end,
  ensure_visible = function() end,
  hide_float = function() end,
  send_to_terminal = function(text)
    vim.defer_fn(function()
      local tour = require("slopsplain")
      if text:find("^%[slopsplain:quick%]") then
        -- answer() deletes the file it shows, so it gets a copy.
        local tmp = vim.fn.tempname() .. ".md"
        vim.fn.writefile(vim.fn.readfile(root .. "/demo/answer.md"), tmp)
        tour.answer(tmp)
      elseif text:find("Current step") then
        tour.open(root .. "/demo/tours/why-wait.json", { detour = true })
      else
        tour.open(root .. "/demo/tours/ask-flow.json")
      end
    end, 2500)
    return true
  end,
}

for lhs, plug in pairs({
  tn = "SlopNext",
  tp = "SlopPrev",
  tb = "SlopBack",
  to = "SlopPick",
  td = "SlopDiagram",
  tf = "SlopFocus",
  tq = "SlopQuit",
}) do
  vim.keymap.set("n", "<leader>" .. lhs, "<Plug>(" .. plug .. ")")
end
vim.keymap.set({ "n", "x" }, "<leader>ta", "<Plug>(SlopAsk)")
vim.keymap.set({ "n", "x" }, "<leader>tk", "<Plug>(SlopQuick)")

-- Captions at the bottom of the screen, switched by the tape with \a, \b, ... so they stay in
-- step with what is on screen.
local captions = {
  a = "slopsplain.nvim  ·  code tours written by Claude Code, inside Neovim",
  b = "<leader>ta  ask a question: the answer opens as a tour",
  c = "<leader>tn / <leader>tp  next / previous step, the diagram on the right follows",
  d = "<leader>ta on a step  ask about it: the answer opens as a detour",
  e = "<leader>tb  back to the step you asked from",
  f = "<leader>tf  focus the diagram  ·  ↑ ↓ to browse  ·  <CR> to jump",
  g = "<leader>td  hide or show the diagram",
  h = "V + <leader>tk  quick question on the selection  ·  q closes the answer",
  i = "<leader>to  reopen a saved tour",
  j = "<leader>tq  close the tour",
}
local caption_win
vim.api.nvim_set_hl(0, "DemoCaption", { ctermfg = 235, ctermbg = 222, bold = true })
for key, text in pairs(captions) do
  vim.keymap.set("n", "\\" .. key, function()
    if caption_win and vim.api.nvim_win_is_valid(caption_win) then
      vim.api.nvim_win_close(caption_win, true)
    end
    local buf = vim.api.nvim_create_buf(false, true)
    local line = "  " .. text .. "  "
    vim.api.nvim_buf_set_lines(buf, 0, -1, false, { line })
    caption_win = vim.api.nvim_open_win(buf, false, {
      relative = "editor",
      anchor = "SW",
      row = vim.o.lines - 2,
      col = 1,
      width = vim.fn.strdisplaywidth(line),
      height = 1,
      style = "minimal",
      focusable = false,
      zindex = 100,
    })
    vim.wo[caption_win].winhighlight = "NormalFloat:DemoCaption"
  end)
end
