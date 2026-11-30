# slopsplain.nvim

[![ci](https://github.com/CDimonaco/slopsplain.nvim/actions/workflows/ci.yml/badge.svg)](https://github.com/CDimonaco/slopsplain.nvim/actions/workflows/ci.yml)

Ask what happened to the slop. Code tours inside Neovim, written for you by Claude Code while you read.

![slopsplain.nvim demo](demo/demo.gif)

You have code in front of you that an agent wrote, or that nobody remembers writing, and you want to know how it works. Ask from Neovim. Claude traces the flow and answers with a tour: a list of steps, each one highlighting a range of lines with an explanation beside it, all following one concrete example from start to end. A pane on the right lists the steps and shows what enters and leaves the current one.

When a step raises a question, ask it right there. The answer opens as a detour on top of the tour, and one key brings you back to the step you asked from. For a small doubt about a few lines, a quick question gets a short note in a box under the code instead of a whole tour.

In the demo Claude is replaced by a stub that answers with tours written beforehand ([demo/init.lua](demo/init.lua)), so the recording is the same every time. The tours describe this plugin's own code.

## Features

- Tours with highlighted line ranges, an explanation window and a diagram of the steps you can browse and click.
- Detours: questions asked on a step open on top of the tour and return to it.
- Quick questions on a selection or on the current file, answered in a box under the code.
- Saved tours per working directory, with a warning when the code has moved since a tour was written.
- A spinner while Claude works on an answer.
- Keys, widths, border and colors are all configurable.

## Requirements

- Neovim 0.11 or later.
- [claudecode.nvim](https://github.com/coder/claudecode.nvim), to ask questions. Saved tours open without it.
- git, to flag tours written on an older commit.

`:checkhealth slopsplain` checks all of them.

## Installation

With [lazy.nvim](https://github.com/folke/lazy.nvim):

```lua
{
  "CDimonaco/slopsplain.nvim",
  dependencies = { "coder/claudecode.nvim" },
  event = "VeryLazy",
  opts = {},
}
```

`opts` is passed to `setup()`, which maps the default keys below. Without `setup()` the plugin still works through `:Slop` and the `<Plug>` mappings, and maps no key.

## Usage

| Key | Command | What it does |
|---|---|---|
| `<leader>ta` | `:Slop ask` | Ask a question. The answer opens as a tour, or as a detour when a tour is open. In Visual mode the selected lines go with it. |
| `<leader>tk` | `:Slop quick` | Ask a quick question about the selection, or the current file. The answer is a note under the code. |
| `<leader>tn` / `<leader>tp` | `:Slop next` / `:Slop prev` | Next and previous step. |
| `<leader>tb` | `:Slop back` | Close the detour and return to the step it was asked from. |
| `<leader>tf` | `:Slop focus` | Move into the diagram: arrows or `j`/`k` to browse, `<CR>` or a click to open a step, `q` to go back. |
| `<leader>td` | `:Slop diagram` | Show or hide the diagram. |
| `<leader>to` | `:Slop open [file]` | Open a saved tour of the working directory, or a tour file. |
| `<leader>tq` | `:Slop quit` | Close everything. |

Every command has a `<Plug>(Slop…)` mapping too, listed in `:help slopsplain-mappings`.

## How asking works

`:Slop ask` and `:Slop quick` type the question at the prompt of the Claude Code session that claudecode.nvim runs inside Neovim, starting it hidden when it is not running, so you never leave the editor. The message carries where the question comes from (the current step, the selection or the file) and the path of [doc/agent-protocol.md](doc/agent-protocol.md). That file tells Claude how to write the tour and how to open it in the running editor through `$NVIM`. No extra server or MCP tool is involved.

## Tour format

Tours are JSON files, saved per working directory under `stdpath("cache")/slopsplain/`:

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

`file` is relative to the working directory and `from`/`to` are 1-based and inclusive. `body`, `commit`, `node`, `in` and `out` are optional: `node` names the step in the diagram, `in` and `out` say what enters and leaves it. A tour whose `commit` differs from HEAD shows a warning, since its line numbers may have moved.

## Configuration

Options go to `setup()` or to `vim.g.slopsplain`. A key takes a left-hand side, a list of them, or `false` for none; a list replaces the default one, and `keys = false` maps no global key. The defaults:

```lua
require("slopsplain").setup({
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
    keys = {
      next = { "<Down>", "j" },
      prev = { "<Up>", "k" },
      open = { "<CR>", "<LeftRelease>" },
      leave = "q",
    },
  },
  answer = { width = 80, keys = { close = { "q", "<Esc>" } } },
  highlights = { step = "Visual", current = "IncSearch", done = "Comment" },
  claude = { ready_delay_ms = 1500, connect_timeout_ms = 30000 },
  pending_timeout_s = 600,
})
```

`window.width` and `answer.width` are upper bounds: the tour window never takes more than 45% of the screen, the answer box no more than half. `claude.ready_delay_ms` is the pause between a fresh Claude's IDE handshake and the question, since its prompt takes input slightly later. `:help slopsplain-config` describes every option.

## Roadmap

Only Claude Code is supported for now. The agent side is a protocol file and a shell command, so opencode, pi and Codex can follow. The open points are a generic way to type into their terminals and a return channel that works inside Codex's sandbox, where writing outside the workspace and opening Unix sockets are blocked by default.

## Development

```sh
make test        # mini.test suite in headless Neovim, fetches mini.nvim into deps/
make fmt-check   # stylua
make doc-check   # vimdoc tags
make demo        # re-record demo/demo.gif with vhs
```

The demo tours point at line ranges of this repository: update them in `demo/tours/` when the code they show moves.

## License

[MIT](LICENSE)
