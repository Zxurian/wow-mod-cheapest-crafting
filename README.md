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

It runs in game (since 0.2): it records your characters, professions, recipes, vendors,
bags/bank, mail and crafts; prices through TSM, Auctionator, Auctioneer or its own data;
and shows the Cheapest Crafting window (Chain, Task List and Shopping List tabs), Options,
a minimap button and this changelog on update.

Since 0.4 it also works the Auction House: **Scrape Auction House** for real listing prices
(the plans are then worked out again so the cheapest choice wins at every level, the
finished item included), capture of your own AH searches, **Buy next** with the price guard,
and the vendor **Buy all from this vendor** button with the same guard.

## Install

From a release package: copy the `CheapestCrafting` folder into
`World of Warcraft/<flavour>/Interface/AddOns/`. Release packages include the Ace3 libraries.

From a checkout of this repository (needs `git`):

```sh
make libs                                                     # Ace3 into ./Libs
make install WOW_ADDONS="/path/to/World of Warcraft/<flavour>/Interface/AddOns"
```

`make install` replaces `<WOW_ADDONS>/CheapestCrafting` with the addon files only.

## Usage

- Open a profession: the **Cheapest Crafting** window opens beside it on the Chain tab for
  the selected recipe (picking another recipe brings it back to the Chain tab). Click a Buy or Craft cost to choose it; **Add Work Order** adds
  the chain as a work order, whose tasks are fixed from then on (only their progress changes).
  Drag the window anywhere; Options has "Reset window position".
- Task List: each line states its total ("Obtain 9 Wool Cloth", "Craft 3 …") with columns
  Alts (your other characters' bags + bank; hover for each), In Bank, On Hand and Required.
  Steps tick from your bags (not the bank), mail and crafts, and stay ticked once met; at a mailbox,
  **Mail** sends a mail step's items; at a merchant, the Shopping List's **Buy** buttons buy
  what is missing. Adding more combines into the same list. A plan leaves the list once its
  final item is made. **View Chain** beside a recipe under "Work Orders" opens it on the Chain tab
  at that quantity; **Craft N** crafts what is left of it in one click, once the profession
  window is open and your bags hold the reagents. A red line under a work order says what is short when materials its
  remaining crafts need have left the crafter's bags.
- At the Auction House the Shopping List opens itself; **Scrape Auction House** at its top
  searches everything your plans use; your plans switch between buying and
  crafting where the prices say so, and a note says what changed. **Buy next** buys the
  next item's missing count, one click per item; when the live price is more than the
  price guard (Options, default 5%) above the scraped price it asks: Buy anyway / Skip /
  Rescrape. Auction House prices that aren't exact prices from a scrape in the last 15
  minutes show a `~` in front.
- At a merchant: **Buy all from this vendor** buys the next item they sell per click, and
  asks first if their price went up by more than the price guard.
- `/cc` — Task List · `/cc list` — Shopping List · `/cc chain` — Chain ·
  `/cc options` — Options · `/cc changelog` — changelog ·
  `/cc clearah` — (debug) clear all saved Auction House data.
- Minimap button: left-click opens/closes the window, right-click Options, drag to move.
- Options are also under the game's AddOns settings as **Cheapest Crafting**.

## Development

Requires `python3`, `curl` and a C compiler. Everything installs locally into `.lua/`
(no sudo).

```sh
make setup      # Lua 5.1 + LuaRocks + busted into ./.lua
make test       # compile-check every addon Lua file, then run the test suite (busted)
make check      # compile check only
make libs       # Ace3 into ./Libs (from GitHub)
make install WOW_ADDONS=/path/to/Interface/AddOns
make changelog  # regenerate Changelog.lua from CHANGELOG.md
```

- `Core/` is pure Lua 5.1 with no WoW API calls, so it can be tested out of game (a test
  enforces it). `Game/` (event capture), `UI/` (windows built from the game's own
  templates) and `Main.lua` (the AceAddon) need the game; `spec/ingame_spec.lua` drives
  them through a small fake client (`spec/wowmock.lua`) to catch errors and missing
  content before testing in game.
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
