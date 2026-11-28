## help: Print this help message
.PHONY: help
help:
	@echo 'Usage:'
	@sed -n 's/^##//p' ${MAKEFILE_LIST} | column -t -s ':' |  sed -e 's/^/ /'

## test: Run tests
.PHONY: test

test:
	nvim --headless -u tests/minimal_init.lua \
		-c "PlenaryBustedDirectory tests/ {minimal_init = 'tests/minimal_init.lua', sequential = true}"

## lint: Check code with luacheck
.PHONY: lint
lint:
	luacheck lua/ tests/

## format: Auto-format with stylua
.PHONY: format
format:
	stylua lua/ tests/

## format-check: Fail if any file is not stylua-formatted
.PHONY: format-check
format-check:
	stylua --check lua/ tests/
