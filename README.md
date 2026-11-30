# tour.nvim

Code tours inside Neovim, written for you by Claude Code while you read.

![tour.nvim demo](demo/demo.gif)

In the demo Claude is replaced by a stub that answers with tours written beforehand ([demo/init.lua](demo/init.lua)), so the recording is the same every time; the tours describe this plugin's own code.

You ask a question about the code. Claude traces the flow and answers with a tour: a list of steps, each one highlighting a range of lines with an explanation beside it, following one concrete example from start to end. A pane at the right edge lists the steps and shows what enters and leaves the current one.

When a step raises a question, you ask it from that step. The answer opens as a detour on top of the tour, and `:Tour back` returns you to the step you asked from.

## Requirements

- Neovim 0.11 or later.
- [claudecode.nvim](https://github.com/coder/claudecode.nvim) for `:Tour ask`. Tours open without it.
- git, to flag tours written on an older commit.

`:checkhealth tour` checks all three.

## Installation

With [lazy.nvim](https://github.com/folke/lazy.nvim):

```lua
{
  "cdimonaco/tour.nvim",
  dependencies = { "coder/claudecode.nvim" },
  keys = {
    { "<leader>tn", "<Plug>(TourNext)", desc = "Tour: next step" },
    { "<leader>tp", "<Plug>(TourPrev)", desc = "Tour: previous step" },
    { "<leader>tb", "<Plug>(TourBack)", desc = "Tour: back from the detour" },
    { "<leader>ta", "<Plug>(TourAsk)", mode = { "n", "x" }, desc = "Tour: ask Claude" },
    { "<leader>tk", "<Plug>(TourQuick)", mode = { "n", "x" }, desc = "Tour: quick question" },
    { "<leader>to", "<Plug>(TourPick)", desc = "Tour: open a saved tour" },
    { "<leader>td", "<Plug>(TourDiagram)", desc = "Tour: toggle the diagram" },
    { "<leader>tf", "<Plug>(TourFocus)", desc = "Tour: focus the diagram" },
    { "<leader>tq", "<Plug>(TourQuit)", desc = "Tour: quit" },
  },
  cmd = "Tour",
}
```

The plugin defines no key mappings of its own and needs no `setup()` call.

## Usage

| Command | |
|---|---|
| `:Tour ask` | Ask Claude a question. In Visual mode or with a range, the selected lines go with it. |
| `:Tour quick` | Ask a quick question about the selected lines, or the current file. The answer is a short note in a box under the code, closed with `q`. |
| `:Tour next`, `:Tour prev` | Move between steps. |
| `:Tour back` | Close the detour and return to the step it was asked from. |
| `:Tour open [file]` | Open a tour file, or pick one of the saved tours of the working directory. |
| `:Tour diagram` | Show or hide the diagram pane. |
| `:Tour focus` | Move into the diagram: arrows or `j`/`k` move between steps, `<CR>` or a click opens one, `q` goes back to the code. |
| `:Tour quit` | Close everything. |

A spinner at the bottom right shows that Claude is preparing an answer.

## How asking works

`:Tour ask` types the question at the prompt of the Claude Code session that claudecode.nvim runs inside Neovim, starting it hidden if needed. The message carries the current step (or the selection) and the path of [doc/agent-protocol.md](doc/agent-protocol.md), which tells Claude how to write the tour and how to open it in the running editor through `$NVIM`. No extra server or MCP tool is involved.

## Tour format

Tours are JSON files, saved per working directory under `stdpath("cache")/tour/`:

```json
{
  "title": "can-reach",
  "commit": "0509dcd...",
  "steps": [
    {
      "file": "internal/cli/command.go",
      "from": 205,
      "to": 227,
      "title": "1. Input is checked first",
      "body": "parsePort(\"80\") gives 80/TCP ...",
      "node": "cli.runCanReach",
      "in": "args, --port 80",
      "out": "src, dst, 80/TCP"
    }
  ]
}
```

`file` is relative to the working directory and `from`/`to` are 1-based and inclusive. `body`, `commit`, `node`, `in` and `out` are optional. A tour whose `commit` differs from HEAD shows a warning, since its line numbers may have moved.

## Configuration

Options go to `setup()` or `vim.g.tour`. The defaults:

```lua
require("tour").setup({
  dir = function(cwd)
    return vim.fn.stdpath("cache") .. "/tour/" .. cwd:gsub("/", "%%")
  end,
  diagram = { enabled = true, width = 30 },
  claude = { ready_delay_ms = 1500, connect_timeout_ms = 30000 },
  pending_timeout_s = 600,
})
```

`:help tour.nvim` has the full reference.

## Development

```sh
make test        # mini.test suite in headless Neovim, fetches mini.nvim into deps/
make fmt-check   # stylua
make doc-check   # vimdoc tags
make demo        # re-record demo/demo.gif with vhs
```

The demo tours point at line ranges of this repository: update them in `demo/tours/` when the code they show moves.

## License

MIT
