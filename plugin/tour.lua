if vim.g.loaded_tour then
  return
end
vim.g.loaded_tour = true

-- Everything here is cheap: the plugin's modules load on the first command or mapping.

---@type table<string, fun(args: string[], cmd: table)>
local subcommands = {
  next = function()
    require("tour").next()
  end,
  prev = function()
    require("tour").prev()
  end,
  back = function()
    require("tour").back()
  end,
  quit = function()
    require("tour").quit()
  end,
  diagram = function()
    require("tour").toggle_diagram()
  end,
  focus = function()
    require("tour").focus_diagram()
  end,
  open = function(args)
    if args[1] then
      require("tour").open(vim.fn.fnamemodify(args[1], ":p"))
    else
      require("tour").pick()
    end
  end,
  ask = function(_, cmd)
    require("tour").ask({ range = cmd.range > 0 and { cmd.line1, cmd.line2 } or nil })
  end,
  quick = function(_, cmd)
    require("tour").quick({ range = cmd.range > 0 and { cmd.line1, cmd.line2 } or nil })
  end,
}

vim.api.nvim_create_user_command("Tour", function(cmd)
  local fn = subcommands[cmd.fargs[1]]
  if not fn then
    vim.notify("tour: unknown subcommand " .. cmd.fargs[1], vim.log.levels.ERROR)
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
      return vim.fn.glob(require("tour").dir() .. "/" .. lead .. "*.json", false, true)
    end
    return {}
  end,
})

local plugs = {
  TourNext = { "next", "Next step" },
  TourPrev = { "prev", "Previous step" },
  TourBack = { "back", "Back from the detour" },
  TourQuit = { "quit", "Close the tour" },
  TourPick = { "pick", "Open a saved tour" },
  TourDiagram = { "toggle_diagram", "Toggle the diagram" },
  TourFocus = { "focus_diagram", "Focus the diagram" },
}
for name, p in pairs(plugs) do
  vim.keymap.set("n", "<Plug>(" .. name .. ")", function()
    require("tour")[p[1]]()
  end, { desc = "Tour: " .. p[2] })
end
vim.keymap.set({ "n", "x" }, "<Plug>(TourAsk)", function()
  require("tour").ask()
end, { desc = "Tour: Ask Claude" })
vim.keymap.set({ "n", "x" }, "<Plug>(TourQuick)", function()
  require("tour").quick()
end, { desc = "Tour: Quick question to Claude" })
