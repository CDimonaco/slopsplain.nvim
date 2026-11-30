# Records demo/demo.gif: make demo
# Claude is stubbed by demo/init.lua; \a ... \j switch the captions.

Output demo/demo.gif

Require nvim

Set Shell "bash"
Set FontFamily "Menlo"
Set FontSize 15
Set Width 1600
Set Height 900
Set Padding 12
Set Framerate 20
Set TypingSpeed 45ms
Set Theme "Catppuccin Mocha"

Hide
Type "nvim -i NONE --noplugin -u demo/init.lua lua/slopsplain/init.lua" Enter
Sleep 2s
Show

# Intro
Type `\a`
Sleep 3s

# Ask a question: the answer opens as a tour
Type `\b`
Sleep 1s
Type " ta"
Sleep 600ms
Type "How does a question reach Claude?"
Sleep 500ms
Enter
Sleep 4s
Sleep 3s

# Walk the steps
Type `\c`
Sleep 1s
Type " tn"
Sleep 2.2s
Type " tn"
Sleep 2.2s
Type " tn"
Sleep 2.2s
Type " tn"
Sleep 3s

# Ask on a step: a detour
Type `\d`
Sleep 1s
Type " ta"
Sleep 600ms
Type "Why wait before sending?"
Sleep 500ms
Enter
Sleep 4s
Sleep 2s
Type " tn"
Sleep 2s
Type " tn"
Sleep 3s

# Back to the step the question came from
Type `\e`
Sleep 1s
Type " tb"
Sleep 3.5s

# Browse the diagram
Type `\f`
Sleep 1s
Type " tf"
Sleep 800ms
Up
Sleep 600ms
Up
Sleep 600ms
Up
Sleep 1s
Enter
Sleep 3s

# Hide and show the diagram
Type `\g`
Sleep 1s
Type " td"
Sleep 2.5s
Type " td"
Sleep 2.5s

# Close the tour
Type `\j`
Sleep 1s
Type " tq"
Sleep 2s

# Quick question on a selection
Hide
Type ":e lua/slopsplain/config.lua" Enter
Type "150Gzz"
Show
Type `\h`
Sleep 1.5s
Type "V4j"
Sleep 1s
Type " tk"
Sleep 600ms
Type "What wins between vim.g.slopsplain and setup()?"
Sleep 500ms
Enter
Sleep 4s
Sleep 4s
Type "q"
Sleep 1.5s

# Reopen a saved tour
Type `\i`
Sleep 1s
Type " to"
Sleep 2s
Type "1" Enter
Sleep 3.5s

Type `\j`
Sleep 1s
Type " tq"
Sleep 2s
