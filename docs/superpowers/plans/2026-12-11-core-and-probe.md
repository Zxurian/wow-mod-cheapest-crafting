# CheapestCrafting — Plan 1: Scaffold, API Probe and Core Logic

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Stand up the repo and toolchain, ship the throwaway `/ccdebug` API probe for the user to run in WoW: Forever, and build every piece of maths the addon depends on as pure Lua with tests.

**Architecture:** Core modules in `Core/*.lua` use the standard addon file signature `local _, ns = ...` and attach one table each to `ns` (`ns.Listings`, `ns.PriceService`, …). They make **no WoW API calls**, so busted can load them with a fake `ns`. Plans 2 and 3 add the WoW-facing layer (data capture, windows, options, AH) on top, once the probe results are in.

**Tech Stack:** Lua 5.1 (WoW's dialect), busted (via a project-local hererocks install), BigWigs packager `.pkgmeta`, Ace3 (embedded at package time; used from Plan 2).

**Spec:** `docs/superpowers/specs/2026-12-11-cheapest-crafting-design.md`

**Plan series (scope split):**
- **Plan 1 (this):** scaffold, probe, core logic, versioning.
- **Plan 2 (after probe results):** saved data, character/profession/inventory/merchant/mail capture, price adapters, Options, Craft Chain / Shopping List / Task List windows, changelog popup, login message.
- **Plan 3 (after probe results):** AH scrape, passive capture, Buy next + price guard, vendor "Buy all".

## Global Constraints

- Target: WoW: Forever only. Other versions are a README future TODO.
- Money is always an integer number of **copper**. Unknown price is `nil`, never `0`; `nil` propagates through sums.
- Core files: Lua 5.1 syntax only (no `goto`, no integer division `//`, no `table.unpack` — use `unpack`). No WoW globals.
- Depth limit: **12** levels. AH cut: **5%** (`floor(total * 0.95)`). Price guard default: **20%**.
- Character keys are `"Name-Realm"`.
- The debug probe must never be packaged: `.pkgmeta` ignores `debug/`.
- Never move, hide, resize or modify Blizzard frames (relevant from Plan 2; the probe only reads).
- Every commit message ends with:
  ```
  Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>
  ```

## Review Focus

1. **Missing prices:** any `nil` price must yield `nil` cost upstream (shown as "no price"), never be counted as free. → ChainSolver Task 6 test `nil buy price is never treated as free`.
2. **Two plans needing the same intermediate:** owned items go to the older plan first; the newer plan crafts/buys the rest. → Planner Task 9 test `allocates owned intermediates in plan order`.
3. **Leftover output reused inside one chain:** surplus from one craft should satisfy a later need for the same item before crafting again. → ChainSolver Task 6 test `reuses leftovers within a chain`.
4. **Scrape has fewer listings than needed:** cost covers what's listed and the row is marked short, not silently priced as complete. → Listings Task 3 test `reports shortfall` + ShoppingList Task 10 test `marks short rows`.
5. **Bad quantity input (0, negative, fractional):** solver clamps to at least 1 whole item. → ChainSolver Task 5 test `clamps quantity`.

---

## File Structure

```
CheapestCrafting.toc          addon manifest (Task 12)
.pkgmeta                      packager config: externals (Ace3), ignore list (Task 1)
.gitignore  .busted  Makefile toolchain + test runner (Task 1)
README.md  CHANGELOG.md       docs (Task 12)
Changelog.lua                 GENERATED from CHANGELOG.md (Task 12)
tools/gen_changelog.lua       generator (Task 12)
Core/Listings.lua             cost of N units across AH listings
Core/PriceService.lua         one place every window gets prices from
Core/RecipeDB.lua             recipe lookups + who can craft
Core/ChainSolver.lua          reagent tree, buy-vs-craft, rounding, loops, inventory
Core/Profit.lua               profit panel numbers
Core/Plans.lua                plan store (add / cancel / order)
Core/Planner.lua              solve all plans with shared inventory
Core/ShoppingList.lua         AH / Vendor / Done sections, totals, label
Core/Tasks.lua                task generation + progress
Core/Versioning.lua           changelog-on-update decisions
spec/helper.lua               loads Core files into a fake ns
spec/fixtures.lua             shared test world (linen chain)
spec/*_spec.lua               tests
debug/CheapestCrafting_Debug/ throwaway probe addon (Task 2, never packaged)
```

## Shared test fixture (used from Task 4 on)

`spec/fixtures.lua` returns `F.world()` giving fresh tables each call:

| ID | Item | Notes |
|---|---|---|
| 2589 | Linen Cloth | AH 10c |
| 2996 | Bolt of Linen Cloth | AH 30c; recipe **2963**: 2× 2589 → 1 (Tailoring) |
| 2320 | Coarse Thread | vendor 10c (vendor "Tailoring Supplies", zone "Stormwind") |
| 4307 | Heavy Linen Gloves | AH sell 200c; recipe **3840**: 2× 2996 + 1× 2320 → 1 (Tailoring) |
| 9100 | Widget | recipe **9001**: 1× 2589 → 3 (Engineering) |
| 9200 / 9201 | Loop A / Loop B | recipe **9002**: 1× 9201 → 9200; recipe **9003**: 1× 9200 → 9201 (Alchemy). No prices. |
| 9300 | Wool | AH 5c |
| 9400 | Padding | recipe **9004**: 1 slot, qty 3, items {2589, 9300} → 1 (Tailoring) |
| 9600 | Linen Belt | recipe **3841**: 2× 2996 → 1 (Tailoring); AH sell 150c |
| 9401 / 9500 | Gear / Gadget | recipe **9006**: 1× 9100 → 9401; recipe **9005**: 2× 9100 + 1× 9401 → 9500 (Engineering) |

`ctx = { current = "Main-R", includedProfessions = { Tailoring = true, Engineering = true, Alchemy = true }, guildies = {} }`; `Main-R` knows all recipes; `chars["Alt-R"]` exists with Tailoring but knows nothing unless a test adds it.

Expected anchor numbers (Gloves ×1, market): Bolt buy 60 vs craft 40 → **craft**; full chain **50**; base **70**; saved **20**; sell 200 → after cut **190**; profit **140**.

---

### Task 1: Repo scaffold and toolchain

**Files:**
- Create: `.gitignore`, `.busted`, `Makefile`, `.pkgmeta`, `spec/helper.lua`, `spec/smoke_spec.lua`, `Core/Listings.lua` (empty module stub)

**Interfaces:**
- Produces: `make setup` (installs Lua 5.1 + LuaRocks + busted into `./.lua/`), `make test` (runs `.lua/bin/busted`), `require("spec.helper").load(...names)` → fresh `ns` with those `Core/<name>.lua` files loaded in order, each called as `chunk("CheapestCrafting", ns)`.

- [ ] **Step 1:** `.gitignore`: `.lua/`, `Libs/`, `.release/`, `tools/hererocks.py`.
- [ ] **Step 2:** `Makefile` targets:
  - `setup`: download `https://raw.githubusercontent.com/luarocks/hererocks/master/hererocks.py` to `tools/hererocks.py`; `python3 tools/hererocks.py .lua -l5.1 -rlatest`; `.lua/bin/luarocks install busted`.
  - `test`: `.lua/bin/busted`.
  - `changelog`: `.lua/bin/lua tools/gen_changelog.lua CHANGELOG.md Changelog.lua` (tool arrives in Task 12).
- [ ] **Step 3:** `.busted`: `return { default = { ROOT = {"spec"}, pattern = "_spec", lpath = "./?.lua;./spec/?.lua" } }`.
- [ ] **Step 4:** `.pkgmeta`: `package-as: CheapestCrafting`; `ignore:` `debug`, `spec`, `tools`, `docs`, `Makefile`, `.busted`; `externals:` `Libs/LibStub` → `https://repos.curseforge.com/wow/libstub/trunk`, `Libs/CallbackHandler-1.0` → `https://repos.curseforge.com/wow/callbackhandler/trunk/CallbackHandler-1.0`, and `Libs/AceAddon-3.0`, `AceDB-3.0`, `AceEvent-3.0`, `AceConsole-3.0`, `AceGUI-3.0`, `AceConfig-3.0` → `https://repos.curseforge.com/wow/ace3/trunk/<name>`.
- [ ] **Step 5:** Write `spec/helper.lua` and `spec/smoke_spec.lua`:
  ```lua
  local H = require("spec.helper")
  describe("helper", function()
    it("loads a Core module into ns", function()
      local ns = H.load("Listings")
      assert.is_table(ns.Listings)
    end)
  end)
  ```
- [ ] **Step 6:** Run `make test` → FAIL (`Core/Listings.lua` missing). Create stub `local _, ns = ... ; ns.Listings = {}`. Run `make setup && make test` → 1 success.
- [ ] **Step 7:** Commit `chore: scaffold repo, toolchain and packaging config`.

---

### Task 2: `/ccdebug` API probe (throwaway)

Never packaged. Deliverable is a report the user produces in game. No tests.

**Files:**
- Create: `debug/CheapestCrafting_Debug/CheapestCrafting_Debug.toc`, `debug/CheapestCrafting_Debug/Probe.lua`

**Interfaces:**
- Produces: SavedVariable `CheapestCraftingDebugDB = { runs = { [label] = { ... } } }`, written to `WTF/Account/<ACCOUNT>/SavedVariables/CheapestCrafting_Debug.lua` on `/reload` — the user sends this file back.

- [ ] **Step 1:** TOC: `## Interface: 120105, 120100, 120001, 120000, 110207`, `## Title: CheapestCrafting Debug Probe`, `## SavedVariables: CheapestCraftingDebugDB`, file `Probe.lua`. README note: if it shows as out of date, tick "Load out of date AddOns".
- [ ] **Step 2:** `Probe.lua` — helpers `exists(path)` (dotted global path → `type(...)`), `dump(value, depth≤4)` (table → plain table copy with tostring'd leaves), `record(label, data)` (stores under `runs[label]` with `time()`, prints one summary line).
- [ ] **Step 3:** `/ccdebug all` records `env`:
  - `{GetBuildInfo()}` (all returns).
  - Existence of: `C_AuctionHouse` + `SendSearchQuery`, `SendBrowseQuery`, `GetNumCommoditySearchResults`, `GetCommoditySearchResultInfo`, `GetNumItemSearchResults`, `GetItemSearchResultInfo`, `StartCommoditiesPurchase`, `ConfirmCommoditiesPurchase`, `PlaceBid`, `ReplicateItems`, `MakeItemKey`; Classic `QueryAuctionItems`, `GetNumAuctionItems`, `GetAuctionItemInfo`, `PlaceAuctionBid`, `CanSendAuctionQuery`; frames `AuctionHouseFrame`, `AuctionFrame`.
  - `C_TradeSkillUI` + `GetAllRecipeIDs`, `GetRecipeInfo`, `GetRecipeSchematic`, `GetBaseProfessionInfo`, `GetChildProfessionInfo`, `IsTradeSkillReady`, `GetTradeSkillLine`; `GetProfessions`, `GetProfessionInfo`; Classic `GetNumTradeSkills`, `GetTradeSkillInfo`, `GetTradeSkillReagentInfo`, `GetNumCrafts`; frames `ProfessionsFrame`, `TradeSkillFrame`.
  - `GetMerchantNumItems`, `GetMerchantItemInfo`, `GetMerchantItemID`, `C_MerchantFrame`, `C_MerchantFrame.GetItemInfo`, `BuyMerchantItem`.
  - `SendMail`, `C_Mail`, `GetInboxItem`, `GetInboxHeaderInfo`, `TakeInboxItem`.
  - `C_Container.GetContainerNumSlots`, `C_Container.GetContainerItemInfo`, `C_Item.GetItemCount`, `C_Bank`, `C_Item.GetItemInfo`, `GetItemInfo`, `C_Item.GetItemInfoInstant`.
  - 3rd party: `TSM_API`, `TSM_API.GetCustomPriceValue`, `Auctionator`, `Auctionator.API.v1.GetAuctionPriceByItemID`, `AucAdvanced`, `AucAdvanced.API.GetMarketValue`.
  - `C_Item.GetItemInfo(2589)` full returns (to confirm bindType position).
  - `C_Item.GetItemCount(2589, true)` (bank flag accepted?).
- [ ] **Step 4:** Event logger: frame registers (pcall each) `TRADE_SKILL_SHOW`, `TRADE_SKILL_LIST_UPDATE`, `TRADE_SKILL_DATA_SOURCE_CHANGED`, `AUCTION_HOUSE_SHOW`, `AUCTION_HOUSE_BROWSE_RESULTS_UPDATED`, `COMMODITY_SEARCH_RESULTS_UPDATED`, `ITEM_SEARCH_RESULTS_UPDATED`, `AUCTION_ITEM_LIST_UPDATE`, `MERCHANT_SHOW`, `MAIL_SHOW`, `MAIL_SEND_SUCCESS`, `BANKFRAME_OPENED`, `BAG_UPDATE_DELAYED`, `UNIT_SPELLCAST_SUCCEEDED`, `TRADE_SKILL_CRAFT_RESULT`; records `{ event, registered = ok }` and the first 3 firings with args under `runs.events`.
- [ ] **Step 5:** `/ccdebug prof` (with a profession open) records `prof`: `GetBaseProfessionInfo()` / `GetTradeSkillLine()`; `#GetAllRecipeIDs()`; counts of `learned == true/false` from `GetRecipeInfo`; full `dump` of `GetRecipeInfo` + `GetRecipeSchematic(id, false)` for the first 3 learned and first 3 **unlearned** recipes (answers: are unlearned recipes listed, and are their reagents readable?).
- [ ] **Step 6:** `/ccdebug merchant` (at a vendor) records `UnitName("npc")`, `GetZoneText()`, `GetMerchantNumItems()`, and for items 1–3 every return of `GetMerchantItemInfo(i)` (or `C_MerchantFrame.GetItemInfo(i)`) and `GetMerchantItemID(i)`.
- [ ] **Step 7:** `/ccdebug ah 2589` (at the AH) runs whichever search API exists (Mainline: `C_AuctionHouse.SendSearchQuery(C_AuctionHouse.MakeItemKey(2589), {}, true)`; Classic: `QueryAuctionItems("Linen Cloth")`), then records the first 5 results from the matching results event.
- [ ] **Step 8:** `/ccdebug bags` records `C_Item.GetItemCount(id)` vs `(id, true)` for 2589 and every return of `C_Container.GetContainerItemInfo(0, 1)`.
- [ ] **Step 9:** Hand-off text for the user (put at top of `Probe.lua` and in the final report): install folder into `Interface/AddOns`, run `/ccdebug all`, `/ccdebug prof` with each profession open, `/ccdebug merchant` at a vendor, `/ccdebug ah 2589` at the AH, `/ccdebug bags`, send one mail and craft one item, then `/reload` and send back `CheapestCrafting_Debug.lua`.
- [ ] **Step 10:** Commit `chore: add throwaway /ccdebug API probe (not packaged)`.

---

### Task 3: Listings — cost of N units across AH listings

**Files:** Modify `Core/Listings.lua`; Test `spec/listings_spec.lua`

**Interfaces:**
- Produces: `ns.Listings.costFor(listings, qty) -> totalCopper, filledQty` — `listings` = array of `{ unitPrice = copper, quantity = n }` in any order; walks cheapest-first; does not mutate input. `qty <= 0` → `0, 0`.

- [ ] **Step 1: Tests**
  ```lua
  it("walks cheapest first (spec example)", function()
    local L = {{unitPrice=200,quantity=20},{unitPrice=100,quantity=10}}
    assert.same({5000, 30}, {ns.Listings.costFor(L, 30)})
  end)
  it("takes a partial listing", function()
    assert.same({1200, 12}, {ns.Listings.costFor({{unitPrice=100,quantity=10},{unitPrice=100,quantity=5}}, 12)})
  end)
  it("reports shortfall", function()
    assert.same({1000, 10}, {ns.Listings.costFor({{unitPrice=100,quantity=10}}, 30)})
  end)
  it("does not reorder caller's table", function() --[[ first element unchanged after call ]] end)
  ```
- [ ] **Step 2:** `make test` → FAIL. **Step 3:** implement. **Step 4:** `make test` → PASS.
- [ ] **Step 5:** Commit `feat(core): listings cost walk`.

---

### Task 4: PriceService and test fixtures

**Files:** Create `Core/PriceService.lua`, `spec/fixtures.lua`, `spec/priceservice_spec.lua`

**Interfaces:**
- Consumes: nothing.
- Produces:
  - `ns.PriceService.new{ vendor = vendorTbl, scrapes = scrapeTbl, adapter = fn|nil, now = fn } -> ps`
    - `vendorTbl[itemID] = { unitPrice, vendor, zone, faction, stock, seenAt }`
    - `scrapeTbl[itemID] = { scannedAt, listings = { {unitPrice, quantity}, ... } }`
    - `adapter(itemID) -> copper|nil` (3rd-party source, Plan 2 supplies it)
  - `ps:ahUnit(itemID) -> copper|nil, source ("adapter"|"scrape"|nil), ageSeconds|nil` — adapter value if non-nil, else lowest scraped `unitPrice`.
  - `ps:vendorUnit(itemID) -> copper|nil, vendorRecord|nil`
  - `ps:buyUnit(itemID) -> copper|nil, where ("vendor"|"ah"|nil)` — cheaper of vendor and AH; tie → `"vendor"`.
  - `ps:scrape(itemID) -> scrapeRecord|nil`
  - `spec/fixtures.lua`: `F.world() -> { db, ctx, ps, scrapes, vendor }` per the fixture table above (AH prices as single-listing scrapes with `quantity = 1000`, `scannedAt = 0`; `now = function() return 100 end`).

- [ ] **Step 1: Tests**
  - `ahUnit` returns adapter price and `"adapter"` when adapter gives a number; falls back to min scrape (`{30,10,20}` → 10, `"scrape"`, age `now - scannedAt`); `nil` when neither.
  - `buyUnit(2320)` → `10, "vendor"`; `buyUnit(2589)` → `10, "ah"`; vendor 10 vs AH 10 → `"vendor"`; unknown → `nil, nil`.
- [ ] **Steps 2–4:** fail → implement → pass.
- [ ] **Step 5:** Commit `feat(core): price service and test fixtures`.

---

### Task 5: RecipeDB and ChainSolver basics (market pass)

**Files:** Create `Core/RecipeDB.lua`, `Core/ChainSolver.lua`; Test `spec/recipedb_spec.lua`, `spec/chainsolver_spec.lua`

**Interfaces:**
- Consumes: `PriceService` (Task 4).
- Produces — data shapes (Plan 2's capture layer must write exactly these):
  ```
  db.recipes[recipeID] = { recipeID, name, profession, output = { itemID, min, max },
                           slots = { { quantity, items = { itemID, ... } }, ... } }
  db.known[recipeID]   = { ["Name-Realm"] = true }
  db.chars[charKey]    = { professions = { [profName] = { skill = n } } }
  db.items[itemID]     = { bop = true|nil }
  ctx = { current = charKey, includedProfessions = { [profName] = true },
          guildies = { [charKey] = { [profName] = true } } }
  ```
- `ns.RecipeDB.producers(db, itemID) -> { recipeID, ... }` ascending.
- `ns.RecipeDB.ownedCrafter(db, recipeID, ctx, holder) -> charKey|nil` — `holder` if it knows it; else `ctx.current` if it knows it; else alphabetically first other known char whose `recipe.profession` is in `includedProfessions`. If `db.items[output].bop`, only `holder` qualifies.
- `ns.RecipeDB.guildieCrafters(db, recipeID, ctx) -> { charKey, ... }` sorted; guildies whose professions include `recipe.profession`.
- `ns.ChainSolver.solve(args) -> result`
  - `args = { recipeID, quantity, db, ctx, prices, inventory = {[itemID]=n}|nil, choices = {[path]="buy"|"craft"}|nil, crafterChoices = {[path]=charKey}|nil, maxDepth = 12 }`
  - `result = { market = node, actual = node, raw = {[itemID]=qty}, leftovers = {[itemID]=qty}, remaining = {[itemID]=n} }` (this task: `market` only; Task 6 adds the rest)
  - `node = { itemID, path, depth, needed, owned, toMake, recipeID, crafter, guildies, crafts, leftover, buyUnit, buyCost, craftCost, cost, choice, defaultChoice, flag, children }`
  - `path`: itemIDs joined by `/` from the root product, e.g. `"4307/2996/2589"`.
  - Root: product of `recipeID`, `needed = max(1, floor(quantity))`, always `choice = "craft"`, crafter `ctx.current`, inventory never applied at root.

- [ ] **Step 1: RecipeDB tests** — `producers(db, 2996)` → `{2963}`; `ownedCrafter` prefers current; when only `Alt-R` knows 2963 and Tailoring included → `"Alt-R"`; Tailoring not included → `nil`; bop output known only by `Alt-R`, holder `Main-R` → `nil`; `guildieCrafters` with `guildies = { ["Bob-R"] = { Tailoring = true } }` → `{"Bob-R"}`.
- [ ] **Step 2: ChainSolver tests (market)**
  ```lua
  it("prices the linen gloves chain", function()
    local r = solve{ recipeID = 3840, quantity = 1 }
    local bolt = child(r.market, 2996)
    assert.equal("craft", bolt.choice); assert.equal(60, bolt.buyCost); assert.equal(40, bolt.craftCost)
    assert.equal(50, r.market.craftCost)
  end)
  it("rounds up to whole crafts and reports leftover", function()
    local r = solve{ recipeID = 9001, quantity = 10 }
    assert.equal(4, r.market.crafts); assert.equal(2, r.market.leftover)
    assert.equal(4, child(r.market, 2589).needed)
  end)
  it("clamps quantity", function()
    for _, q in ipairs({0, -3, 0.4}) do assert.equal(1, solve{ recipeID = 3840, quantity = q }.market.needed) end
    assert.equal(2, solve{ recipeID = 3840, quantity = 2.7 }.market.needed)
  end)
  it("honours a user choice over the default", function()
    local r = solve{ recipeID = 3840, quantity = 1, choices = { ["4307/2996"] = "buy" } }
    local bolt = child(r.market, 2996)
    assert.equal("buy", bolt.choice); assert.equal("craft", bolt.defaultChoice); assert.equal(70, r.market.craftCost)
  end)
  it("picks the cheapest item for a multi-item slot", function()
    local r = solve{ recipeID = 9004, quantity = 1 }
    assert.equal(9300, r.market.children[1].itemID); assert.equal(15, r.market.craftCost)
  end)
  ```
  (`solve` / `child` are local test helpers over `F.world()`.)
- [ ] **Step 3:** fail → **Step 4:** implement. Rules the tests don't fully pin:
  - Node default choice: `craft` iff craftable and `craftCost < buyCost` with `nil` treated as +∞; both `nil` → `buy` with `flag = "noprice"`.
  - Several producer recipes → use the craftable one with lowest `craftCost` (ties: lowest recipeID).
  - Slot pick: lowest `min(buyCost, craftCost)` for the slot quantity; ties → lowest itemID; all `nil` → first listed item.
  - `crafts = ceil(toMake / output.min)`; `leftover = crafts * output.min - toMake`; child `needed = slot.quantity * crafts`.
  - `craftCost` = sum of children's chosen `cost`; any `nil` → `nil`. `cost` = `craftCost` if choice craft else `buyCost`.
  - `guildies` filled from `guildieCrafters` for every node with a producer; a guildie is the crafter only if `crafterChoices[path]` names one.
- [ ] **Step 5:** PASS. **Step 6:** Commit `feat(core): recipe lookups and chain solver market pass`.

---

### Task 6: ChainSolver — loops, depth, inventory pass, leftovers, cross-character

**Files:** Modify `Core/ChainSolver.lua`; Test `spec/chainsolver_spec.lua`

**Interfaces:** completes `result.actual`, `raw`, `leftovers`, `remaining` from Task 5.

- [ ] **Step 1: Tests**
  ```lua
  it("marks a loop and treats it as buy-only", function()
    local r = solve{ recipeID = 9002, quantity = 1 }
    local b = child(r.market, 9201); local a = child(b, 9200)
    assert.equal("loop", a.flag); assert.equal("buy", a.choice); assert.same({}, a.children)
  end)
  it("stops at maxDepth", function()  -- chain fixture of 14 linked recipes built in-test
    local deepest = deepestNode(solve{ recipeID = chainTop, quantity = 1 }.market)
    assert.equal(12, deepest.depth); assert.equal("depth", deepest.flag)
  end)
  it("nil buy price is never treated as free", function()
    w.scrapes[2589] = nil
    local r = solve{ recipeID = 3840, quantity = 1 }
    assert.equal("buy", child(r.market, 2996).choice); assert.equal(70, r.market.craftCost)
    w.scrapes[2996] = nil
    assert.is_nil(solve{ recipeID = 3840, quantity = 1 }.market.craftCost)
  end)
  it("uses owned intermediates in the actual pass only", function()
    local r = solve{ recipeID = 3840, quantity = 1, inventory = { [2996] = 1 } }
    assert.equal(2, child(r.market, 2996).crafts)
    local bolt = child(r.actual, 2996)
    assert.equal(1, bolt.owned); assert.equal(1, bolt.crafts); assert.equal(2, r.raw[2589])
    assert.equal(0, r.remaining[2996] or 0)
  end)
  it("leaves raw leaves un-deducted for the shopping list", function()
    local r = solve{ recipeID = 3840, quantity = 1, inventory = { [2589] = 3 } }
    assert.equal(4, r.raw[2589]); assert.equal(3, r.remaining[2589])
  end)
  it("reuses leftovers within a chain", function()
    -- 9005: slot 1 needs 2x Widget → 1 craft makes 3, 1 left over;
    -- slot 2 Gear needs 1x Widget → taken from that leftover, no second Widget craft
    local r = solve{ recipeID = 9005, quantity = 1 }
    assert.equal(1, r.raw[2589]); assert.equal(0, r.leftovers[9100] or 0)
    assert.equal(0, child(child(r.actual, 9401), 9100).crafts)
  end)
  it("routes crafting to an alt that knows the recipe", function()
    w.db.known[2963] = { ["Alt-R"] = true }
    assert.equal("Alt-R", child(solve{ recipeID = 3840, quantity = 1 }.actual, 2996).crafter)
  end)
  it("uses a guildie only when chosen", function()
    w.db.known[2963] = {}; w.ctx.guildies = { ["Bob-R"] = { Tailoring = true } }
    local auto = child(solve{ recipeID = 3840, quantity = 1 }.actual, 2996)
    assert.equal("buy", auto.choice); assert.same({"Bob-R"}, auto.guildies)
    local chosen = child(solve{ recipeID = 3840, quantity = 1, crafterChoices = { ["4307/2996"] = "Bob-R" } }.actual, 2996)
    assert.equal("Bob-R", chosen.crafter); assert.equal("craft", chosen.choice)
  end)
  ```
- [ ] **Step 2:** fail → **Step 3:** implement:
  - **Loop:** a node whose `itemID` already appears among its ancestors → `flag = "loop"`, buy-only, no children.
  - **Depth:** root depth 0; a node at `depth >= maxDepth` with a producer is not expanded → `flag = "depth"`, buy-only.
  - **Two passes:** market pass (no inventory) fixes every node's `choice`, slot pick and crafter. The actual pass walks the same structure depth-first with those decisions and a copy of `inventory`:
    - craft nodes: `owned = min(pool[item], needed)` taken from the pool, `toMake = needed - owned`, crafts recomputed; if `toMake == 0`, no children. After crafting, `leftover` goes **back into the pool** so later nodes reuse it, and is added to a `produced[item]` tally.
    - `result.leftovers[item] = min(remaining[item], produced[item])` (only positive values) — surplus from crafting that nothing used.
    - buy leaves (including loop/depth/noprice): add `needed` to `raw[itemID]`; the pool is not touched.
  - `remaining` = the pool after the walk.
- [ ] **Step 4:** PASS. **Step 5:** Commit `feat(core): loops, depth limit, inventory pass, cross-character crafters`.

---

### Task 7: Profit

**Files:** Create `Core/Profit.lua`; Test `spec/profit_spec.lua`

**Interfaces:**
- Consumes: `result.market` (Task 5), `ps:ahUnit` (Task 4).
- Produces: `ns.Profit.compute(marketRoot, recipe, sellUnit) -> { baseCost, fullChainCost, saved, quantityMade, sellUnit, sellTotal, sellAfterCut, profit }`. `baseCost` = sum of root children `buyCost`; `fullChainCost` = `marketRoot.craftCost`; `quantityMade = marketRoot.crafts * recipe.output.min`; `sellAfterCut = floor(sellTotal * 0.95)`; any `nil` input → dependent fields `nil`.

- [ ] **Step 1: Tests** — gloves ×1 with sellUnit 200 → `{ baseCost=70, fullChainCost=50, saved=20, quantityMade=1, sellTotal=200, sellAfterCut=190, profit=140 }`; sellUnit `nil` → `profit == nil`, `saved == 20`; floor check: sellUnit 33 ×1 → `sellAfterCut == 31`.
- [ ] **Steps 2–4:** fail → implement → pass. **Step 5:** Commit `feat(core): profit numbers`.

---

### Task 8: Plans store

**Files:** Create `Core/Plans.lua`; Test `spec/plans_spec.lua`

**Interfaces:**
- Produces:
  - `store = { nextOrder = 1, plans = { [recipeID] = plan } }` (lives in SavedVariables from Plan 2)
  - `plan = { recipeID, quantity, choices, crafterChoices, order, createdAt, owner }`
  - `ns.Plans.newStore() -> store`
  - `ns.Plans.add(store, recipeID, quantity, choices, crafterChoices, owner, now) -> plan` — existing plan: `quantity += quantity`, `choices`/`crafterChoices` replaced, `order`/`createdAt`/`owner` kept.
  - `ns.Plans.cancel(store, recipeID) -> boolean`
  - `ns.Plans.ordered(store) -> { plan, ... }` by `order`.

- [ ] **Step 1: Tests** — add new; add same recipe twice → one plan, quantity summed, newest choices, original order kept; cancel → removed, `false` for unknown; `ordered` sorted by creation.
- [ ] **Steps 2–4.** **Step 5:** Commit `feat(core): plan store`.

---

### Task 9: Planner — solve all plans with shared inventory

**Files:** Create `Core/Planner.lua`; Test `spec/planner_spec.lua`

**Interfaces:**
- Consumes: `Plans.ordered`, `ChainSolver.solve`.
- Produces: `ns.Planner.solveAll(store, db, ctx, prices, inventory) -> { solved = { { plan, result }, ... }, raw = {[itemID]=qty}, leftovers = {...}, remaining = {...} }` — plans solved in `order`, each actual pass starting from the previous plan's `remaining`; `ctx.current` for each solve is `plan.owner`. `leftovers` uses the same `min(remaining, produced)` rule over the shared pool (`ChainSolver.solve` accepts and returns a `produced` tally via `args.produced` / `result.produced` so it can be threaded).

- [ ] **Step 1: Tests**
  - `allocates owned intermediates in plan order`: plan A (gloves 3840 ×1, order 1) and plan B (belt 3841 ×1, order 2), inventory `{[2996] = 2}` → A's bolt node `owned == 2, crafts == 0`; B's bolt `owned == 0, crafts == 2`; `raw[2589] == 4`; `raw[2320] == 1`.
  - Swapping the orders swaps which plan uses the owned bolts.
- [ ] **Steps 2–4.** **Step 5:** Commit `feat(core): solve all plans with shared inventory`.

---

### Task 10: ShoppingList

**Files:** Create `Core/ShoppingList.lua`; Test `spec/shoppinglist_spec.lua`

**Interfaces:**
- Consumes: `Planner.solveAll` result, `PriceService`, `Listings.costFor`.
- Produces: `ns.ShoppingList.build(planned, prices, opts) -> list`
  - `opts = { now, actualMaxAge = 3600 }`
  - `row = { itemID, need, have, toBuy, source ("ah"|"vendor"), unitPrice, cost, actual, short, vendor, zone, ageSeconds }`
  - `list = { label = "Estimated Prices"|"Actual Prices", ah = {row...}, vendor = {row...}, done = {row...}, vendorSubtotal, ahTotal, ahUnpriced }` — rows sorted by `itemID`.
  - `need = planned.raw[id]`; `have = planned.remaining[id] or 0`; `toBuy = max(0, need - have)`; `toBuy == 0` → `done`.
  - Section from `ps:buyUnit` `where`; `nil` price → `ah` section with `cost = nil`.
  - AH row with a scrape no older than `actualMaxAge`: `cost, filled = Listings.costFor(listings, toBuy)`, `actual = true`, `short = filled < toBuy`; otherwise `cost = ahUnit * toBuy`, `actual = false`.
  - `label = "Actual Prices"` iff every AH row with `toBuy > 0` is `actual`.
  - `ahTotal` sums known costs; `ahUnpriced` counts AH rows with `cost == nil`.
  - *(Builder's call recorded: `actualMaxAge` of 1 hour decides when a scrape still counts as "Actual".)*

- [ ] **Step 1: Tests**
  - gloves ×1 with no inventory: `ah` has 2589 (`need 4, toBuy 4, cost 40`); `vendor` has 2320 (`cost 10`, vendor/zone from fixture); `vendorSubtotal == 10`; `ahTotal == 40`.
  - `have` 4 Linen → 2589 in `done`.
  - Spec example: need 30 Silk, scrape `{10@100, 20@200}` fresh → `cost == 5000`, `actual == true`, label `"Actual Prices"`.
  - Stale scrape (age 3601) → `actual == false`, label `"Estimated Prices"`.
  - `marks short rows`: listings total 10, need 30 → `short == true`, `cost == 1000`.
  - Unpriced item → row in `ah`, `cost == nil`, `ahUnpriced == 1`.
- [ ] **Steps 2–4.** **Step 5:** Commit `feat(core): shopping list sections and totals`.

---

### Task 11: Tasks — generation and progress

**Files:** Create `Core/Tasks.lua`; Test `spec/tasks_spec.lua`

**Interfaces:**
- Consumes: `Planner.solveAll` result.
- Produces:
  - `ns.Tasks.generate(planned, ctx) -> { step, ... }`
  - `step = { id, kind ("buy"|"mail"|"craft"|"await"), char, itemID, recipeID, quantity, crafts, from, to, depth, plans = { recipeID, ... } }`
  - `id` formats (stable across regenerations so manual overrides survive): `"buy:<char>:<itemID>"`, `"mail:<from>><to>:<itemID>"`, `"craft:<char>:<recipeID>"`, `"await:<from>><to>:<itemID>"`.
  - `ns.Tasks.progress(step, obs) -> have, done`
  - `obs = { counts = {[char]={[itemID]=n}}, sent = {[from]={[to]={[itemID]=n}}}, received = {[char]={[from]={[itemID]=n}}}, crafted = {[char]={[recipeID]=n}} }`
  - `ns.Tasks.isDone(step, obs, overrides) -> boolean` — `overrides[id]` (`true`/`false`) wins.
  - `ns.Tasks.pendingFor(steps, obs, overrides, char) -> n` — not-done steps whose `char` is `char` (for `await`/`mail`, `char` is the receiving/sending own character respectively).
- Generation rules:
  - Every node has a **holder**: root holder = `plan.owner`; children of a craft node are held by that node's crafter.
  - Buy leaf: `buy` step for `plan.owner` (merged per owner+item across plans, quantity = raw need); if holder ≠ owner → `mail owner → holder` (merged per from/to/item).
  - Craft node with `crafts > 0`: own crafter → `craft` step (merged per crafter+recipe; crafts summed); if crafter ≠ holder → `mail crafter → holder` of `toMake`. Guildie crafter → no craft step; inputs mailed `holder → guildie` (via the buy/mail rules), then `await guildie → holder` of `toMake`.
  - Order: all `buy` (by itemID), then by depth descending: mails into crafters, crafts, mails/awaits back; ties by id.
- Progress rules: `buy` have = `counts[char][item]` + everything `char` has sent of that item; `mail` = `sent[from][to][item]`; `craft` = `crafted[char][recipeID]` vs `crafts`; `await` = `received[to][from][item]`. `done = have >= quantity` (`crafts` for craft).

- [ ] **Step 1: Tests**
  - Main crafts everything (gloves ×1): steps = `buy:Main-R:2320`, `buy:Main-R:2589`, `craft:Main-R:2963` (crafts 2), `craft:Main-R:3840` (crafts 1); no mail steps.
  - Alt knows 2963: adds `mail:Main-R>Alt-R:2589` (4), `craft:Alt-R:2963`, `mail:Alt-R>Main-R:2996` (2), ordered buy → mail → craft → mail → final craft.
  - Plans gloves (3840) + belt (3841), Alt knows 2963 → one `mail:Main-R>Alt-R:2589` with quantity 8 and `plans = {3840, 3841}`.
  - Guildie chosen for bolts: `mail:Main-R>Bob-R:2589`, `await:Bob-R>Main-R:2996`, no `craft:Bob-R:*`.
  - Progress: buy counts sent items (have 0 in bags + 4 sent → done); mail 2/4 → not done; manual override `true` makes not-done step done and `false` the reverse; `pendingFor` on `Alt-R` counts only Alt's steps.
- [ ] **Steps 2–4.** **Step 5:** Commit `feat(core): task generation and progress`.

---

### Task 12: Versioning, TOC and docs

**Files:** Create `CheapestCrafting.toc`, `CHANGELOG.md`, `README.md`, `tools/gen_changelog.lua`, `Changelog.lua` (generated), `Core/Versioning.lua`; Test `spec/versioning_spec.lua`

**Interfaces:**
- Produces:
  - `CHANGELOG.md` format: newest first, `## [x.y.z] - YYYY-MM-DD` headings followed by `- ` bullet lines.
  - `tools/gen_changelog.lua <in.md> <out.lua>`; exposes `generate(markdownString) -> luaSourceString` when `require`d (writes only when run as a script).
  - `Changelog.lua` defines `ns.Changelog = { { version, date, lines = {...} }, ... }` newest first, with header comment `-- GENERATED from CHANGELOG.md by tools/gen_changelog.lua. Do not edit.`
  - `ns.Versioning.shouldShow(lastSeen, current, enabled) -> boolean` — `enabled` and `lastSeen ~= current` (first install, `lastSeen == nil`, → `true`).
  - `ns.Versioning.since(changelog, lastSeen) -> entries` — entries newer than `lastSeen` (all if `nil` or not found).

- [ ] **Step 1: Tests**
  - `Changelog.lua` on disk equals `generate(read("CHANGELOG.md"))` (fails if someone edits CHANGELOG.md without `make changelog`).
  - TOC `## Version:` equals the first CHANGELOG version.
  - TOC contains `## Title:`, `## Author:`, `## Interface:`, `## SavedVariables: CheapestCraftingDB`.
  - `shouldShow` cases: `(nil,"0.1.0",true)` → true; `("0.1.0","0.1.0",true)` → false; `("0.1.0","0.2.0",false)` → false.
  - `since` returns only newer entries.
- [ ] **Step 2:** fail → **Step 3:** implement:
  - TOC: `## Interface: 120105` (placeholder — Plan 2 sets the real value from probe output), `## Title: Cheapest Crafting`, `## Version: 0.1.0`, `## Author: zxurian`, `## Notes: Finds the cheapest way to craft anything and walks you through it.`, `## SavedVariables: CheapestCraftingDB`, `## OptionalDeps: TradeSkillMaster, Auctionator, Auc-Advanced`; file list: `Changelog.lua` then `Core/*.lua` in the order Listings, PriceService, RecipeDB, ChainSolver, Profit, Plans, Planner, ShoppingList, Tasks, Versioning.
  - `CHANGELOG.md`: `## [0.1.0] - 2026-12-11` with bullets for core calculations and the TOC.
  - `README.md`: what it does (from spec §1), install, dev setup (`make setup`, `make test`, `make changelog`), how to run the probe, **Future TODO**: other game versions (Retail, Classic Era, Mists/Cata Classic); counting alts' inventories.
  - Run `make changelog`.
- [ ] **Step 4:** `make test` → all PASS.
- [ ] **Step 5:** Commit `feat: TOC, changelog pipeline, README`.

---

## After this plan

Send the user the probe instructions (Task 2, Step 9). Plans 2 and 3 are written once their `CheapestCrafting_Debug.lua` output is back.
