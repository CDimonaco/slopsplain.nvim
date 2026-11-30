local child = MiniTest.new_child_neovim()
local eq = MiniTest.expect.equality

local T = MiniTest.new_set({
  hooks = {
    pre_case = function()
      child.restart({ "-u", "scripts/minimal_init.lua" })
      child.o.lines, child.o.columns = 50, 200
      -- Tours read from the fixtures folder in every case.
      child.lua([[vim.g.slopsplain = { dir = function() return vim.fn.getcwd() .. "/tests/fixtures" end }]])
    end,
    post_once = child.stop,
  },
})

local function open(name, opts)
  child.lua("require('slopsplain').open(...)", { "tests/fixtures/" .. name .. ".json", opts })
end

local function state()
  return child.lua_get("require('slopsplain').state()")
end

-- position is the file and line of the current window, which is where a step puts the cursor.
local function position()
  return { child.fn.expand("%:."), child.fn.line(".") }
end

-- tour_window returns the lines of the tour float, found by its markdown filetype.
local function tour_window()
  return child.lua_get([[(function()
    for _, w in ipairs(vim.api.nvim_list_wins()) do
      local b = vim.api.nvim_win_get_buf(w)
      if vim.api.nvim_win_get_config(w).relative ~= "" and vim.bo[b].filetype == "markdown" then
        return vim.api.nvim_buf_get_lines(b, 0, -1, false)
      end
    end
    return {}
  end)()]])
end

local function diagram()
  return child.lua_get("require('slopsplain.diagram').lines()")
end

local function messages()
  return child.cmd_capture("messages")
end

-- stub_claude replaces claudecode.nvim with a fake that records what is typed at the prompt.
local function stub_claude(connected)
  child.lua(
    [[
    local connected = ...
    _G.sent = {}
    package.loaded["claudecode.terminal"] = {
      get_active_terminal_bufnr = function() return 1 end,
      ensure_visible = function() end,
      hide_float = function() end,
      send_to_terminal = function(text) table.insert(_G.sent, text) return true end,
    }
    package.loaded["claudecode"] = { is_claude_connected = function() return connected end }
    vim.ui.input = function(_, cb) cb("why is n nil?") end
  ]],
    { connected }
  )
end

T["open"] = MiniTest.new_set()

T["open"]["shows the first step"] = function()
  open("main")
  eq(position(), { "tests/fixtures/flow.lua", 15 })
  eq(tour_window()[1], "# 1. run")
  eq(state(), { { tour = "main", step = 1, steps = 3 } })
end

T["open"]["highlights the step's lines"] = function()
  open("main")
  local marks = child.lua_get(
    [[vim.api.nvim_buf_get_extmarks(0, vim.api.nvim_get_namespaces().slopsplain, 0, -1, { details = true })]]
  )
  eq(#marks, 1)
  eq({ marks[1][2], marks[1][4].end_row }, { 14, 21 })
end

T["open"]["replaces the open tour"] = function()
  open("main")
  open("detour")
  eq(state(), { { tour = "why nil", step = 1, steps = 2 } })
end

T["open"]["rejects an invalid tour"] = function()
  open("broken")
  eq(state(), {})
  MiniTest.expect.no_equality(messages():find("invalid line range 5%-2"), nil)
end

T["open"]["flags a tour written on another commit"] = function()
  open("stale")
  MiniTest.expect.no_equality(tour_window()[3]:find("HEAD has moved"), nil)
end

T["navigation"] = MiniTest.new_set()

T["navigation"]["next and prev stop at the ends"] = function()
  open("main")
  child.lua("require('slopsplain').prev()")
  eq(state()[1].step, 1)
  for _ = 1, 5 do
    child.lua("require('slopsplain').next()")
  end
  eq(state()[1].step, 3)
  eq(position(), { "tests/fixtures/flow.lua", 8 })
end

T["navigation"]["a detour returns to the step it was asked from"] = function()
  open("main")
  child.lua("require('slopsplain').next()")
  open("detour", { detour = true })
  eq(#state(), 2)
  eq(position(), { "tests/fixtures/flow.lua", 9 })
  child.lua("require('slopsplain').back()")
  eq(state(), { { tour = "main", step = 2, steps = 3 } })
  eq(position(), { "tests/fixtures/flow.lua", 3 })
end

T["navigation"]["back outside a detour keeps the step and says so"] = function()
  open("main")
  child.lua("require('slopsplain').next()")
  child.lua("require('slopsplain').back()")
  eq(state()[1].step, 2)
  MiniTest.expect.no_equality(messages():find("not in a detour"), nil)
end

T["navigation"]["the code opens in a normal window, not in the diagram"] = function()
  open("main")
  child.lua("require('slopsplain').focus_diagram()")
  child.lua("require('slopsplain').next()")
  eq(child.lua_get("vim.api.nvim_win_get_config(0).relative"), "")
  eq(position(), { "tests/fixtures/flow.lua", 3 })
end

T["diagram"] = MiniTest.new_set()

T["diagram"]["marks done, current and next steps"] = function()
  open("main")
  child.lua("require('slopsplain').next()")
  eq(diagram(), { "✓ 1 M.run", "● 2 M.parse", '  → "3"', "  ← 3", "○ 3 M.check" })
end

T["diagram"]["shows where a detour comes from"] = function()
  open("main")
  open("detour", { detour = true })
  eq(diagram()[1], "main 1/3 >")
end

T["diagram"]["arrows move between steps and enter jumps"] = function()
  open("main")
  child.lua("require('slopsplain').focus_diagram()")
  child.type_keys("<Down>", "<Down>")
  eq(child.api.nvim_get_current_line(), "○ 3 M.check")
  child.type_keys("<Up>")
  eq(child.api.nvim_get_current_line(), "○ 2 M.parse")
  child.type_keys("<CR>")
  eq(state()[1].step, 2)
  eq(position(), { "tests/fixtures/flow.lua", 3 })
end

T["diagram"]["can be turned off"] = function()
  open("main")
  child.lua("require('slopsplain').toggle_diagram()")
  eq(diagram(), {})
  child.lua("require('slopsplain').next()")
  eq(diagram(), {})
end

T["diagram"]["sits at the right edge with the tour window beside it"] = function()
  open("main")
  local cols = child.lua_get([[(function()
    local out = {}
    for _, w in ipairs(vim.api.nvim_list_wins()) do
      local c = vim.api.nvim_win_get_config(w)
      if c.relative ~= "" then
        out[vim.bo[vim.api.nvim_win_get_buf(w)].filetype] = c.col
      end
    end
    return out
  end)()]])
  eq(cols, { slopsplain_diagram = 199, markdown = 167 })
end

T["ask"] = MiniTest.new_set()

T["ask"]["sends the question with the current step"] = function()
  stub_claude(true)
  open("main")
  child.lua("require('slopsplain').ask()")
  child.lua("vim.wait(100, function() return #_G.sent > 0 end)")
  local sent = child.lua_get("_G.sent[1]")
  MiniTest.expect.no_equality(sent:find("^%[slopsplain%] why is n nil%?"), nil)
  MiniTest.expect.no_equality(
    sent:find('Current step %(answer with a detour%): main 1/3 "1. run" tests/fixtures/flow.lua:15%-21'),
    nil
  )
  MiniTest.expect.no_equality(sent:find("doc/agent%-protocol.md"), nil)
end

T["ask"]["asks for a new tour when none is open, with the selection"] = function()
  stub_claude(true)
  child.cmd("edit tests/fixtures/flow.lua")
  child.lua("require('slopsplain').ask({ range = { 8, 3 } })")
  child.lua("vim.wait(100, function() return #_G.sent > 0 end)")
  local sent = child.lua_get("_G.sent[1]")
  MiniTest.expect.no_equality(sent:find("Selection: tests/fixtures/flow.lua:3%-8"), nil)
  MiniTest.expect.no_equality(sent:find("No tour open"), nil)
end

T["ask"]["shows a spinner until the answer opens"] = function()
  stub_claude(true)
  open("main")
  child.lua("require('slopsplain').ask()")
  child.lua("vim.wait(300)")
  MiniTest.expect.no_equality(child.lua_get("require('slopsplain.pending').text()"):find("detour: why is n nil%?"), nil)
  open("detour", { detour = true })
  eq(child.lua_get("require('slopsplain.pending').text()"), vim.NIL)
end

T["ask"]["gives up when Claude does not connect"] = function()
  stub_claude(false)
  child.lua([[vim.g.slopsplain = vim.tbl_extend("force", vim.g.slopsplain, { claude = { connect_timeout_ms = 200 } })]])
  child.lua("require('slopsplain').ask()")
  child.lua("vim.wait(1000, function() return require('slopsplain.pending').text() == nil end)")
  eq(child.lua_get("require('slopsplain.pending').text()"), vim.NIL)
  eq(child.lua_get("#_G.sent"), 0)
  MiniTest.expect.no_equality(messages():find("did not connect"), nil)
end

T["ask"]["needs claudecode.nvim"] = function()
  child.lua("require('slopsplain').ask()")
  MiniTest.expect.no_equality(messages():find("needs coder/claudecode.nvim"), nil)
end

T["quick"] = MiniTest.new_set()

-- answer_box returns the lines and the window config of the quick answer box.
local function answer_box()
  return child.lua_get([[(function()
    for _, w in ipairs(vim.api.nvim_list_wins()) do
      local c = vim.api.nvim_win_get_config(w)
      if c.title and c.title[1] and c.title[1][1] == " answer " then
        return { lines = vim.api.nvim_buf_get_lines(vim.api.nvim_win_get_buf(w), 0, -1, false), config = c, current = w == vim.api.nvim_get_current_win() }
      end
    end
    return vim.NIL
  end)()]])
end

local function sent_quick()
  child.lua("vim.wait(100, function() return #_G.sent > 0 end)")
  return child.lua_get("_G.sent[1]")
end

T["quick"]["sends the selected lines"] = function()
  stub_claude(true)
  child.cmd("edit tests/fixtures/flow.lua")
  child.lua("require('slopsplain').quick({ range = { 9, 3 } })")
  local sent = sent_quick()
  MiniTest.expect.no_equality(sent:find("^%[slopsplain:quick%] why is n nil%?"), nil)
  MiniTest.expect.no_equality(sent:find("Selection: tests/fixtures/flow.lua:3%-9"), nil)
  eq(sent:find("File:"), nil)
end

T["quick"]["sends the file and cursor line without a selection"] = function()
  stub_claude(true)
  child.cmd("edit tests/fixtures/flow.lua")
  child.api.nvim_win_set_cursor(0, { 16, 0 })
  child.lua("require('slopsplain').quick()")
  local sent = sent_quick()
  MiniTest.expect.no_equality(sent:find("File: tests/fixtures/flow.lua %(cursor at line 16%)"), nil)
  MiniTest.expect.no_equality(sent:find("Answer folder: .*/answers"), nil)
end

T["quick"]["works from Visual mode through the mapping"] = function()
  stub_claude(true)
  child.cmd("edit tests/fixtures/flow.lua")
  child.lua("vim.keymap.set('x', 'Q', '<Plug>(SlopQuick)')")
  child.type_keys("3G", "V", "2j", "Q")
  MiniTest.expect.no_equality(sent_quick():find("Selection: tests/fixtures/flow.lua:3%-5"), nil)
end

T["quick"]["shows the answer under the lines asked about"] = function()
  stub_claude(true)
  child.cmd("edit tests/fixtures/flow.lua")
  child.lua("require('slopsplain').quick({ range = { 3, 6 } })")
  sent_quick()
  MiniTest.expect.no_equality(child.lua_get("require('slopsplain.pending').text()"), vim.NIL)
  child.fn.writefile({ "`tonumber` returns nil for `x`.", "", "See `flow.lua:9`." }, "Xanswer.md")
  child.lua("require('slopsplain').answer('Xanswer.md')")
  local box = answer_box()
  eq(box.lines[1], "`tonumber` returns nil for `x`.")
  eq({ box.config.relative, box.config.bufpos }, { "win", { 5, 0 } })
  eq(box.current, true)
  eq(child.lua_get("require('slopsplain.pending').text()"), vim.NIL)
  eq(child.fn.filereadable("Xanswer.md"), 0)
  child.type_keys("q")
  eq(answer_box(), vim.NIL)
end

T["quick"]["fits an answer whose lines wrap, with markdown rendered"] = function()
  child.fn.writefile({ "**short**", string.rep("word ", 60) }, "Xanswer.md")
  child.lua("require('slopsplain').answer('Xanswer.md')")
  local box = answer_box()
  -- The long line wraps in an 80-column box: the box grows to show all of it.
  eq(box.config.height >= 4, true)
  eq(child.lua_get("vim.wo.conceallevel"), 2)
end

T["quick"]["leaves an open tour as it is"] = function()
  stub_claude(true)
  open("main")
  child.lua("require('slopsplain').quick()")
  sent_quick()
  child.fn.writefile({ "answer" }, "Xanswer.md")
  child.lua("require('slopsplain').answer('Xanswer.md')")
  eq(state(), { { tour = "main", step = 1, steps = 3 } })
end

T["quick"]["reports an answer it cannot read"] = function()
  child.lua("require('slopsplain').answer('does-not-exist.md')")
  eq(answer_box(), vim.NIL)
  MiniTest.expect.no_equality(messages():find("cannot read the answer"), nil)
end

T["config"] = MiniTest.new_set()

T["config"]["rejects invalid options"] = function()
  MiniTest.expect.error(function()
    child.lua("require('slopsplain').setup({ diagram = { width = 'wide' } })")
  end, "diagram.width")
end

T["config"]["uses the configured diagram width"] = function()
  child.lua("require('slopsplain').setup({ diagram = { width = 20 } })")
  open("main")
  local width = child.lua_get([[(function()
    for _, w in ipairs(vim.api.nvim_list_wins()) do
      if vim.bo[vim.api.nvim_win_get_buf(w)].filetype == "slopsplain_diagram" then
        return vim.api.nvim_win_get_width(w)
      end
    end
  end)()]])
  eq(width, 20)
end

T["keys"] = MiniTest.new_set()

local function rhs(mode, lhs)
  return child.fn.maparg(lhs, mode)
end

T["keys"]["setup maps the default keys"] = function()
  child.lua("require('slopsplain').setup()")
  eq(rhs("n", "<leader>tn"), "<Plug>(SlopNext)")
  eq(rhs("x", "<leader>ta"), "<Plug>(SlopAsk)")
  eq(rhs("x", "<leader>tk"), "<Plug>(SlopQuick)")
end

T["keys"]["are not mapped without setup"] = function()
  eq(rhs("n", "<leader>tn"), "")
end

T["keys"]["false maps nothing"] = function()
  child.lua("require('slopsplain').setup({ keys = false })")
  eq(rhs("n", "<leader>tn"), "")
end

T["keys"]["a list replaces the default and a key can be turned off"] = function()
  child.lua("require('slopsplain').setup({ keys = { next = { ']t', 'gn' }, quit = false } })")
  eq({ rhs("n", "]t"), rhs("n", "gn"), rhs("n", "<leader>tn") }, { "<Plug>(SlopNext)", "<Plug>(SlopNext)", "" })
  eq(rhs("n", "<leader>tq"), "")
  eq(rhs("n", "<leader>tp"), "<Plug>(SlopPrev)")
end

T["keys"]["a second setup replaces the keys of the first"] = function()
  child.lua("require('slopsplain').setup({ keys = { next = ']t' } })")
  child.lua("require('slopsplain').setup({ keys = { next = 'gn' } })")
  eq({ rhs("n", "]t"), rhs("n", "gn") }, { "", "<Plug>(SlopNext)" })
end

T["keys"]["the diagram keys can be changed"] = function()
  child.lua("require('slopsplain').setup({ diagram = { keys = { next = 'J', open = 'o' } } })")
  open("main")
  child.lua("require('slopsplain').focus_diagram()")
  child.type_keys("J", "o")
  eq(state()[1].step, 2)
end

T["keys"]["the answer box close key can be changed"] = function()
  child.lua("require('slopsplain').setup({ answer = { keys = { close = 'x' } } })")
  child.fn.writefile({ "answer" }, "Xanswer.md")
  child.lua("require('slopsplain').answer('Xanswer.md')")
  -- <Esc>, a default close key, no longer closes it.
  child.type_keys("<Esc>")
  MiniTest.expect.no_equality(answer_box(), vim.NIL)
  child.type_keys("x")
  eq(answer_box(), vim.NIL)
end

T["keys"]["rejects a key that is not a string, a list or false"] = function()
  MiniTest.expect.error(function()
    child.lua("require('slopsplain').setup({ keys = { next = 1 } })")
  end, "keys.next")
end

T["options"] = MiniTest.new_set()

T["options"]["set the step highlight, border and window width"] = function()
  child.lua([[require('slopsplain').setup({
    highlights = { step = "Search" },
    window = { width = 40, border = "single" },
  })]])
  open("main")
  local hl = child.lua_get(
    [[vim.api.nvim_buf_get_extmarks(0, vim.api.nvim_get_namespaces().slopsplain, 0, -1, { details = true })[1][4].hl_group]]
  )
  eq(hl, "Search")
  local tour = child.lua_get([[(function()
    for _, w in ipairs(vim.api.nvim_list_wins()) do
      if vim.bo[vim.api.nvim_win_get_buf(w)].filetype == "markdown" then
        local c = vim.api.nvim_win_get_config(w)
        return { width = c.width, border = c.border[1] }
      end
    end
  end)()]])
  eq(tour, { width = 40, border = "┌" })
end

T["command"] = MiniTest.new_set()

T["command"]["dispatches subcommands"] = function()
  child.cmd("Slop open tests/fixtures/main.json")
  child.cmd("Slop next")
  eq(state()[1].step, 2)
  child.cmd("Slop quit")
  eq(state(), {})
end

T["command"]["completes subcommands and saved tours"] = function()
  eq(child.fn.getcompletion("Slop ne", "cmdline"), { "next" })
  local tours = child.fn.getcompletion("Slop open ma", "cmdline")
  eq(#tours, 1)
  MiniTest.expect.no_equality(tours[1]:find("main.json$"), nil)
end

T["command"]["provides <Plug> mappings"] = function()
  child.lua("vim.keymap.set('n', 'X', '<Plug>(SlopNext)')")
  open("main")
  child.type_keys("X")
  eq(state()[1].step, 2)
  MiniTest.expect.no_equality(tour_window()[#tour_window()]:find("X next"), nil)
end

return T
