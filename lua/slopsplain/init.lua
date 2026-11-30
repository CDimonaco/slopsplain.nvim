-- slopsplain.nvim: code tours inside Neovim. A tour is a list of steps, each a range of lines in a file
-- with an explanation. Tours nest: a question asked on a step opens a detour on top of the tour,
-- and back() returns to the step the question came from.
local config = require("slopsplain.config")
local diagram = require("slopsplain.diagram")
local pending = require("slopsplain.pending")

---@class slopsplain.Step
---@field file string path relative to the working directory
---@field from integer first highlighted line
---@field to integer last highlighted line
---@field title string
---@field body string
---@field node? string short name shown in the diagram, title when absent
---@field in? string what enters the step
---@field out? string what leaves the step

---@class slopsplain.Tour
---@field title string
---@field commit? string git commit the line numbers refer to
---@field steps slopsplain.Step[]

---@class slopsplain.Level
---@field tour slopsplain.Tour
---@field i integer current step
---@field stale boolean the tour was written on another commit

local M = {}

local ns = vim.api.nvim_create_namespace("slopsplain")

-- Each level is a tour and the step it is on. A detour is pushed on top and popped by back().
---@type slopsplain.Level[]
local stack = {}
---@type integer?
local float
-- nil follows config.diagram.enabled; toggle_diagram() overrides it for the session.
---@type boolean?
local diagram_on

---Sets options; calling it is optional. See |slopsplain-config|.
---@param opts table?
-- The global mappings setup() made, so a second call replaces them instead of adding to them.
---@type { mode: string|string[], lhs: string }[]
local mapped = {}

local plugs = {
  next = { "n", "<Plug>(SlopNext)" },
  prev = { "n", "<Plug>(SlopPrev)" },
  back = { "n", "<Plug>(SlopBack)" },
  ask = { { "n", "x" }, "<Plug>(SlopAsk)" },
  quick = { { "n", "x" }, "<Plug>(SlopQuick)" },
  pick = { "n", "<Plug>(SlopPick)" },
  diagram = { "n", "<Plug>(SlopDiagram)" },
  focus = { "n", "<Plug>(SlopFocus)" },
  quit = { "n", "<Plug>(SlopQuit)" },
}

---Sets options and the keys in them. Without a call the plugin works with its defaults, but sets
---no key: use the commands or the <Plug> mappings. See |slopsplain-config|.
---@param opts table?
function M.setup(opts)
  config.set(opts)
  for _, m in ipairs(mapped) do
    pcall(vim.keymap.del, m.mode, m.lhs)
  end
  mapped = {}
  local keys = config.get().keys
  if not keys then
    return
  end
  for name, plug in pairs(plugs) do
    for _, lhs in ipairs(config.lhs(keys[name])) do
      vim.keymap.set(plug[1], lhs, plug[2], { desc = "Slopsplain: " .. name })
      table.insert(mapped, { mode = plug[1], lhs = lhs })
    end
  end
end

---@return string folder of the tours of the current working directory
function M.dir()
  return config.get().dir(vim.fn.getcwd())
end

local function head()
  local out = vim.fn.systemlist({ "git", "rev-parse", "HEAD" })
  return vim.v.shell_error == 0 and out[1] or nil
end

local function diagram_enabled()
  if diagram_on == nil then
    return config.get().diagram.enabled
  end
  return diagram_on
end

local function close_float()
  if float and vim.api.nvim_win_is_valid(float) then
    vim.api.nvim_win_close(float, true)
  end
  float = nil
end

local function clear_highlights()
  for _, b in ipairs(vim.api.nvim_list_bufs()) do
    vim.api.nvim_buf_clear_namespace(b, ns, 0, -1)
  end
end

-- hint lists the keys mapped to the main <Plug> mappings, or the commands when none is mapped.
local function hint(detour)
  local wanted = {
    { "<Plug>(SlopNext)", "next" },
    { "<Plug>(SlopPrev)", "prev" },
    { "<Plug>(SlopAsk)", "ask" },
    { "<Plug>(SlopFocus)", "diagram" },
    { "<Plug>(SlopQuit)", "quit" },
  }
  if detour then
    table.insert(wanted, 4, { "<Plug>(SlopBack)", "back to the step asked from" })
  end
  local lhs = {}
  for _, m in ipairs(vim.api.nvim_get_keymap("n")) do
    lhs[m.rhs or ""] = vim.fn.keytrans(m.lhs)
  end
  local parts = {}
  for _, w in ipairs(wanted) do
    if lhs[w[1]] then
      table.insert(parts, lhs[w[1]] .. " " .. w[2])
    end
  end
  if #parts == 0 then
    return ":Slop next | prev | ask" .. (detour and " | back" or "") .. " | quit"
  end
  return table.concat(parts, "  ")
end

-- markdown_window makes a float show markdown as rendered text, wrapped and with the markup
-- hidden, and as tall as its text once wrapped, up to max rows.
local function markdown_window(win, max)
  vim.wo[win].wrap = true
  vim.wo[win].linebreak = true
  vim.wo[win].conceallevel = 2
  vim.wo[win].concealcursor = "n"
  vim.api.nvim_win_set_height(win, math.min(vim.api.nvim_win_text_height(win, {}).all, max))
end

-- go_to_code makes a normal file window current: never a float, a terminal or a sidebar.
local function go_to_code()
  if vim.bo.buftype == "" and vim.api.nvim_win_get_config(0).relative == "" then
    return
  end
  for _, w in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
    if vim.api.nvim_win_get_config(w).relative == "" and vim.bo[vim.api.nvim_win_get_buf(w)].buftype == "" then
      vim.api.nvim_set_current_win(w)
      return
    end
  end
end

local function show()
  local top = stack[#stack]
  local s = top.tour.steps[top.i]
  close_float()
  clear_highlights()

  go_to_code()
  vim.cmd.edit(vim.fn.fnameescape(s.file))
  local buf = vim.api.nvim_get_current_buf()
  local last = vim.api.nvim_buf_line_count(buf)
  local from, to = math.min(s.from, last), math.min(s.to, last)
  local c = config.get()
  vim.hl.range(buf, ns, c.highlights.step, { from - 1, 0 }, { to - 1, -1 }, { regtype = "V" })
  vim.api.nvim_win_set_cursor(0, { from, 0 })
  vim.cmd("normal! zt")

  local crumbs = {}
  for _, level in ipairs(stack) do
    table.insert(crumbs, ("%s %d/%d"):format(level.tour.title, level.i, #level.tour.steps))
  end
  local lines = { "# " .. s.title, "" }
  if top.stale then
    table.insert(lines, ("> Written on %s, HEAD has moved: lines may have shifted."):format(top.tour.commit:sub(1, 8)))
    table.insert(lines, "")
  end
  vim.list_extend(lines, vim.split(s.body, "\n"))
  vim.list_extend(lines, { "", "_" .. hint(#stack > 1) .. "_" })

  local show_diagram = diagram_enabled()
  local width = math.min(c.window.width, math.floor(vim.o.columns * 0.45))
  local fbuf = vim.api.nvim_create_buf(false, true)
  vim.api.nvim_buf_set_lines(fbuf, 0, -1, false, lines)
  vim.bo[fbuf].filetype = "markdown"
  float = vim.api.nvim_open_win(fbuf, false, {
    relative = "editor",
    anchor = "NE",
    row = 1,
    -- With the diagram open the tour window sits just left of it.
    col = vim.o.columns - 1 - (show_diagram and c.diagram.width + 2 or 0),
    width = width,
    height = 1,
    border = c.window.border,
    title = " " .. table.concat(crumbs, " > ") .. " ",
    style = "minimal",
  })
  markdown_window(float, vim.o.lines - 4)

  if show_diagram then
    diagram.render(top.tour, top.i, table.concat(vim.list_slice(crumbs, 1, #crumbs - 1), " > "), c.diagram.width)
  end
end

---Jumps to step k of the tour on top.
---@param k integer
function M.go(k)
  local top = stack[#stack]
  if not top then
    return
  end
  top.i = math.max(1, math.min(#top.tour.steps, k))
  show()
end

diagram.setup(M.go)

-- check returns why a decoded tour cannot be shown, or nil. Tours are written by an agent, so
-- they are validated before anything is drawn.
local function check(tour)
  if type(tour) ~= "table" or type(tour.title) ~= "string" then
    return "missing title"
  end
  if type(tour.steps) ~= "table" or #tour.steps == 0 then
    return "no steps"
  end
  for k, s in ipairs(tour.steps) do
    for _, f in ipairs({ { "file", "string" }, { "from", "number" }, { "to", "number" }, { "title", "string" } }) do
      if type(s[f[1]]) ~= f[2] then
        return ("step %d: %s is not a %s"):format(k, f[1], f[2])
      end
    end
    if s.from < 1 or s.to < s.from then
      return ("step %d: invalid line range %d-%d"):format(k, s.from, s.to)
    end
    s.body = s.body or ""
  end
end

---Opens the tour in the JSON file at path. With detour, the tour opens on top of the open one and
---back() returns to it; otherwise it replaces whatever is open. See |slopsplain-format|.
---@param path string
---@param opts? { detour?: boolean }
function M.open(path, opts)
  local ok, tour = pcall(function()
    return vim.json.decode(table.concat(vim.fn.readfile(path), "\n"))
  end)
  local err
  if ok then
    err = check(tour)
  else
    err = "cannot read it as JSON"
  end
  if err then
    pending.stop()
    vim.notify(("slopsplain: cannot open %s: %s"):format(path, err), vim.log.levels.ERROR)
    return
  end
  if not (opts and opts.detour and #stack > 0) then
    M.quit()
  end
  table.insert(stack, { tour = tour, i = 1, stale = tour.commit ~= nil and tour.commit ~= head() })
  pending.stop()
  show()
end

---Lists the saved tours of the working directory and opens the chosen one.
function M.pick()
  local files = vim.fn.glob(M.dir() .. "/*.json", false, true)
  if #files == 0 then
    vim.notify("slopsplain: no saved tour for " .. vim.fn.getcwd())
    return
  end
  vim.ui.select(files, {
    prompt = "Tours",
    format_item = function(f)
      return vim.fn.fnamemodify(f, ":t:r")
    end,
  }, function(f)
    if f then
      M.open(f)
    end
  end)
end

function M.next()
  local top = stack[#stack]
  if top then
    M.go(top.i + 1)
  end
end

function M.prev()
  local top = stack[#stack]
  if top then
    M.go(top.i - 1)
  end
end

---Closes the detour on top and returns to the step it was asked from.
function M.back()
  if #stack > 1 then
    table.remove(stack)
    show()
  else
    vim.notify("slopsplain: not in a detour, use prev to go back a step")
  end
end

function M.toggle_diagram()
  diagram_on = not diagram_enabled()
  if not diagram_on then
    diagram.close()
  end
  if #stack > 0 then
    show()
  end
end

function M.focus_diagram()
  diagram.focus()
end

function M.quit()
  pending.stop()
  diagram.close()
  stack = {}
  close_float()
  clear_highlights()
end

---@return { tour: string, step: integer, steps: integer }[] the open tours, bottom first
function M.state()
  return vim.tbl_map(function(level)
    return { tour = level.tour.title, step = level.i, steps = #level.tour.steps }
  end, stack)
end

-- question is the message sent to Claude: the question, where it comes from, and where the
-- protocol and the tour folder are.
local function question(q, selection)
  local claude = require("slopsplain.claude")
  local lines = { "[slopsplain] " .. q, "", "Protocol: " .. claude.protocol, "Slop folder: " .. M.dir() }
  if selection then
    table.insert(lines, "Selection: " .. selection)
  end
  if #stack == 0 then
    table.insert(lines, "No tour open: answer with a new tour.")
    return table.concat(lines, "\n")
  end
  local trail = {}
  for _, level in ipairs(stack) do
    local s = level.tour.steps[level.i]
    table.insert(
      trail,
      ('%s %d/%d "%s" %s:%d-%d'):format(level.tour.title, level.i, #level.tour.steps, s.title, s.file, s.from, s.to)
    )
  end
  table.insert(lines, "Current step (answer with a detour): " .. table.concat(trail, " > "))
  return table.concat(lines, "\n")
end

-- selected_range returns the lines a question is about: the given range, the Visual selection
-- (which it ends), or nil.
local function selected_range(opts)
  local range = opts and opts.range
  local mode = vim.fn.mode()
  if not range and (mode == "v" or mode == "V" or mode == "\22") then
    range = { vim.fn.line("v"), vim.fn.line(".") }
    vim.api.nvim_feedkeys(vim.keycode("<Esc>"), "nx", false)
  end
  if range then
    return { math.min(range[1], range[2]), math.max(range[1], range[2]) }
  end
end

-- prompt checks Claude, starts it, reads the question and sends what build makes of it, with a
-- spinner labelled kind until the answer opens.
local function prompt(label, kind, build)
  local claude = require("slopsplain.claude")
  if not claude.available() then
    vim.notify("slopsplain: asking needs coder/claudecode.nvim", vim.log.levels.ERROR)
    return
  end
  claude.start()

  vim.ui.input({ prompt = label }, function(q)
    if not q or q == "" then
      return
    end
    pending.start(kind .. ": " .. q, config.get().pending_timeout_s)
    claude.send(build(q), function(err)
      pending.stop()
      vim.notify("slopsplain: " .. err, vim.log.levels.ERROR)
    end)
  end)
end

---Asks Claude a question. The answer comes back as a tour: a detour of the current step when a
---tour is open, a new tour otherwise. In Visual mode, or with a range, the selected lines go with
---the question. See |slopsplain-ask|.
---@param opts? { range?: integer[] }
function M.ask(opts)
  local range = selected_range(opts)
  local selection = range and ("%s:%d-%d"):format(vim.fn.expand("%:."), range[1], range[2])
  prompt("Question: ", #stack > 0 and "detour" or "tour", function(q)
    return question(q, selection)
  end)
end

-- The quick answer box and where it opens: under the lines the question was about.
---@type integer?
local answer_win
---@type { buf: integer, line: integer }?
local answer_anchor

---Asks Claude a quick question about the selected lines, or about the current file when nothing
---is selected. The answer opens in a box under those lines, not as a tour. See |slopsplain-quick|.
---@param opts? { range?: integer[] }
function M.quick(opts)
  local range = selected_range(opts)
  local file = vim.fn.expand("%:.")
  local cursor = vim.fn.line(".")
  local buf = vim.api.nvim_get_current_buf()

  prompt("Quick question: ", "quick", function(q)
    answer_anchor = { buf = buf, line = range and range[2] or cursor }
    local claude = require("slopsplain.claude")
    local lines = {
      "[slopsplain:quick] " .. q,
      "",
      "Protocol: " .. claude.protocol,
      "Answer folder: " .. M.dir() .. "/answers",
    }
    if range then
      table.insert(lines, ("Selection: %s:%d-%d"):format(file, range[1], range[2]))
    elseif file ~= "" then
      table.insert(lines, ("File: %s (cursor at line %d)"):format(file, cursor))
    end
    return table.concat(lines, "\n")
  end)
end

local function close_answer()
  if answer_win and vim.api.nvim_win_is_valid(answer_win) then
    vim.api.nvim_win_close(answer_win, true)
  end
  answer_win = nil
end

---Shows the markdown answer in path in a box under the lines the quick question was about, or in
---the middle of the editor when those lines are not on screen. q or <Esc> closes it. The file is
---only the way the answer travels from the agent, so it is deleted once read.
---@param path string
function M.answer(path)
  pending.stop()
  local ok, lines = pcall(vim.fn.readfile, path)
  if ok then
    vim.fn.delete(path)
  end
  if not ok or #lines == 0 then
    vim.notify("slopsplain: cannot read the answer in " .. path, vim.log.levels.ERROR)
    return
  end
  close_answer()

  local buf = vim.api.nvim_create_buf(false, true)
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
  vim.bo[buf].filetype = "markdown"
  vim.bo[buf].modifiable = false
  local c = config.get()
  for _, lhs in ipairs(config.lhs(c.answer.keys.close)) do
    vim.keymap.set("n", lhs, close_answer, { buffer = buf, nowait = true })
  end

  local width = math.min(c.answer.width, math.floor(vim.o.columns * 0.5))
  local max_height = math.floor(vim.o.lines * 0.4)
  local win_config = {
    width = width,
    height = 1,
    border = c.window.border,
    title = " answer ",
    style = "minimal",
  }
  local anchor_win = answer_anchor and vim.fn.win_findbuf(answer_anchor.buf)[1]
  if anchor_win then
    win_config.relative = "win"
    win_config.win = anchor_win
    win_config.bufpos = { answer_anchor.line - 1, 0 }
    win_config.row = 1
    win_config.col = 0
  else
    win_config.relative = "editor"
    win_config.row = math.floor((vim.o.lines - max_height) / 2)
    win_config.col = math.floor((vim.o.columns - width) / 2)
  end
  answer_win = vim.api.nvim_open_win(buf, true, win_config)
  markdown_window(answer_win, max_height)
end

return M
