# slopsplain.nvim protocol for the agent

A message starting with `[slopsplain]` is a question asked from Neovim with `:Slop ask`. Answer it with a code tour, not with prose in the chat: the person reads the answer in the editor.

A message starting with `[slopsplain:quick]` is a quick question from `:Slop quick`: answer it with a short markdown note, as described in [Quick questions](#quick-questions).

The message carries:

- `Protocol`: this file.
- `Tour folder`: where to write the tour.
- `Selection` (optional): `file:from-to`, the lines the person selected when asking.
- `Current step (answer with a detour)`: the open tours, bottom first, each as `title step/steps "step title" file:from-to`. The question is about the last one.
- `No tour open: answer with a new tour.` when nothing is open.

## 1. Trace the code

Read the code the question is about and follow the real flow. Every claim in a step must hold for the lines it highlights.

## 2. Write the tour

Write it as JSON in the tour folder, with a short file name that says what it covers:

```json
{"title": "short name", "commit": "<git rev-parse HEAD>", "steps": [
  {"file": "path/relative/to/cwd.go", "from": 10, "to": 24, "title": "1. What happens here", "body": "Plain text, \n for new lines.",
   "node": "pkg.Function", "in": "what enters", "out": "what leaves"}
]}
```

- `file` is relative to the working directory. `from` and `to` are 1-based and inclusive.
- Pick one concrete example (inputs, objects, values) and follow it through every step, so each step says what the code does with that example.
- Keep a body short enough to read beside the code.
- `node`, `in` and `out` draw the diagram pane: one line per step, with `in` and `out` shown for the current step. Keep each to a few words with the example's values (`svc/backend, 80/TCP`, not `a Service and a port`). When the flow is sequential, one step's `out` is what the next step's `in` takes.
- `commit` lets the plugin warn when the code has moved since the tour was written.

## 3. Open it

Inside the Neovim terminal `$NVIM` is the editor's socket. A new tour replaces what is open:

```sh
nvim --server "$NVIM" --remote-expr "luaeval('require(\"slopsplain\").open(_A)', '<absolute path of the json>')"
```

A detour, when the message has a `Current step` line, opens on top of the open tour, and the person returns to the step they asked from with `:Slop back`. End its last step by saying so.

```sh
nvim --server "$NVIM" --remote-expr "luaeval('require(\"slopsplain\").open(_A[1], { detour = true })', ['<absolute path of the json>'])"
```

## 4. Reply

In the chat, reply with one line: the tour's title and how many steps it has. Answer in the language of the question.

## Quick questions

The message carries `Protocol`, an `Answer folder`, and either `Selection: file:from-to` (the lines the question is about) or `File: file (cursor at line N)` (the file the person is in, to use when the question needs it).

1. Read the selected lines, or the file around the cursor, and whatever else the answer depends on.
2. Write the answer as markdown in the answer folder, in a file with a short name. The plugin deletes the file once it shows the answer. The person reads it in a box under the code, about 80 columns wide: lead with the answer, keep it to a few short paragraphs, use code blocks for code and `file:line` for references.
3. Open it:

   ```sh
   nvim --server "$NVIM" --remote-expr "luaeval('require(\"slopsplain\").answer(_A)', '<absolute path of the md>')"
   ```

4. In the chat, reply with one line saying the answer is open. Answer in the language of the question.
