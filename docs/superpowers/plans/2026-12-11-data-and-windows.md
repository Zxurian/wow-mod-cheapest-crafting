# CheapestCrafting — Plan 2: Saved Data, Capture, Options and Windows

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** The first version the user can run in WoW: Forever: it records characters, professions, recipes, vendors, bags/bank, mail and crafts; prices through TSM or learned vendor data; and shows the Craft Chain, Shopping List and Task List windows, with Options, a minimap button, the login message and the changelog popup.

**Architecture:** Everything with logic stays pure Lua in `Core/` (no WoW API, tested with busted, same `local _, ns = ...` pattern as Plan 1). `Game/` holds thin event/hook handlers that read WoW APIs and call `Core` functions; `UI/` holds AceGUI windows that render `Core` view-models; `Main.lua` is the AceAddon that wires them. `Game/`, `UI/` and `Main.lua` cannot run outside the game: they are gated by a compile check and the TOC test here, and by the user's in-game checklist at the end.

**Tech Stack:** Lua 5.1, busted (Plan 1 toolchain), Ace3 (AceAddon, AceDB, AceEvent, AceConsole, AceGUI, AceConfig) embedded via `embeds.xml`, WoW: Forever Mainline API (interface `16001`).

## Status: done (2026-12-12, released as 0.3.2)

All tasks below were implemented (0.2.0) and reviewed. In-game testing then changed a good
deal; the spec (§5) and `CHANGELOG.md` describe the current behaviour, which supersedes
this plan where they differ:

- **Windows:** AceGUI windows were replaced by native game-style frames (`UI/Kit.lua`), then
  merged into one **Cheapest Crafting** window with Chain / Task List / Shopping List tabs
  (`UI/Window.lua`), placed clear of the profession window's side tabs and draggable.
  Minimap: left-click window, right-click Options. Money letters in coin colours.
- **Chain tab:** no Use column (click the Buy/Craft cost to choose), Cheapest Build List
  table, "not needed" / "(have N)" on every line, "Add to Task List".
- **Plans and tasks:** a plan's tasks are frozen when added (`Session.freeze`) and merged for
  display (`Tasks.merge`); steps record prerequisites (`after`) and are dimmed until ready;
  buy steps count bags only and show what is missing; a plan is removed (and its
  observations consumed) when its final craft is done; "Making" totals per recipe; the
  Shopping List is built from the buy steps. Saved plans were re-keyed by plan id
  (`Plans.migrate`).
- **Characters:** WoW: Forever keys characters by regionally unique "First Last" name
  (`DB.playerKey`), not `"Name-Realm"` (the constraint below is superseded); old keys are
  repaired at login.
- **Capture:** Mining (smelting) is a crafting profession; bags and bank are stored apart.
- **Pulled forward from Plan 3:** at a mailbox, a **Mail** button sends a mail step's items;
  at a merchant, the Shopping List opens with per-item **Buy N** buttons (no price guard).
- **Testing:** `spec/wowmock.lua` is a strict fake client that loads the real `Main.lua`,
  `Game/` and `UI/`; `spec/ingame_spec.lua` drives it. `spec/schedule_spec.lua` keeps the
  addon free of periodic work.

**Not yet confirmed in game:** the Mail button (stack split, attach, send to a "First Last"
name), `BuyMerchantItem` quantity for items sold in lots (items vs lots), the window's
offset beside the profession side tabs.

**Known follow-ups (deferred minors):** profession capture can race when the data source
switches mid-capture; a very quick merchant visit can be missed by the 0.5 s capture fold;
recipes learned while the profession window stays open are marked known only when it
reopens; BoP flags depend on the item cache; owned craft reagents in the bank get no "take
from the bank" step (only buy steps do).

**Spec:** `docs/superpowers/specs/2026-12-11-cheapest-crafting-design.md` (updated with Phase 0 results in §3, §5.3, §5.4, §5.7, §6). Plan 1 (`docs/superpowers/plans/2026-12-11-core-and-probe.md`) defines the existing `Core` modules; read its Interfaces blocks for `PriceService`, `RecipeDB`, `ChainSolver`, `Profit`, `Plans`, `Planner`, `ShoppingList`, `Tasks`, `Versioning`.

## Global Constraints

- Target: WoW: Forever only, `## Interface: 16001`. Mainline APIs only: never call `GetItemInfo`, `GetItemCount`, `GetMerchantItemInfo`, `QueryAuctionItems` (absent on Forever) — use `C_Item.*`, `C_MerchantFrame.GetItemInfo`, `C_Container.*`.
- Money is integer copper; unknown price is `nil`, never `0`. Display: `Money.format` (Task 2).
- `Core/*.lua`: Lua 5.1 only, no WoW globals (enforced by test, Task 1).
- Never move, hide, resize or modify Blizzard frames. Allowed: `hooksecurefunc`, `HookScript`, `EventRegistry:RegisterCallback`, events, and our own frames anchored to Blizzard frame edges.
- Character keys are `"Name-Realm"`; realm from `GetNormalizedRealmName()`.
- Depth limit 12; AH cut 5%; price guard default 20%.
- Profit panel always uses `result.full` from `ChainSolver.solve` (never `market` or `actual`).
- AH scraping, passive capture, Buy next and vendor "Buy all" are **Plan 3** — not here.
- The debug probe stays unpackaged; nothing in `debug/` is loaded by the addon.
- Every commit message ends with:
  ```
  Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>
  ```

## Review Focus

1. **Uncached item data:** `C_Item.GetItemInfo` returns nil for items the client hasn't loaded; windows must show a placeholder and never error. → Task 8 test `uses a placeholder name for uncached items`.
2. **Recipes that don't fit the solver:** enchant-style recipes with no output item, optional/finishing reagent slots, `quantityMin` 0. → Task 4 tests `skips recipes without an output item`, `keeps only required basic slots`, `clamps output quantity to at least 1`.
3. **Vendor lots and non-copper costs:** water sold 5 for 25c; token/currency items. → Task 3 tests `charges whole lots`, Task 4 test `skips extended-cost items`.
4. **Mail names with and without realm:** `"Bob"` (same realm) vs `"Bob-Other"`. → Task 2 test `normalizes names to Name-Realm`.
5. **Linked or guild profession windows:** viewing someone else's profession must not mark recipes known by the current character. → Task 4 test `a linked window records recipes but not known`.

---

## File Structure

```
CheapestCrafting.toc        + embeds.xml, Main.lua, Game/*, UI/*; Interface 16001 (Task 1)
embeds.xml                  Ace3 includes (Task 1)
Makefile                    + libs, install, check targets (Task 1)
Main.lua                    AceAddon: DB, events, slash, refresh fan-out (Task 9)
Core/Money.lua              copper -> "1g 2s 3c" (Task 2)
Core/DB.lua                 SavedVariables defaults/ensure, char keys, name normalization (Task 2)
Core/VendorDB.lua           per-vendor records -> best offer per item for a faction (Task 3)
Core/PriceService.lua       MODIFY: vendor lots (Task 3)
Core/ShoppingList.lua       MODIFY: vendor lot cost (Task 3)
Core/Capture.lua            schematic/merchant/profession converters, recipe store (Task 4)
Core/Obs.lua                sent/received/crafted observations, pending mail, reset (Task 5)
Core/PriceSources.lua       TSM / Auctionator / Auctioneer adapters + detection (Task 6)
Core/RecipeDB.lua           MODIFY: reachableItems, ownedCrafters (Task 7)
Core/Session.lua            one call that builds ctx, prices, planned, list, steps, obs (Task 7)
Core/ChainView.lua          Craft Chain rows, summary, crafter cycling (Task 8)
Core/OptionsTable.lua       AceConfig options table builder (Task 8)
Game/Characters.lua         professions at login, auto-tick (Task 9)
Game/Professions.lua        recipe capture, selected recipe (Task 9)
Game/Merchant.lua           vendor capture (Task 10)
Game/Inventory.lua          bag/bank count snapshots (Task 10)
Game/Mail.lua               sent / received capture (Task 10)
Game/Crafting.lua           craft detection (Task 10)
UI/CraftChain.lua           Craft Chain window (Task 11)
UI/ShoppingList.lua         Shopping List window + Profession/AH buttons (Task 12)
UI/TaskList.lua             Task List window + tab content (Task 13)
UI/Minimap.lua              hand-built minimap button (Task 13)
UI/Options.lua              AceConfig registration (Task 14)
UI/Changelog.lua            changelog window + on-update popup (Task 14)
spec/*_spec.lua             tests for every Core module
```

Saved data (`CheapestCraftingDB`, AceDB): **`db.global`** (account-wide, all data) and **`db.profile`** (options). `DB.ensure(global)` (Task 2) is the only place that creates the global shape:

```
global = { schema = 1, lastSeenVersion = nil,
  recipes = {}, known = {}, items = {},                -- Plan 1 shapes
  chars = { [charKey] = { professions = { [name] = { skill } }, faction, counts = { [itemID] = n }, countsAt } },
  vendors = { [itemID] = { [vendorName] = vendorRecord } },     -- Task 3
  scrapes = {},                                                 -- filled by Plan 3
  store = Plans.newStore(), obs = Obs.new(), overrides = {},    -- Tasks 5, Plan 1
  includedProfessions = {}, seenCharProfs = { [charKey] = { [prof] = true } },
  guildies = { [charKey] = { [prof] = true } } }
profile = { priceSource = "auto", priceGuardPct = 20, showChangelog = true,
            minimap = { angle = 225, hide = false } }
```

---

### Task 1: Libraries, TOC, build targets and repo-wide checks

**Files:** Modify `Makefile`, `CheapestCrafting.toc`, `.gitignore`; Create `embeds.xml`, `Main.lua` (stub), `spec/toc_spec.lua`, `spec/purity_spec.lua`; Delete the TOC checks from `spec/versioning_spec.lua` that `toc_spec` replaces (keep the changelog and Versioning tests there).

**Interfaces:**
- Produces: `make libs` (Ace3 into `Libs/`), `make check` (compile every addon `.lua`), `make test` (runs `check` then busted), `make install WOW_ADDONS=<path to Interface/AddOns>` (copies the addon to `<path>/CheapestCrafting`). TOC file order: `embeds.xml`, `Changelog.lua`, `Core\*.lua` (Plan 1 order, then `Money`, `DB`, `VendorDB`, `Capture`, `Obs`, `PriceSources`, `Session`, `ChainView`, `OptionsTable`), `Main.lua`, `Game\*.lua`, `UI\*.lua`. Every later task that creates a file adds it to the TOC at its place in this order.

- [ ] **Step 1: Tests** (`spec/toc_spec.lua`, `spec/purity_spec.lua`)
  - `interface is 16001`: TOC has `## Interface: 16001`.
  - `version equals the newest CHANGELOG version` and `has the required metadata` (moved from `versioning_spec.lua`).
  - `lists every addon Lua file and nothing missing`: the set of `.lua` files under `Core/`, `Game/`, `UI/` plus `Main.lua` and `Changelog.lua` equals the set of `.lua` lines in the TOC (paths compared with `\` → `/`); every TOC line that names a file exists.
  - `embeds every library folder the addon uses`: `embeds.xml` references `LibStub`, `CallbackHandler-1.0`, `AceAddon-3.0`, `AceDB-3.0`, `AceEvent-3.0`, `AceConsole-3.0`, `AceGUI-3.0`, `AceConfig-3.0`, and `.pkgmeta` has an external for each.
  - `core files use no WoW API`: no `Core/*.lua` matches any of `C_%u`, `CreateFrame`, `hooksecurefunc`, `UnitName`, `GetItemInfo`, `GetItemCount`, `EventRegistry`, `_G%[` (comments included — keep Core comments free of them).
- [ ] **Step 2:** `make test` → FAIL (no `16001`, no `embeds.xml`).
- [ ] **Step 3:** Implement:
  - `Makefile`: `libs` clones `https://github.com/WoWUIDev/Ace3.git` (depth 1) into `tools/ace3-src/` and copies the eight folders above into `Libs/` (LibStub and CallbackHandler-1.0 are top-level folders in that repo). If the clone fails, stop and tell the user. `check`: `.lua/bin/luac -p` on every `.lua` in `Core/ Game/ UI/`, plus `Main.lua`, `Changelog.lua` and `tools/*.lua` (top level only — not `tools/ace3-src/`). `test: check` then busted. `install`: requires `WOW_ADDONS`; copies `CheapestCrafting.toc embeds.xml Changelog.lua Main.lua Core Game UI Libs` into `$(WOW_ADDONS)/CheapestCrafting/` (removing that folder first).
  - `.gitignore`: add `tools/ace3-src/` and `debug/in-game savedvariables/`.
  - `embeds.xml`: `<Script file="Libs\LibStub\LibStub.lua"/>` then `<Include file="Libs\<lib>\<lib>.xml"/>` for the other seven, in the order listed.
  - TOC: `## Interface: 16001`; file list per the Interfaces order.
  - `Main.lua` stub: `local _, ns = ...` only (Task 9 fills it).
- [ ] **Step 4:** `make test` → PASS. **Step 5:** Commit `chore: embed Ace3, interface 16001, build checks`.

---

### Task 2: Money and DB helpers

**Files:** Create `Core/Money.lua`, `Core/DB.lua`; Test `spec/money_spec.lua`, `spec/db_spec.lua`

**Interfaces:**
- Produces:
  - `ns.Money.format(copper|nil) -> string` — `nil` → `"no price"`; omit zero units; all zero → `"0c"`.
  - `ns.DB.charKey(name, realm) -> "Name-Realm"`.
  - `ns.DB.normalizeName(name, realm) -> "Name-Realm"` — keeps an existing `-Realm`; strips surrounding spaces; `nil`/`""` → `nil`.
  - `ns.DB.ensure(global) -> global` — fills every missing field of the global shape above (never overwrites existing values); sets `schema = 1`.
  - `ns.DB.PROFILE_DEFAULTS` — the profile shape above.
  - `ns.DB.ensureChar(global, charKey) -> charRecord` — creates `{ professions = {}, counts = {} }` if missing.

- [ ] **Step 1: Tests**
  ```lua
  it("formats copper", function()
    assert.equal("1g 23s 45c", ns.Money.format(12345)); assert.equal("45c", ns.Money.format(45))
    assert.equal("1g", ns.Money.format(10000)); assert.equal("1g 5c", ns.Money.format(10005))
    assert.equal("0c", ns.Money.format(0)); assert.equal("no price", ns.Money.format(nil))
  end)
  it("normalizes names to Name-Realm", function()
    assert.equal("Bob-Realm", ns.DB.normalizeName("Bob", "Realm"))
    assert.equal("Bob-Other", ns.DB.normalizeName("Bob-Other", "Realm"))
    assert.equal("Bob-Realm", ns.DB.normalizeName(" Bob ", "Realm"))
    assert.is_nil(ns.DB.normalizeName("", "Realm"))
  end)
  ```
  Plus: `ensure({})` has every key of the shape, `store.nextOrder == 1`, `obs.sent` is a table; `ensure` keeps an existing `recipes[1]` and `lastSeenVersion`; `ensureChar` is idempotent.
- [ ] **Steps 2–4:** fail → implement → pass. `DB.ensure` builds `store` with `ns.Plans.newStore()` and `obs` with `ns.Obs.new()` (looked up at call time, so file order doesn't matter). Create `Core/Obs.lua` in this task with only `Obs.new() -> { sent = {}, received = {}, crafted = {} }`; Task 5 fills in the rest. `db_spec` loads `Plans`, `Obs`, `DB`.
- [ ] **Step 5:** Commit `feat(core): money formatting and saved-data helpers`.

---

### Task 3: Vendor lots and faction-aware vendor data

**Files:** Create `Core/VendorDB.lua`; Modify `Core/PriceService.lua`, `Core/ShoppingList.lua`, `spec/fixtures.lua`; Test `spec/vendordb_spec.lua`, `spec/priceservice_spec.lua`, `spec/shoppinglist_spec.lua`

**Interfaces:**
- Produces:
  - `vendorRecord = { price, lot, vendor, zone, faction, stock, seenAt }` — `price` copper per purchase, `lot` items per purchase (≥ 1), `stock` nil = unlimited.
  - `ns.VendorDB.record(vendors, itemID, rec)` — stores under `vendors[itemID][rec.vendor]`, replacing that vendor's old record.
  - `ns.VendorDB.flatten(vendors, faction) -> { [itemID] = vendorRecord }` — per item the record with the lowest `price / lot` among those whose `faction` is `faction`, `"Neutral"` or nil; ties → vendor name ascending.
  - `PriceService` vendor table now holds `vendorRecord`s (the output of `flatten`). `ps:vendorUnit(itemID) -> price / lot (number, may be fractional; display only), rec`. New `ps:vendorCost(itemID, qty) -> ceil(qty / lot) * price | nil, rec`. `ps:buyCost` and `ps:buyUnit` compare using `vendorCost` / `vendorUnit`.
  - `ShoppingList` vendor rows: `unitPrice = vendorUnit`, `cost = vendorCost(itemID, toBuy)`, `lot = rec.lot`.
  - Fixture: vendor 2320 becomes `{ price = 10, lot = 1, vendor = "Tailoring Supplies", zone = "Stormwind", faction = "Alliance", seenAt = 0 }`. All Plan 1 tests must still pass unchanged otherwise.

- [ ] **Step 1: Tests**
  - `charges whole lots`: record `{ price = 25, lot = 5 }` for item 159 → `vendorCost(159, 1) == 25`, `vendorCost(159, 6) == 50`, `vendorUnit(159) == 5`.
  - `buyCost` compares lot totals: vendor `{price=25, lot=5}` vs AH 6c each → qty 5: vendor 25 vs AH 30 → `"vendor"`; qty 1: vendor 25 vs AH 6 → `"ah"`.
  - `flatten`: Horde record 10c and Alliance record 5c for one item → Horde faction gets 10c; Neutral 8c beats Horde 10c; per-unit comparison uses `price / lot`.
  - `record` replaces the same vendor's record and keeps other vendors.
  - Shopping list: a 6-unit need of item 159 → vendor row `cost == 50`, `lot == 5`.
- [ ] **Steps 2–4.** **Step 5:** Commit `feat(core): vendor lots and faction-aware vendor offers`.

---

### Task 4: Capture converters and the recipe store

**Files:** Create `Core/Capture.lua`; Test `spec/capture_spec.lua`

**Interfaces:**
- Consumes: `DB.ensure`, `DB.ensureChar` (Task 2), `VendorDB.record` (Task 3).
- Produces:
  - `ns.Capture.CRAFTING = { Alchemy, Blacksmithing, Enchanting, Engineering, Leatherworking, Tailoring, Cooking, ["First Aid"], Jewelcrafting, Inscription }` (set of names → `true`).
  - `ns.Capture.recipeFromSchematic(recipeID, name, profession, schematic) -> recipe|nil` — Plan 1 `db.recipes` shape. `nil` if `schematic.outputItemID` is nil or 0. `output = { itemID = outputItemID, min = max(1, quantityMin or 1), max = max(min, quantityMax or min) }`. Slots: only `reagentSlotSchematics` entries with `required == true` and `reagentType == 1`; `{ quantity = quantityRequired, items = { reagents[i].itemID ... } }` (reagents without an `itemID` are skipped; a slot left with no items is dropped).
  - `ns.Capture.storeProfession(global, charKey, entries, linked)` — `entries = { { recipeID, learned, recipe|nil }, ... }`. Writes `global.recipes[recipeID] = recipe` when `recipe` is non-nil. Unless `linked`: `learned` → `global.known[recipeID][charKey] = true`; not learned → removes `charKey` from it.
  - `ns.Capture.merchantRecord(info, itemID, vendor, zone, faction, now) -> vendorRecord|nil` — `info` is the `C_MerchantFrame.GetItemInfo` table. `nil` if `itemID` nil, `info.hasExtendedCost`, `info.isPurchasable == false`, or `info.price` nil or ≤ 0. `lot = max(1, info.stackCount or 1)`; `stock = info.numAvailable` if ≥ 0 else nil.
  - `ns.Capture.storeProfessions(global, charKey, list)` — `list = { { name, skill }, ... }` from `GetProfessions`/`GetProfessionInfo`. Replaces `chars[charKey].professions`. For each name in `CRAFTING` whose pair is not yet in `seenCharProfs[charKey]`: set `includedProfessions[name] = true` and mark the pair seen (spec §5.8: auto-tick only on first sighting).
  - `ns.Capture.itemBop(bindType) -> true|nil` — `bindType == 1`.

- [ ] **Step 1: Tests** (schematic tables shaped like the probe output in spec §6, with real numbers/booleans)
  - `converts a schematic`: Sulfuron Hammer-like schematic with 2 required basic slots → 2 slots with the right quantities/items, output `{ itemID = 227684, min = 1, max = 1 }`.
  - `skips recipes without an output item`: `outputItemID = 0` → nil; `nil` → nil.
  - `keeps only required basic slots`: an optional slot (`required = false`) and a `reagentType = 0` slot are dropped.
  - `clamps output quantity to at least 1`: `quantityMin = 0, quantityMax = 0` → `min = 1, max = 1`.
  - `multi-item slot keeps every itemID in order`.
  - `stores learned and unlearned recipes`: two entries (one learned) → both in `recipes`, only the learned one in `known` for the char; storing again with it unlearned removes the char.
  - `a linked window records recipes but not known`: `linked = true` → recipes written, `known` untouched.
  - `skips extended-cost items` and unpurchasable / zero-price items; `numAvailable = -1` → `stock == nil`; `stackCount = 5` → `lot == 5`.
  - `auto-ticks a profession only the first time`: first `storeProfessions` ticks Tailoring; after the user unticks it, a second call does not re-tick; gathering professions (`Mining`) are recorded in `chars` but never ticked.
- [ ] **Steps 2–4.** **Step 5:** Commit `feat(core): capture converters and recipe store`.

---

### Task 5: Observations (mail, receipts, crafts) and reset

**Files:** Modify `Core/Obs.lua` (created in Task 2); Test `spec/obs_spec.lua`

**Interfaces:**
- Consumes: `Tasks.progress` obs shape (Plan 1 Task 11).
- Produces:
  - `ns.Obs.new() -> { sent = {}, received = {}, crafted = {} }`.
  - `ns.Obs.addSent(obs, from, to, itemID, n)`, `ns.Obs.addReceived(obs, char, from, itemID, n)`, `ns.Obs.addCrafted(obs, char, recipeID, n)` — add to `sent[from][to][itemID]`, `received[char][from][itemID]`, `crafted[char][recipeID]`.
  - `ns.Obs.commitMail(obs, from, pending)` — `pending = { to = charKey, items = { [itemID] = n } }`; adds each item via `addSent`; `nil` pending is a no-op.
  - `ns.Obs.onSpell(obs, recipes, char, spellID) -> boolean` — if `recipes[spellID]` exists, `addCrafted(obs, char, spellID, 1)` and return true.
  - `ns.Obs.forTasks(global) -> obs` — the stored observations plus `counts = { [charKey] = chars[charKey].counts }` for every character.
  - `ns.Obs.resetIfIdle(global) -> boolean` — when `global.store.plans` is empty, replace `global.obs` with `Obs.new()` and `global.overrides` with `{}`; return whether it reset.

- [ ] **Step 1: Tests** — add/commit accumulate (two mails of 2 Linen → 4); `commitMail(nil)` changes nothing; `onSpell` counts a recorded recipe and ignores an unknown spell (3100) returning false; `forTasks` exposes `counts` for two chars and the stored `sent`; `resetIfIdle` resets when no plans and leaves data when one plan exists; a Plan 1 `Tasks.progress` mail step reads `forTasks` output correctly (integration check).
- [ ] **Steps 2–4.** **Step 5:** Commit `feat(core): task observations`.

---

### Task 6: Price sources

**Files:** Create `Core/PriceSources.lua`; Test `spec/pricesources_spec.lua`

**Interfaces:**
- Produces:
  - `ns.PriceSources.ORDER = { "TSM", "Auctionator", "Auctioneer" }`; `"Builtin"` is always available.
  - `ns.PriceSources.detect(env) -> { name, ... }` — available names in `ORDER`, then `"Builtin"`. `env` is `_G` in game, a fake table in tests. TSM available iff `env.TSM_API.GetCustomPriceValue` is a function; Auctionator iff `env.Auctionator.API.v1.GetAuctionPriceByItemID`; Auctioneer iff `env.AucAdvanced.API.GetMarketValue`.
  - `ns.PriceSources.resolve(setting, env) -> name` — `"auto"` or an unavailable name → first detected (so `"Builtin"` when none).
  - `ns.PriceSources.adapter(name, env) -> fn(itemID) -> copper|nil | nil` — `"Builtin"` → nil. TSM: `GetCustomPriceValue("dbmarket", "i:" .. itemID)`; Auctionator: `GetAuctionPriceByItemID("CheapestCrafting", itemID)`; Auctioneer: `GetMarketValue("item:" .. itemID)`. Each call in `pcall`; a non-number or error → nil; numbers are `math.floor`ed.

- [ ] **Step 1: Tests** — detect with only TSM → `{ "TSM", "Builtin" }`; none → `{ "Builtin" }`; `resolve("auto")` picks TSM; `resolve("Auctionator")` when absent → TSM; TSM adapter passes `"dbmarket"` and `"i:2589"` and floors `33.7` → 33; an erroring or string-returning source → nil; `adapter("Builtin")` is nil.
- [ ] **Steps 2–4.** **Step 5:** Commit `feat(core): third-party price sources`.

---

### Task 7: Session — everything a window needs in one call

**Files:** Modify `Core/RecipeDB.lua`; Create `Core/Session.lua`; Test `spec/recipedb_spec.lua`, `spec/session_spec.lua`

**Interfaces:**
- Consumes: Plan 1 `PriceService.new`, `Planner.solveAll`, `ShoppingList.build`, `Tasks.generate/pendingFor`, `ChainSolver.solve`, `Profit.compute`; `VendorDB.flatten` (Task 3); `Obs.forTasks` (Task 5).
- Produces:
  - `ns.RecipeDB.reachableItems(db, recipeIDs, maxDepth) -> { [itemID] = true }` — every output and reagent item reachable from those recipes through `producers`, cycle-safe, at most `maxDepth` (12) levels.
  - `ns.RecipeDB.ownedCrafters(db, recipeID, ctx, holder) -> { charKey, ... }` — every owned character that `ownedCrafter` rules allow (holder/current always if they know it; others only with the profession included; BoP → holder only), ordered: `ownedCrafter`'s pick first, then the rest alphabetically.
  - `ns.Session.context(global, charKey) -> ctx` — `{ current = charKey, includedProfessions = global.includedProfessions, guildies = global.guildies }`.
  - `ns.Session.prices(global, faction, adapter, now) -> ps` — `PriceService.new{ vendor = VendorDB.flatten(global.vendors, faction), scrapes = global.scrapes, adapter = adapter, now = now }`.
  - `ns.Session.compute{ global, charKey, faction, inventory, adapter, now } -> { ctx, ps, planned, list, steps, obs, pending }` — `planned = Planner.solveAll(global.store, global, ctx, ps, inventory)`; `list = ShoppingList.build(planned, ps, { now = now() })`; `steps = Tasks.generate(planned, ctx)`; `obs = Obs.forTasks(global)`; `pending = Tasks.pendingFor(steps, obs, global.overrides, charKey)`. (`global` serves as Plan 1's `db`: it has `recipes`, `known`, `chars`, `items`.)
  - `ns.Session.chain{ global, charKey, faction, inventory, adapter, now, recipeID, quantity, choices, crafterChoices } -> { result, profit, sell = { unit, source, age } }` — `result = ChainSolver.solve(...)`; `sell` from `ps:ahUnit(product)`; `profit = Profit.compute(result.full, recipe, sell.unit)`.

- [ ] **Step 1: Tests** (fixture world adapted: `global = DB.ensure(...)` filled from `F.world()` tables)
  - `reachableItems` for gloves → `{4307, 2996, 2589, 2320}`; loop recipes terminate.
  - `ownedCrafters`: Main + Alt know 2963 → `{"Main-R", "Alt-R"}` with holder Main; Tailoring unticked → `{"Main-R"}`.
  - `compute` with one gloves plan → `list.ahTotal == 40`, `#steps == 4`, `pending == 4` for Main-R and 0 for Alt-R.
  - `chain` for gloves ×1, sell 200 → `profit.profit == 140`; for 9005 ×1 `profit.fullChainCost == 10` (proves `result.full` is used).
  - `prices` honours faction: an Alliance-only vendor is ignored for `"Horde"`.
- [ ] **Steps 2–4.** **Step 5:** Commit `feat(core): session view-model`.

---

### Task 8: Craft Chain rows and the options table

**Files:** Create `Core/ChainView.lua`, `Core/OptionsTable.lua`; Test `spec/chainview_spec.lua`, `spec/optionstable_spec.lua`

**Interfaces:**
- Consumes: `ChainSolver` result (Plan 1), `RecipeDB.ownedCrafters` (Task 7), `Capture.CRAFTING` (Task 4), `PriceSources.detect` (Task 6).
- Produces:
  - `ns.ChainView.rows(result, expanded, nameOf) -> { row, ... }` — walks `result.market` depth-first. `row = { node, actual, path, indent, name, expandable, expanded, cheaper, marker }`:
    - `actual` = node with the same `path` in `result.actual`, or nil (covered by an owned parent).
    - `expandable` = node has children; `expanded` = `expanded[path]` if set, else `true` for the root, else `node.defaultChoice == "craft"` (spec: lines where crafting is cheaper start expanded). Children appear only under expanded rows.
    - `cheaper` = `"craft"` if both costs known and `craftCost < buyCost`, `"buy"` if both known and `buyCost <= craftCost`, the known one if only one is known, nil if neither.
    - `marker` = `"loop"`/`"depth"`/`"noprice"` from `node.flag`, else `"guildie"` if `#node.guildies > 0` and `node.crafter` is not in `node.guildies`, else nil.
    - `name` = `nameOf(itemID)` or `"Item #" .. itemID` when that returns nil.
  - `ns.ChainView.summary(result) -> { { itemID, quantity }, ... }` — `result.raw` sorted by itemID.
  - `ns.ChainView.toggleChoice(choices, row)` — sets `choices[row.path]` to the opposite of `row.node.choice`.
  - `ns.ChainView.nextCrafter(candidates, current) -> charKey|nil` — cycles through `candidates` (owned crafters then guildies); after the last returns nil (= back to default).
  - `ns.OptionsTable.build(global, profile, api) -> AceConfig table` — `api = { env, realm, showChangelog = fn }`. Groups:
    - `professions`: one `toggle` per name in `Capture.CRAFTING ∪ names in any chars[*].professions that are in CRAFTING`, ordered by name; `get/set` on `global.includedProfessions[name]`; `desc` = `"Characters: A-R, B-R"` (sorted) or `"No characters yet"`; the toggle `name` includes the character list in grey (`|cff888888…|r`) when there are any.
    - `guildies`: an `input` "Add crafter (Name-Realm)" whose `set` stores `DB.normalizeName(value, api.realm)` as a new `global.guildies` key, plus, per guildie, a `multiselect` of `Capture.CRAFTING` (get/set `global.guildies[key][prof]`) and a `Remove` execute.
    - `priceSource`: `select` with values `"auto"` + `PriceSources.detect(api.env)`; get/set `profile.priceSource`.
    - `priceGuardPct`: `range` 0–100 step 1; get/set `profile.priceGuardPct`.
    - `showChangelog`: `toggle`; `changelog`: `execute` calling `api.showChangelog`.

- [ ] **Step 1: Tests**
  - Rows for gloves ×1: root then Bolt (expanded, cheaper `"craft"`), Linen under Bolt, Thread; collapsing Bolt (`expanded["4307/2996"] = false`) hides Linen.
  - `uses a placeholder name for uncached items`: `nameOf` returning nil → `"Item #2589"`.
  - `actual` is nil for Linen when the inventory owns both bolts (bolt `crafts == 0`).
  - Loop recipe 9002 → the inner 9200 row has `marker == "loop"`; guildie available for bolts (Main doesn't know 2963, Bob does) → bolt `marker == "guildie"`.
  - `toggleChoice` on the craft bolt row sets `"buy"`; `nextCrafter({"Alt-R","Bob-R"}, nil) == "Alt-R"`, `("Alt-R") == "Bob-R"`, `("Bob-R") == nil`.
  - Options: Tailoring toggle desc `"Characters: Alt-R, Main-R"`; setting it false writes `includedProfessions.Tailoring = false`; `priceSource.values` contains `auto`, `TSM`, `Builtin` with a fake TSM env; `priceGuardPct` range is 0–100 with get returning 20 by default; the guildie input's `set("Bob")` with `api.realm = "R"` creates `global.guildies["Bob-R"]`.
- [ ] **Steps 2–4.** **Step 5:** Commit `feat(core): craft chain rows and options table`.

---

### Task 9: Addon core, characters and professions capture

**Files:** Modify `Main.lua`; Create `Game/Characters.lua`, `Game/Professions.lua`; Modify TOC

**Interfaces:**
- Consumes: `DB.*` (Task 2), `Capture.*` (Task 4), `PriceSources` (Task 6), `Session` (Task 7).
- Produces (`ns.App`, the AceAddon object created with `LibStub("AceAddon-3.0"):NewAddon("CheapestCrafting", "AceEvent-3.0", "AceConsole-3.0")`):
  - `App.db` (AceDB `CheapestCraftingDB`, `{ profile = DB.PROFILE_DEFAULTS }`, default profile `true`); `App.global` = `DB.ensure(App.db.global)`.
  - `App.charKey`, `App.faction` (`UnitFactionGroup("player")`).
  - `App:Adapter()` → `PriceSources.adapter(PriceSources.resolve(profile.priceSource, _G), _G)`.
  - `App:Inventory()` → `{ [itemID] = C_Item.GetItemCount(itemID, true) }` over `RecipeDB.reachableItems` of all plan recipes plus the Craft Chain's current recipe.
  - `App:Compute()` → `Session.compute{ ..., now = time }` cached until `App:Invalidate()`.
  - `App:Refresh()` → `Invalidate`, then calls `refresh()` on each registered window (`App:RegisterWindow(win)`).
  - `App.selectedRecipeID` and the message `"CC_RECIPE_SELECTED"` (AceEvent `SendMessage`) when it changes.
- [ ] **Step 1:** `Main.lua`: create the addon; `OnInitialize` sets up the DB; `OnEnable` sets `charKey = DB.charKey(UnitName("player"), GetNormalizedRealmName())`, `DB.ensureChar`, faction; registers slash `/cc` (args: none → Task List, `list` → Shopping List, `options`, `changelog`; windows register these handlers in Tasks 12–14 via `App.commands[name] = fn`).
- [ ] **Step 2:** `Game/Characters.lua`: on `PLAYER_LOGIN` and `SKILL_LINES_CHANGED`, build `{ { name, skill } }` from `GetProfessions()` indices via `GetProfessionInfo(i)` (1st return name, 3rd skill) and call `Capture.storeProfessions`.
- [ ] **Step 3:** `Game/Professions.lua`:
  - On `TRADE_SKILL_SHOW`, `TRADE_SKILL_LIST_UPDATE`, `TRADE_SKILL_DATA_SOURCE_CHANGED`: if `C_TradeSkillUI.IsTradeSkillReady()`, capture once per profession per open (debounce 0.5 s with `C_Timer.After`). Profession name from `C_TradeSkillUI.GetBaseProfessionInfo().professionName`. `linked` = `(C_TradeSkillUI.IsTradeSkillLinked and C_TradeSkillUI.IsTradeSkillLinked()) or (C_TradeSkillUI.IsTradeSkillGuild and C_TradeSkillUI.IsTradeSkillGuild()) or (C_TradeSkillUI.IsNPCCrafting and C_TradeSkillUI.IsNPCCrafting())`. For each `GetAllRecipeIDs()` id: `GetRecipeInfo(id)` (`learned`, `name`), `GetRecipeSchematic(id, false)` → `Capture.recipeFromSchematic`. Process in chunks of 50 per frame (`C_Timer.After(0, …)`), then `Capture.storeProfession` and record `items[output].bop` from `C_Item.GetItemInfo(output)` 14th return when available. Then `App:Refresh()`.
  - Selected recipe: `EventRegistry:RegisterCallback("ProfessionsRecipeListMixin.Event.OnRecipeSelected", function(_, recipeInfo) … end, App)`; on `TRADE_SKILL_SHOW`, also read `ProfessionsFrame.CraftingPage.SchematicForm:GetRecipeInfo()` when that method exists (pcall). Set `App.selectedRecipeID` and send `"CC_RECIPE_SELECTED"`.
- [ ] **Step 4:** TOC lists the new files; `make test` → PASS (compile + TOC + all Core tests).
- [ ] **Step 5:** Commit `feat: addon core, character and profession capture`.

---

### Task 10: Merchant, inventory, mail and craft capture

**Files:** Create `Game/Merchant.lua`, `Game/Inventory.lua`, `Game/Mail.lua`, `Game/Crafting.lua`; Modify TOC

**Interfaces:**
- Consumes: `Capture.merchantRecord`, `VendorDB.record`, `Obs.*`, `DB.normalizeName`, `App:Refresh`.
- [ ] **Step 1:** `Game/Merchant.lua`: on `MERCHANT_SHOW` and `MERCHANT_UPDATE`, for `i = 1..GetMerchantNumItems()`: `Capture.merchantRecord(C_MerchantFrame.GetItemInfo(i), GetMerchantItemID(i), UnitName("npc"), GetZoneText(), UnitFactionGroup("npc") or "Neutral", time())` → `VendorDB.record(global.vendors, id, rec)`. Then `App:Refresh()`.
- [ ] **Step 2:** `Game/Inventory.lua`: on `PLAYER_ENTERING_WORLD`, `BAG_UPDATE_DELAYED`, `BANKFRAME_OPENED`, `PLAYERBANKSLOTS_CHANGED` (each registered with `pcall`), snapshot `chars[charKey].counts = { [id] = C_Item.GetItemCount(id, true) }` over the reachable items of all plans, set `countsAt = time()`, then `App:Refresh()` (throttled to once per 0.5 s).
- [ ] **Step 3:** `Game/Mail.lua`:
  - `hooksecurefunc("SendMail", function(recipient) … end)`: read attachments `i = 1..ATTACHMENTS_MAX_SEND` with `GetSendMailItem(i)` (2nd return itemID, 4th count; if itemID isn't a number, parse `GetSendMailItemLink(i)` for `item:(%d+)`); store `pending = { to = DB.normalizeName(recipient, realm), items = {…} }`.
  - `MAIL_SEND_SUCCESS` → `Obs.commitMail(global.obs, charKey, pending)`, clear, `App:Refresh()`. `MAIL_FAILED` → clear.
  - `hooksecurefunc("TakeInboxItem", function(index, attachIndex) … end)` and `hooksecurefunc("AutoLootMailItem", function(index) … end)`: sender = 3rd return of `GetInboxHeaderInfo(index)`, normalized; item = `GetInboxItem(index, attach)` (2nd itemID, 4th count) for the one attachment or all `ATTACHMENTS_MAX_RECEIVE`; `Obs.addReceived(global.obs, charKey, sender, itemID, count)`; `App:Refresh()`.
  - On `MAIL_SHOW`: if the current character has pending `mail` steps, open the Task List (Task 13 registers `App.commands.tasks`).
- [ ] **Step 4:** `Game/Crafting.lua`: `UNIT_SPELLCAST_SUCCEEDED` with `unit == "player"` → `Obs.onSpell(global.obs, global.recipes, charKey, spellID)`; refresh when it returns true.
- [ ] **Step 5:** TOC; `make test` → PASS. **Step 6:** Commit `feat: merchant, inventory, mail and craft capture`.

---

### Task 11: Craft Chain window

**Files:** Create `UI/CraftChain.lua`; Modify TOC

**Interfaces:**
- Consumes: `Session.chain` (Task 7), `ChainView.*` (Task 8), `Money.format`, `Plans.add`, `RecipeDB.ownedCrafters`, `App` (Task 9). The Task List tab content comes from `ns.TaskListView.render(container)` (Task 13); until Task 13 lands, the tab shows "Task List arrives in the next task" — Task 13 replaces it.
- [ ] **Step 1:** Window: an AceGUI `Frame` (title "Cheapest Crafting"), its `.frame` anchored `TOPLEFT` to `ProfessionsFrame`'s `TOPRIGHT` (+4, 0), height matched to `ProfessionsFrame` on show. Shown/hidden with `ProfessionsFrame:HookScript("OnShow"/"OnHide")` (hook when `ProfessionsFrame` exists at enable, or on `ADDON_LOADED` of `Blizzard_Professions`). Closing it with its own close button only hides our frame. AceGUI `TabGroup` with tabs `chain` ("Chain") and `tasks` ("Task List").
- [ ] **Step 2:** Chain tab, top to bottom:
  - Recipe name (from `global.recipes[App.selectedRecipeID].name`) or "Select a recipe".
  - "How many to make" `EditBox` (numbers; on enter → re-solve; empty/invalid → 1).
  - Tree in a `ScrollFrame`: one row per `ChainView.rows` entry — indent `row.indent * 12` px, expand toggle `[+]/[-]` when `expandable`, name, needed (and `owned`/`toMake` from `row.actual` as "have N"), "Buy: <Money>" and "Craft: <Money>" with the `row.cheaper` one in green (`|cff20ff20`), a Buy/Craft toggle button (`ChainView.toggleChoice`, only when the node has a craftable route or a `choices` override), crafter label (`node.crafter`, click cycles `ChainView.nextCrafter(ownedCrafters ∪ node.guildies, crafterChoices[path])` and stores it in `crafterChoices`), marker text for `row.marker` (`"loop"`, `"depth limit"`, `"no price — scrape at AH"`, `"guildie can craft"`).
  - Summary: "Raw materials" from `ChainView.summary` with names and quantities; "left over" lines from `result.leftovers`.
  - Profit panel from `profit`: Base crafting cost, Full chain cost, Saved by crafting, AH sell `<unit> (<source>, <age>) × <quantityMade> = <sellTotal>`, Profit — with small grey fine print "after 5% AH cut" under it. Any nil shows `Money.format(nil)`.
  - "Add to Shopping List" button: `Plans.add(global.store, recipeID, quantity, copy(choices), copy(crafterChoices), App.charKey, time())`, then `App:Refresh()` and a chat line "Added N × <name> to the shopping list".
- [ ] **Step 3:** State: `choices`, `crafterChoices`, `expanded` reset when the selected recipe changes (`CC_RECIPE_SELECTED`). Re-render on `App:Refresh()` via `App:RegisterWindow`.
- [ ] **Step 4:** TOC; `make test` → PASS. **Step 5:** Commit `feat(ui): craft chain window`.

---

### Task 12: Shopping List window and its buttons

**Files:** Create `UI/ShoppingList.lua`; Modify TOC

**Interfaces:**
- Consumes: `App:Compute().list` (Task 7 `ShoppingList.build` output), `Money.format`.
- Produces: `App.commands.list = function() ShoppingWindow:Toggle() end`.
- [ ] **Step 1:** Standalone AceGUI `Frame` ("Shopping List"), view-only, rebuilt every time it opens and on refresh while shown. Header label = `list.label` ("Estimated Prices" / "Actual Prices"). Sections "Auction House", "Vendor", "Done" (`Heading` widgets). Row text: name, `toBuy` ("need X, have Y" when `have > 0`), unit price, cost; AH rows add " (short)" in orange when `short`, "stale" in grey when `ageSeconds` > 3600, and "no price — scrape at AH" when `cost` is nil; vendor rows add "<vendor>, <zone>" and "(sold in N)" when `lot > 1`. Footer: "Vendor subtotal: …", "AH total: …" plus " + N unpriced" when `ahUnpriced > 0`. Empty list → "Nothing to buy. Add a recipe from the Craft Chain window."
- [ ] **Step 2:** Our own "Shopping List" `UIPanelButtonTemplate` buttons: one parented to `ProfessionsFrame` (anchored `BOTTOMRIGHT` of it, outside its existing controls: `TOPRIGHT` of the button to `BOTTOMRIGHT` of the frame, offset (0, -2)), one parented to `AuctionHouseFrame` the same way (created on `AUCTION_HOUSE_SHOW` if the frame wasn't loaded at enable). Each only opens the list.
- [ ] **Step 3:** TOC; `make test` → PASS. **Step 4:** Commit `feat(ui): shopping list window`.

---

### Task 13: Task List, minimap button, login message

**Files:** Create `UI/TaskList.lua`, `UI/Minimap.lua`; Modify `UI/CraftChain.lua` (tab content), TOC

**Interfaces:**
- Consumes: `App:Compute()` (`steps`, `obs`, `pending`), `Tasks.progress/isDone`, `Plans.ordered/cancel`, `Obs.resetIfIdle`.
- Produces: `ns.TaskListView.render(container)` (used by the standalone window and the Craft Chain tab); `App.commands.tasks`; `/cc` with no args opens the Task List.
- [ ] **Step 1:** `TaskListView.render`: one line per step in `steps` order: checkbox (checked = `Tasks.isDone(step, obs, overrides)`; clicking sets `global.overrides[step.id] = not isDone`, a second "auto" link clears the override when one is set), text by kind — `Buy N <item>` / `Mail N <item> to <to>` / `Craft <crafts>× <recipe name> on <char>` / `Waiting on N <item> from <from>` — progress `have/target` from `Tasks.progress`, and the line in yellow when `step.char == App.charKey`. Below: "Plans" heading with each plan (`Plans.ordered`): `<quantity> × <recipe name>` and a "Remove" button → `Plans.cancel`, `Obs.resetIfIdle(global)`, `App:Refresh()`.
- [ ] **Step 2:** Standalone AceGUI `Frame` ("Task List") using `render`; Craft Chain's `tasks` tab uses the same `render`.
- [ ] **Step 3:** Login message: on `PLAYER_LOGIN` + 5 s (`C_Timer.After`), if `App:Compute().pending > 0`, print `"|cff33ff99Cheapest Crafting:|r N tasks waiting — /cc"` (one line).
- [ ] **Step 4:** `UI/Minimap.lua`: a 31×31 `Button` parented to `Minimap` with the standard tracking-border look (`Interface\\Minimap\\MiniMap-TrackingBorder` overlay, icon `Interface\\Icons\\Trade_BlackSmithing`), positioned on the minimap edge at `profile.minimap.angle` (radius 80), draggable around the edge (updates the angle). Left-click → Task List; right-click → Shopping List; tooltip "Cheapest Crafting — Left: tasks, Right: shopping list". Hidden when `profile.minimap.hide`.
- [ ] **Step 5:** TOC; `make test` → PASS. **Step 6:** Commit `feat(ui): task list, minimap button, login message`.

---

### Task 14: Options, changelog popup, release 0.2.0

**Files:** Create `UI/Options.lua`, `UI/Changelog.lua`; Modify `CHANGELOG.md`, `Changelog.lua` (regenerated), TOC (`## Version: 0.2.0`), `README.md`

**Interfaces:**
- Consumes: `OptionsTable.build` (Task 8), `Versioning.shouldShow/since`, `ns.Changelog`.
- [ ] **Step 1:** `UI/Options.lua`: `LibStub("AceConfig-3.0"):RegisterOptionsTable("CheapestCrafting", function() return OptionsTable.build(global, profile, { env = _G, realm = GetNormalizedRealmName(), showChangelog = … }) end)`; `AceConfigDialog:AddToBlizOptions("CheapestCrafting", "Cheapest Crafting")`; `App.commands.options` opens it with `AceConfigDialog:Open("CheapestCrafting")`. Option changes call `App:Refresh()`; minimap hide toggles the button.
- [ ] **Step 2:** `UI/Changelog.lua`: AceGUI `Frame` listing entries (`## version - date` as headings, lines as bullets). `App.commands.changelog` shows all entries. On `PLAYER_LOGIN` + 3 s: current version = `C_AddOns.GetAddOnMetadata("CheapestCrafting", "Version")`; if `Versioning.shouldShow(global.lastSeenVersion, current, profile.showChangelog)`, show `Versioning.since(ns.Changelog, global.lastSeenVersion)`; always then set `global.lastSeenVersion = current`.
- [ ] **Step 3:** `CHANGELOG.md` gets `## [0.2.0] - <date of this task>` with bullets: windows (Craft Chain, Shopping List, Task List), capture (professions/recipes, vendors, bags/bank, mail, crafts), TSM/Auctionator/Auctioneer price sources, Options, minimap button, changelog popup. TOC `## Version: 0.2.0`. Run `make changelog`. README: install via `make libs && make install WOW_ADDONS=…`, `/cc` commands, the Plan 3 features still to come (AH scrape, Buy next, vendor Buy all).
- [ ] **Step 4:** `make test` → PASS (TOC version = CHANGELOG version, generated changelog matches).
- [ ] **Step 5:** Commit `feat: options, changelog popup, release 0.2.0`.

---

## After this plan: in-game checklist for the user

Give the user these steps (after `make libs && make install WOW_ADDONS=<their AddOns path>`), and ask for the result of each plus any Lua errors (`/console scriptErrors 1`):

1. Log in on a crafter: no errors; `/cc` opens the Task List; Options → AddOns → Cheapest Crafting shows the character next to its professions, ticked.
2. Open Tailoring: the Craft Chain window appears to the right and follows the selected recipe; Bolt of Linen Cloth → Heavy Linen Gloves shows a tree with costs (TSM prices) and a profit panel.
3. Toggle a line Buy/Craft and cycle a crafter; set quantity 3; "Add to Shopping List".
4. Visit a vendor selling thread, then open the Shopping List (button on the profession window, `/cc list`, right-click minimap): thread under Vendor with vendor name/zone.
5. Task List shows buy/craft steps; buy the linen and watch the buy step progress; craft a bolt and watch the craft step tick.
6. On an alt plan: mail reagents to the alt; the mail step ticks after sending; on the alt, `/cc` shows its steps highlighted and the login message appears.
7. Remove the plan; the Task List empties.
8. `/reload`: the changelog popup does not reappear; `/cc changelog` shows it.
