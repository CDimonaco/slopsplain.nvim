MINI_REF := 1345d191bb3da9c7b0e977f4387c5761f9bff68d

.PHONY: test fmt fmt-check doc-check demo clean

deps/mini.nvim:
	git clone --filter=blob:none https://github.com/nvim-mini/mini.nvim $@
	git -C $@ checkout --quiet $(MINI_REF)

test: deps/mini.nvim
	nvim --headless --noplugin -u scripts/minimal_init.lua -c "lua MiniTest.run()"

fmt:
	stylua .

fmt-check:
	stylua --check .

doc-check:
	nvim --headless --clean -c "helptags ++t doc" -c "qa!"

demo:
	vhs demo/demo.tape

clean:
	rm -rf deps doc/tags
