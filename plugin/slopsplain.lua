if vim.g.loaded_slopsplain then
  return
end
vim.g.loaded_slopsplain = true

-- Everything here is cheap: the plugin's modules load on the first command or mapping.

---@type table<string, fun(args: string[], cmd: table)>
local subcommands = {
  next = function()
    require("slopsplain").next()
  end,
  prev = function()
    require("slopsplain").prev()
  end,
  back = function()
    require("slopsplain").back()
  end,
  quit = function()
    require("slopsplain").quit()
  end,
  diagram = function()
    require("slopsplain").toggle_diagram()
  end,
  focus = function()
    require("slopsplain").focus_diagram()
  end,
  open = function(args)
    if args[1] then
      require("slopsplain").open(vim.fn.fnamemodify(args[1], ":p"))
    else
      require("slopsplain").pick()
    end
  end,
  ask = function(_, cmd)
    require("slopsplain").ask({ range = cmd.range > 0 and { cmd.line1, cmd.line2 } or nil })
  end,
  quick = function(_, cmd)
    require("slopsplain").quick({ range = cmd.range > 0 and { cmd.line1, cmd.line2 } or nil })
  end,
}

vim.api.nvim_create_user_command("Slop", function(cmd)
  local fn = subcommands[cmd.fargs[1]]
  if not fn then
    vim.notify("slopsplain: unknown subcommand " .. cmd.fargs[1], vim.log.levels.ERROR)
    return
  end
  fn(vim.list_slice(cmd.fargs, 2), cmd)
end, {
  nargs = "+",
  range = true,
  desc = "Code tours",
  complete = function(lead, line)
    local args = vim.split(line, "%s+", { trimempty = true })
    local completing_sub = #args == 1 or (#args == 2 and lead ~= "")
    if completing_sub then
      return vim.tbl_filter(function(name)
        return vim.startswith(name, lead)
      end, vim.tbl_keys(subcommands))
    end
    if args[2] == "open" then
      return vim.fn.glob(require("slopsplain").dir() .. "/" .. lead .. "*.json", false, true)
    end
    return {}
  end,
})

local plugs = {
  SlopNext = { "next", "Next step" },
  SlopPrev = { "prev", "Previous step" },
  SlopBack = { "back", "Back from the detour" },
  SlopQuit = { "quit", "Close the tour" },
  SlopPick = { "pick", "Open a saved tour" },
  SlopDiagram = { "toggle_diagram", "Toggle the diagram" },
  SlopFocus = { "focus_diagram", "Focus the diagram" },
}
for name, p in pairs(plugs) do
  vim.keymap.set("n", "<Plug>(" .. name .. ")", function()
    require("slopsplain")[p[1]]()
  end, { desc = "Slopsplain: " .. p[2] })
end
vim.keymap.set({ "n", "x" }, "<Plug>(SlopAsk)", function()
  require("slopsplain").ask()
end, { desc = "Slopsplain: Ask Claude" })
vim.keymap.set({ "n", "x" }, "<Plug>(SlopQuick)", function()
  require("slopsplain").quick()
end, { desc = "Slopsplain: Quick question to Claude" })
