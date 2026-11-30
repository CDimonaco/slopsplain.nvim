**`setup()` wins.**

`M.get` merges with `vim.tbl_deep_extend("force", ...)`, where later tables override earlier ones: the defaults, then `vim.g.tour`, then the options given to `setup()`.

The result is validated on every call, so a bad value set in `vim.g.tour` after startup still fails loudly (`lua/tour/config.lua:63`).
