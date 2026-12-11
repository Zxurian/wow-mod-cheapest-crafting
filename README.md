# Cheapest Crafting

A World of Warcraft addon for **WoW: Forever** that works out the cheapest way to
craft N of anything, and then walks you through doing it.

Working out the cheapest way to craft something is normally manual: run between
vendors, search the Auction House item by item, and do the arithmetic yourself to
decide, at every level of the reagent tree, whether to buy or craft. Cheapest
Crafting removes that friction in three steps:

1. **The answer** — the cheapest full crafting chain for N of a recipe, with cost and profit.
2. **The shopping** — one Auction House scrape for real listing prices, a shopping
   list of what to buy where, and assisted buying.
3. **The doing** — a task list (buy → mail to alt → alt crafts → mail back → craft)
   that resumes on whichever character logs in.

## Status

Version 0.1.0 contains the core calculations only (tested out of game). The in-game
windows, data capture and Auction House features arrive in the next releases, once
the WoW: Forever API has been confirmed with the debug probe below.

## Install

Copy the `CheapestCrafting` folder into `World of Warcraft/<flavour>/Interface/AddOns/`.
Release packages include the Ace3 libraries; a plain checkout of this repository does not.

## Development

Requires `python3`, `curl` and a C compiler. Everything installs locally into `.lua/`
(no sudo).

```sh
make setup      # Lua 5.1 + LuaRocks + busted into ./.lua
make test       # run the test suite (busted)
make changelog  # regenerate Changelog.lua from CHANGELOG.md
```

- `Core/` is pure Lua 5.1 with no WoW API calls, so it can be tested out of game.
- `CHANGELOG.md` is the source of truth for the in-game changelog; after editing it,
  run `make changelog`. A test fails if the two disagree.
- Libraries (Ace3) are pulled in by the packager from `.pkgmeta` and are not committed.

## API probe (developers)

`debug/CheapestCrafting_Debug/` is a throwaway addon that records which WoW APIs
exist on WoW: Forever and what they return. It is never packaged. Copy the folder to
`Interface/AddOns/`, follow the steps at the top of `Probe.lua` (`/ccdebug all`,
`/ccdebug prof`, `/ccdebug merchant`, `/ccdebug ah 2589`, `/ccdebug bags`, then
`/reload`) and send back `WTF/Account/<ACCOUNT>/SavedVariables/CheapestCrafting_Debug.lua`.
If it shows as out of date, tick **Load out of date AddOns** in the AddOns list.

## Future TODO

- Other game versions: Retail, Classic Era, Mists/Cata Classic.
- Counting alts' inventories when planning (today only the current character's bags
  and bank count).
