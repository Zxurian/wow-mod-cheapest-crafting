LUA_DIR := .lua

.PHONY: setup test changelog

setup:
	curl -fsSL -o tools/hererocks.py https://raw.githubusercontent.com/luarocks/hererocks/master/hererocks.py
	python3 tools/hererocks.py $(LUA_DIR) -l5.1 -rlatest --no-readline
	$(LUA_DIR)/bin/luarocks install busted

test:
	$(LUA_DIR)/bin/busted

changelog:
	$(LUA_DIR)/bin/lua tools/gen_changelog.lua CHANGELOG.md Changelog.lua
