**`setup()` wins.**

`M.get` calls `merge`, a `vim.tbl_deep_extend("force", ...)` where later tables override earlier ones: the defaults, then `vim.g.slopsplain`, then the options given to `setup()`.

The result is validated on every call, so a bad value set in `vim.g.slopsplain` after startup still fails loudly (`lua/slopsplain/config.lua:152`).
