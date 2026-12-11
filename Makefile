LUA_DIR := .lua
ACE3_SRC := tools/ace3-src
ACE3_LIBS := LibStub CallbackHandler-1.0 AceAddon-3.0 AceDB-3.0 AceEvent-3.0 AceConsole-3.0 AceGUI-3.0 AceConfig-3.0
ADDON_FILES := CheapestCrafting.toc embeds.xml Changelog.lua Main.lua Core Game UI Libs

.PHONY: setup test check changelog libs install

setup:
	curl -fsSL -o tools/hererocks.py https://raw.githubusercontent.com/luarocks/hererocks/master/hererocks.py
	python3 tools/hererocks.py $(LUA_DIR) -l5.1 -rlatest --no-readline
	$(LUA_DIR)/bin/luarocks install busted

# Ace3 into Libs/ (not committed; the packager uses the .pkgmeta externals instead).
libs:
	rm -rf $(ACE3_SRC)
	git clone --depth 1 https://github.com/WoWUIDev/Ace3.git $(ACE3_SRC)
	mkdir -p Libs
	for lib in $(ACE3_LIBS); do rm -rf Libs/$$lib && cp -R $(ACE3_SRC)/$$lib Libs/$$lib || exit 1; done

# Compile check of every addon Lua file (and the top-level tools, not tools/ace3-src).
check:
	@for f in $$(find Core Game UI -maxdepth 1 -name '*.lua' 2>/dev/null) Main.lua Changelog.lua $$(find tools -maxdepth 1 -name '*.lua'); do \
		$(LUA_DIR)/bin/luac -p $$f || exit 1; \
	done
	@echo "check: all Lua files compile"

test: check
	$(LUA_DIR)/bin/busted

changelog:
	$(LUA_DIR)/bin/lua tools/gen_changelog.lua CHANGELOG.md Changelog.lua

install:
	@test -n "$(WOW_ADDONS)" || (echo "usage: make install WOW_ADDONS=/path/to/Interface/AddOns" && exit 1)
	@test -d Libs/AceAddon-3.0 || (echo "Libs/ missing: run make libs first" && exit 1)
	rm -rf "$(WOW_ADDONS)/CheapestCrafting"
	mkdir -p "$(WOW_ADDONS)/CheapestCrafting"
	cp -R $(ADDON_FILES) "$(WOW_ADDONS)/CheapestCrafting/"
