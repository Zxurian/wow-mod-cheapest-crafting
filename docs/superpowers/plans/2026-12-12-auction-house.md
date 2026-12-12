# CheapestCrafting — Plan 3: Auction House Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** At the Auction House: scrape the plans' items into real listing prices, re-solve the
plans so the cheapest choice wins at every level (product included), buy the list with one
click per item behind a price guard; at a merchant, "Buy all from this vendor" behind the same
guard.

**Architecture:** As Plans 1–2: decisions in pure-Lua `Core/` (new `Core/Buying.lua`,
`Core/Scrape.lua`, `Session.replan`), WoW events in a new `Game/AuctionHouse.lua` (plus
`Game/Merchant.lua`), drawing in `UI/ShoppingList.lua` on `UI/Window.lua` + `UI/Kit.lua`.
`spec/wowmock.lua` grows a strict fake `C_AuctionHouse`; `spec/ingame_spec.lua` drives each
feature end to end.

## Status: done (2026-12-12, released as 0.4.0)

All tasks implemented TDD inline; one whole-branch review (fresh reviewer) found 0 critical,
4 important and 8 minor issues — the 4 important and 3 minors (own listings, empty scrape vs
TSM, merchant skip check) were fixed with tests. Changes from the plan: a scrape under an hour
old beats the 3rd-party adapter (otherwise a scrape could never switch buy/craft with TSM
installed); the answer timeout for prices/purchases is 15 s; a re-solve that switches the
product to Buy keeps the plan's full quantity.

**Not yet confirmed in game:** `StartCommoditiesPurchase` / `ConfirmCommoditiesPurchase` and
their events on WoW: Forever (only search was probed); whether confirming outside a click is
allowed (the fallback is a confirm click); `containsOwnerItem` rows; the throttle events.

**Deferred minors:** the AH-frame Scrape button isn't greyed while scraping, and a scrape or
re-solve can run while a price prompt is open; items that never answered and a scrape cut
short by closing the AH aren't reported; passive capture stores only the first page of
results; reopening a merchant within 0.5 s can skip the vendor price snapshot; the fake client
doesn't model result pages or searches answering after the AH closes.

**Tech Stack:** Lua 5.1, busted (`make test`), Ace3 (embedded), WoW: Forever Mainline API
(interface 16001).

**Spec:** `docs/superpowers/specs/2026-12-12-auction-house-design.md` (this plan's design;
wins over the main spec) and `docs/superpowers/specs/2026-12-11-cheapest-crafting-design.md`
§5.3–§5.5.

## Global Constraints

- WoW: Forever Mainline API only, interface 16001. Every `C_AuctionHouse` function beyond
  `SendSearchQuery`, `MakeItemKey`, `GetCommoditySearchResultInfo` is called only if it exists.
- `StartCommoditiesPurchase` is called only from a click handler (hardware event).
  `ConfirmCommoditiesPurchase` is called from `COMMODITY_PRICE_UPDATED` unless
  `profile.confirmNeedsClick` is set (then from a click).
- Never move, hide, resize or modify Blizzard frames; our buttons are our own frames.
- Nothing periodic: `spec/schedule_spec.lua` stays green. Only one-off `C_Timer.After`
  (search timeout 5 s, existing folds).
- Money is integer copper; `nil` = no price. Guard maths in integers:
  `quoted * 100 <= baseline * (100 + pct)`.
- `Core/*.lua` has no WoW API (purity spec forbids even the text `C_X…`, `CreateFrame`, …).
- Default `priceGuardPct` = **5**. A scrape counts as fresh for 3600 s (as `ShoppingList`).
- Scrape shape: `global.scrapes[itemID] = { scannedAt, listings = { { unitPrice, quantity } } }`
  (cheapest first; empty list = none listed).
- Profit panel always uses the full craft chain (root crafted), even when the root is bought.
- Commit messages end with `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`.

## Review Focus

1. **A second quick click before bags update** must not buy the same item twice → Task 6 test
   `skips an item bought this visit`, Task 7 test `does not buy the same item twice on a quick
   second click`.
2. **Quote that comes back for a different item/quantity, or after the AH closed** (user used
   Blizzard's own buy panel meanwhile) must not be confirmed → Task 6 test `ignores a price
   update it did not ask for`.
3. **Re-solve with part of the plan already done** must not ask to re-buy or re-craft what is
   in the bags, nor tick new steps from old crafts → Task 4 tests `keeps crafted products
   out of the remaining quantity` and `does not count old crafts toward new steps`.
4. **Items fewer than needed on the AH** → buys what the scrape shows listed, never a quote
   for more → Task 2 test `caps the quantity at what is listed`, Task 6 test `buys only what
   is listed`.
5. **AH closes mid-scrape / search never answers** → scrape stops or moves on, no error →
   Task 5 tests `moves on when a search never answers`, `stops when the AH closes`.

---

## File Structure

```
Core/ChainSolver.lua   MODIFY: the root can be bought (choice/defaultChoice), full = root crafted (Task 1)
Core/ChainView.lua     MODIFY: lines under a bought root are "not needed" (Task 1)
Core/Session.lua       MODIFY: freeze records rootBuy; finishPlans for bought roots (Task 1);
                       freeze excludes its own plan by id; Session.replan (Task 4)
Core/Buying.lua        NEW: guard check, scraped cost, next AH row, next vendor row (Task 2)
Core/Scrape.lua        NEW: items to scrape, record listings, recipe-item test (Task 3)
Core/DB.lua            MODIFY: priceGuardPct 5, confirmNeedsClick false (Task 2)
Core/OptionsTable.lua  MODIFY: guard description (Task 2)
Game/AuctionHouse.lua  NEW: scrape run, passive capture, re-solve notice (Task 5); Buy next (Task 6)
Game/Merchant.lua      MODIFY: price snapshot, guarded buy, Buy all (Task 7)
UI/CraftChain.lua      MODIFY: root Buy/Craft choosable (Task 1)
UI/ShoppingList.lua    MODIFY: AH toolbar (Scrape, Buy next), prompt strip, notes, Buy all (Tasks 5–7)
CheapestCrafting.toc   + Core\Buying.lua, Core\Scrape.lua, Game\AuctionHouse.lua
spec/wowmock.lua       + fake C_AuctionHouse, AH frame, hardware flag, GetMoney (Task 5)
spec/*_spec.lua        chainsolver, chainview, session, buying, scrape, db, optionstable, ingame
```

---

### Task 1: The product itself can be bought

**Files:** Modify `Core/ChainSolver.lua` (`buildRoot`, `solve`), `Core/ChainView.lua` (`rows`),
`Core/Session.lua` (`freeze`, `finishPlans`), `UI/CraftChain.lua` (root line choice);
Test `spec/chainsolver_spec.lua`, `spec/chainview_spec.lua`, `spec/session_spec.lua`,
`spec/ingame_spec.lua`.

**Interfaces:**
- Produces: root node `choice`/`defaultChoice` ∈ {"craft","buy"}; `defaultChoice = "buy"` only
  when `buyCost ~= nil` and (`craftCost == nil` or `buyCost < craftCost`); `choices[rootPath]`
  overrides. Root `craftCost`, `crafts`, `children` always filled (market tree).
  `result.full` always walks the root as crafted (Profit unchanged). `result.actual` with a
  bought root: `raw[product] = quantity`, no children walked.
- Produces: `plan.rootBuy = true` and `plan.rootStep = "buy:<owner>:<productItemID>"` when the
  frozen root is bought; `Session.finishPlans` finishes such a plan when that buy step is done
  (`Tasks.progress` with `Obs.forTasks(global)`), never because `rootCrafts` is 0.

- [ ] **Step 1: Failing tests**
  - `chainsolver_spec` `buys the product when that is cheaper`: fixture with
    `scrapes[4307] = scrape(40)` (craft is 50) → `market.choice == "buy"`, `market.defaultChoice == "buy"`,
    `market.craftCost == 50`, `result.raw[4307] == qty`, `result.raw[2589] == nil`,
    `result.full.craftCost == 50`.
  - `honours a craft choice at the root`: same prices, `choices = { ["4307"] = "craft" }` →
    `market.choice == "craft"`, `raw[2589] > 0`.
  - `chainview_spec` `lines under a bought root are not needed`: rows under the root all have
    `unneeded == true`.
  - `session_spec` `a plan that buys its product finishes when bought`: freeze with the cheap
    product scrape → `plan.rootBuy`, one step `buy:Main-R:4307`; `finishPlans` returns nothing,
    then with `g.chars["Main-R"].counts = { [4307] = qty }` returns the plan.
  - `ingame_spec` (Chain tab) `offers Buy on the product line`: with `tsm[SHOULDERS] = 100`,
    the product line shows a gold box on its Buy cost; Add to Task List → Task List shows
    "Buy 1 Double-stitched Woolen Shoulders".
- [ ] **Step 2:** `make test` → the new tests fail.
- [ ] **Step 3: Implement.** `buildRoot`: compute choice like `buildNode` (crafter =
  `ctx.current`, so always craftable); `node.cost` follows the choice. `solve`: `full` walks with
  a root forced to craft (pass a flag to `walkActual`, or a shallow copy of `market` with
  `choice = "craft"`). `walkActual` already handles a bought node. `ChainView.rows`: `below`
  includes a bought root. `UI/CraftChain.lua:123`: root uses `node.choice` and its Buy cost is
  choosable when it has a price. `Session.freeze`: from `actual.choice`.
  `Tasks.generate` needs no change (a bought root becomes the owner's buy step).
- [ ] **Step 4:** `make test` → all pass (existing chain/session/ingame tests unchanged: their
  products cost more to buy).
- [ ] **Step 5:** Commit `feat(core): the product can be bought when that is cheaper`.

### Task 2: Guard and next-item decisions (`Core/Buying.lua`); guard default 5%

**Files:** Create `Core/Buying.lua`; Modify `CheapestCrafting.toc` (after `Core\ShoppingList.lua`),
`Core/DB.lua` (`PROFILE_DEFAULTS`), `Core/OptionsTable.lua` (guard `desc`); Test
`spec/buying_spec.lua`, `spec/db_spec.lua:40`, `spec/optionstable_spec.lua:12`.

**Interfaces:**
- Consumes: `ns.Listings.costFor(listings, qty) -> cost, filled`; `ShoppingList.build` rows
  `{ itemID, need, have, toBuy, source, short, ... }` in `list.ah` / `list.vendor`.
- Produces:
  - `Buying.within(quoted, baseline, pct) -> ok:boolean, overPct:integer|nil` — `ok` when
    `baseline == nil` (nothing to compare) or `quoted * 100 <= baseline * (100 + pct)`;
    `overPct = floor((quoted - baseline) * 100 / baseline)` when baseline > 0.
  - `Buying.scraped(scrape, qty, now, maxAge) -> { qty, cost, listed, fresh }` — `listed` =
    total listed quantity; `qty = min(qty, listed)`; `cost` = `costFor` of that qty (nil when no
    scrape); `fresh = scrape ~= nil and now - scrape.scannedAt <= maxAge`.
  - `Buying.nextAH(list, skip) -> row|nil` — first `list.ah` row (list order) with `toBuy > 0` and
    `not skip[row.itemID]`.
  - `Buying.nextVendor(list, sells, skip) -> row|nil` — first row of `list.vendor` then `list.ah`
    with `toBuy > 0`, `sells[row.itemID] ~= nil`, not skipped.
  - `DB.PROFILE_DEFAULTS.priceGuardPct = 5`, `DB.PROFILE_DEFAULTS.confirmNeedsClick = false`.

- [ ] **Step 1: Failing tests** in `spec/buying_spec.lua`:
  - `within the guard`: `within(105, 100, 5)` → true; `within(106, 100, 5)` → false, 6;
    `within(500, nil, 5)` → true; `within(0, 0, 5)` → true.
  - `caps the quantity at what is listed`: scrape `{ {10, 30}, {20, 5} }`, qty 50 →
    `{ qty = 35, cost = 400, listed = 35 }`; qty 31 → cost `30*10 + 20`.
  - `fresh only within maxAge`; `no scrape gives nil cost and 0 listed`.
  - `nextAH skips done and skipped rows`; `nextVendor prefers vendor rows, needs the merchant to
    sell it`.
  - Update `db_spec` (5) and `optionstable_spec` profile (5).
- [ ] **Step 2:** `make test` → fail (module missing).
- [ ] **Step 3:** Implement `Core/Buying.lua` (`local _, ns = ...; ns.Buying = Buying`), add to the
  TOC, change the default, guard `desc` = "Stop and ask before buying when the live price is
  more than this % above the scraped (or known vendor) price."
- [ ] **Step 4:** `make test` → pass (toc_spec checks the TOC lists every Core file).
- [ ] **Step 5:** Commit `feat(core): price guard and next-item decisions; guard default 5%`.

### Task 3: Scrape helpers (`Core/Scrape.lua`)

**Files:** Create `Core/Scrape.lua`; Modify `CheapestCrafting.toc`; Test `spec/scrape_spec.lua`.

**Interfaces:**
- Consumes: `RecipeDB.reachableItems(db, recipeIDs, maxDepth) -> { [itemID] = true }`, `Plans.ordered`.
- Produces:
  - `Scrape.itemsFor(global, charKey, maxDepth) -> { itemID, ... }` sorted ascending: every item
    reachable from plans whose `owner == charKey` (raw, intermediates, products).
  - `Scrape.record(scrapes, itemID, listings, now)` — stores `{ scannedAt = now, listings = copy }`
    sorted by `unitPrice` ascending, dropping entries without `unitPrice` or with `quantity <= 0`.
  - `Scrape.isRecipeItem(recipes, itemID) -> boolean` — output or slot item of any recorded recipe.
  - `Scrape.othersWithPlans(global, charKey) -> { ownerKey, ... }` sorted.

- [ ] **Step 1: Failing tests:** `lists every item of this character's plans` (fixture: plan for
  3840 owned by Main-R, one for 3841 by Alt-R → items `{2320, 2589, 2996, 4307}` only);
  `records sorted listings with a time`; `stores an empty list when nothing is listed`;
  `recognises recipe items`; `names other characters with plans`.
- [ ] **Step 2:** `make test` → fail. **Step 3:** implement + TOC. **Step 4:** pass.
- [ ] **Step 5:** Commit `feat(core): scrape helpers`.

### Task 4: Re-solve plans after a scrape (`Session.replan`)

**Files:** Modify `Core/Session.lua`; Test `spec/session_spec.lua`.

**Interfaces:**
- Consumes: `Session.freeze`, `Obs.consume`, `Obs.forTasks`, `Tasks.progress`.
- Produces: `Session.replan(global, a) -> report` with `a` as for `freeze` (`charKey`, `faction`,
  `inventory` = bags+bank, `adapter`, `now`) and
  `report = { changed = { { plan, switched = { { itemID, to = "buy"|"craft" } }, saves = copper|nil } },
  elsewhere = { plan, ... }, others = { ownerKey, ... } }`.
- Rules (design §5.3), for each plan in order:
  1. Owner ≠ `a.charKey` → only listed in `others` (via `Scrape.othersWithPlans`; Session may
     compute it itself — keep Session free of a Scrape dependency by inlining the loop).
  2. Any `mail`/`await` step with progress > 0, or any step whose `char ~= owner` with progress
     > 0 → `elsewhere`, unchanged.
  3. `decisions(steps)` = `{ [itemID] = "craft" }` for craft steps, `"buy"` for buy steps.
     Freeze a scratch copy `{ id, recipeID, quantity = remaining, choices = {}, crafterChoices,
     owner, order }` where `made = min(quantity, crafted(owner, recipeID) * output.min)` (0 for a
     bought root) and `remaining = quantity - made`. Same decisions for every item present in
     both → unchanged.
  4. Otherwise: `saves = (cost of the scratch plan solved with the old decisions as choices) −
     (cost with no choices)` (market root `cost`, nil when either is nil); `Obs.consume(obs,
     old steps)`; copy the scratch's `steps, reserved, rootStep, rootCrafts, rootBuy` into the
     plan, set `quantity = remaining`, `choices = {}`; clear `global.overrides[id]` for steps
     whose id is new or whose quantity changed; drop overrides of vanished steps.
- `Session.freeze` excludes the plan being frozen by `id` (not identity) from the reserved pool.

- [ ] **Step 1: Failing tests** (`describe("replan")`, fixture world, `Main-R` plan for 3840 ×4,
  frozen at fixture prices: bolts crafted):
  - `switches a craft line to buy when that is now cheaper`: set `scrapes[2996] = scrape(15)` →
    `changed[1].switched = { { itemID = 2996, to = "buy" } }`, `saves == 4*2*(20-15)`, the plan
    has `buy:Main-R:2996` and no `craft:Main-R:2963`.
  - `leaves a plan alone when nothing switches`: `report.changed` empty, steps table identical.
  - `keeps crafted products out of the remaining quantity`: `obs.crafted["Main-R"][3840] = 1`,
    cheaper bolts → plan quantity 3, root step crafts 3, `obs.crafted["Main-R"][3840]` nil.
  - `does not count old crafts toward new steps`: 2 bolts crafted
    (`obs.crafted["Main-R"][2963] = 2`, bags `{ [2996] = 2 }`), then cheaper linen thread makes a
    different switch (e.g. `scrapes[4307] = scrape(40)` → product bought): new buy step for 4307
    progress 0.
  - `skips plans with work on other characters`: a mail step with `obs.sent` progress →
    `elsewhere[1] == plan`, steps unchanged.
  - `names other characters' plans`: a plan owned by `Alt-R` → `others = { "Alt-R" }`.
  - `keeps manual ticks on unchanged steps only`.
- [ ] **Step 2:** `make test` → fail. **Step 3:** implement. **Step 4:** pass.
- [ ] **Step 5:** Commit `feat(core): re-solve plans after a scrape`.

### Task 5: Fake AH, Scrape Shopping List, passive capture, re-solve notice

**Files:** Modify `spec/wowmock.lua`; Create `Game/AuctionHouse.lua` (TOC after
`Game\Merchant.lua`); Modify `UI/ShoppingList.lua`, `Main.lua` (nothing else expected); Test
`spec/ingame_spec.lua` (`describe("at the Auction House")`).

**Fake client (`spec/wowmock.lua`)** — `w.ah = { listings = { [itemID] = { {unitPrice, quantity} } },
notCommodity = {}, silent = {}, throttled = false, markup = 100, confirmNeedsHardware = false,
queries = {}, starts = {}, confirms = {} }`, `w.money`, `w.hardware`:
- `Obj:Click` sets `w.hardware = true` around the OnClick handlers.
- `World:openAH()` creates `AuctionHouseFrame` (once; fires `ADDON_LOADED("Blizzard_AuctionHouseUI")`),
  shows it, fires `AUCTION_HOUSE_SHOW`; `World:closeAH()` hides, fires `AUCTION_HOUSE_CLOSED`.
- `C_AuctionHouse`: `MakeItemKey(id) -> { itemID = id }`; `SendSearchQuery(key, sorts, sep)`
  records the item in `queries` and (unless `silent[id]`) schedules `COMMODITY_SEARCH_RESULTS_UPDATED(id)`
  at `now` (or `ITEM_SEARCH_RESULTS_UPDATED` for `notCommodity`); `GetNumCommoditySearchResults`,
  `GetCommoditySearchResultInfo(id, i) -> { itemID, unitPrice, quantity, auctionID }`,
  `HasFullCommoditySearchResults -> true`, `RequestMoreCommoditySearchResults`,
  `GetItemCommodityStatus(id) -> 1|2`, `IsThrottledMessageSystemReady -> not throttled`,
  `StartCommoditiesPurchase(id, qty)` (Task 6), `ConfirmCommoditiesPurchase`, `CancelCommoditiesPurchase`,
  `GetQuoteDurationRemaining -> 30`. `env.Enum = { ItemCommodityStatus = { Unknown = 0, Item = 1, Commodity = 2 } }`,
  `env.GetMoney -> w.money` (default 10^7).
- A hardware-restricted call without `w.hardware` appends to `w.blocked` and fires
  `ADDON_ACTION_BLOCKED("CheapestCrafting", "<name>()")` instead of acting.

**Interfaces:**
- Produces on `App`: `App.ah = { open, run, skip = {}, quote, prompt, note }`;
  `App:ScrapeList()` (all `Scrape.itemsFor` items), `App:ScrapeItems(ids, onDone)`;
  `App:Replan()` → runs `Session.replan` with `FreezeArgs()`, says one chat line per changed
  plan, sets `App.ah.note` (lines shown at the top of the Shopping List until the next scrape),
  `App:Refresh()`.
- Run: `{ items, index, current, asked = { [id] = true } }`; send = `SendSearchQuery(MakeItemKey(id), {}, true)`
  only when `IsThrottledMessageSystemReady()` (else wait for `AUCTION_HOUSE_THROTTLED_SYSTEM_READY`);
  `C_Timer.After(5, …)` with a token: no answer → next item. Items with
  `GetItemCommodityStatus == Enum.ItemCommodityStatus.Item` are skipped before sending.
  Results: read all, `RequestMoreCommoditySearchResults` once if not full, `Scrape.record`, next.
  Handle `COMMODITY_SEARCH_RESULTS_UPDATED` and `COMMODITY_SEARCH_RESULTS_ADDED` alike.
  Passive: results for an item that isn't the run's current item → record when
  `Scrape.isRecipeItem`. `AUCTION_HOUSE_CLOSED` → run, quote and prompt cleared.
- UI: while `App.ah.open`, the Shopping List tab starts with a toolbar row: **Scrape Shopping
  List** (disabled with text "Scraping 3/12…" while a run is active) and, Task 6, **Buy next**.
  A second "Scrape Shopping List" button sits beside the existing "Shopping List" button under
  `AuctionHouseFrame` (`TOPRIGHT` of ours → `TOPLEFT` of the existing one).
- Chat copy: `"Prices changed: Bolt of Woolen Cloth is now cheaper to buy (saves 1g 20s). Task List updated."`
  (items joined with ", "; "cheaper to craft" for `to = "craft"`; "(saves …)" only when `saves > 0`);
  `"<recipe name> was not re-priced: some of its items are with other characters."`;
  `"<Owner>'s plans were not re-priced — scrape on <Owner>."`

- [ ] **Step 1: Failing ingame tests:**
  - `scrapes every item of the plans and shows Actual Prices` (plan added, `openAH`, click
    "Scrape Shopping List" → `queries` = SHOULDERS, BOLT, WOOL, THREAD in id order; scrapes stored
    with `scannedAt`; list header "Actual Prices"; no `w.blocked`).
  - `switches to buying bolts when the scrape says so and tells you` (AH listings make bolts
    cheaper than wool×3 → chat has "Prices changed: Bolt of Woolen Cloth is now cheaper to buy";
    Task List shows "Buy … Bolt of Woolen Cloth", no "Craft … Bolt").
  - `waits for the throttle` (`throttled = true` → one query only until
    `fire("AUCTION_HOUSE_THROTTLED_SYSTEM_READY")`).
  - `moves on when a search never answers` (`silent[BOLT]`; `runTimers(6)` → next item queried).
  - `stops when the AH closes` (close mid-run → no more queries after reopening without a click).
  - `records your own searches of recipe items, not others` (fire results for WOOL and for
    99999 → only WOOL stored).
  - `skips items that are not commodities`.
- [ ] **Step 2:** `make test` → fail. **Step 3:** implement mock, `Game/AuctionHouse.lua`, UI.
- [ ] **Step 4:** `make test` → pass, including `schedule_spec` and `purity_spec`.
- [ ] **Step 5:** Commit `feat: scrape the shopping list at the AH, capture your own searches, re-solve plans`.

### Task 6: Buy next with the price guard

**Files:** Modify `Game/AuctionHouse.lua`, `UI/ShoppingList.lua`, `spec/wowmock.lua`; Test
`spec/ingame_spec.lua`.

**Fake client:** `StartCommoditiesPurchase(id, qty)` (hardware-restricted) records `starts`; if
`qty` ≤ listed, schedules `COMMODITY_PRICE_UPDATED(unit, total)` with `total =
floor(costFor(listings, qty) * markup / 100)`, else `COMMODITY_PRICE_UNAVAILABLE`.
`ConfirmCommoditiesPurchase(id, qty)` (restricted only when `confirmNeedsHardware`) records
`confirms`, removes the quantity from listings, adds it to `w.bags`, deducts money, schedules
`COMMODITY_PURCHASE_SUCCEEDED` and `BAG_UPDATE_DELAYED`. `w.ah.failNext` → `COMMODITY_PURCHASE_FAILED`.

**Interfaces:**
- Consumes: `Buying.nextAH`, `Buying.scraped`, `Buying.within`, `App.profile.priceGuardPct`.
- Produces: `App:BuyNext()` (button click), `App:GuardAnswer(kind)` with kind ∈
  `"buy"|"skip"|"rescrape"` (prompt buttons). `App.ah.quote = { itemID, qty, baseline, state =
  "quoting"|"confirm"|"buying", total }`.
- Flow:
  - Click with `quote.state == "confirm"` → `ConfirmCommoditiesPurchase(quote.itemID, quote.qty)`,
    state "buying".
  - Else `row = Buying.nextAH(list, skip)`; none → button disabled "Nothing left to buy here".
    `s = Buying.scraped(scrapes[row.itemID], row.toBuy, now, 3600)`; not fresh → `App:ScrapeItems({id})`
    (button "Checking <name>…" until results; next click quotes). `s.listed == 0` → skip + chat
    "No <name> listed". Else `quote = { itemID, qty = s.qty, baseline = s.cost, state = "quoting" }`,
    `StartCommoditiesPurchase(id, s.qty)`.
  - `COMMODITY_PRICE_UPDATED(unit, total)` with `quote.state == "quoting"` (else ignored): money
    < total → chat "Not enough gold for …", clear. `Buying.within(total, baseline, pct)` → if
    `profile.confirmNeedsClick` state "confirm" (button "Confirm 103 Fine Thread — 2g 10s"), else
    confirm now (state "buying"). Not within → `App.ah.prompt = { itemID, qty, total, baseline, overPct }`.
  - `ADDON_ACTION_BLOCKED(addon, fn)` with our addon and `fn` containing
    "ConfirmCommoditiesPurchase" → `profile.confirmNeedsClick = true`, state "confirm".
  - `COMMODITY_PURCHASE_SUCCEEDED` → chat "Bought 103 Fine Thread for 2g 10s", `skip[id] = true`,
    clear quote. `COMMODITY_PURCHASE_FAILED` / `COMMODITY_PRICE_UNAVAILABLE` → chat, clear quote.
  - Prompt strip (top of the Shopping List): "Fine Thread: 2g 60s is 24% above the scraped 2g 10s"
    + buttons **Buy anyway** (confirm, a click), **Skip** (`skip[id] = true`), **Rescrape**
    (`ScrapeItems({id})` then `App:Replan()`). Cleared on AH close; a Cancel is sent
    (`CancelCommoditiesPurchase`) on Skip/Rescrape/close when a quote is open.
- Buy steps tick from bags: verified by test, no new code.

- [ ] **Step 1: Failing ingame tests** (plan added, AH open, scraped):
  - `buys an item in one click when the price is within the guard` (click "Buy next" →
    `starts`/`confirms` = `{ WOOL, 27 }`-style; chat "Bought"; after `runTimers`, the Task List buy
    step shows it done and the Shopping List moves it to Done; `w.blocked` empty).
  - `asks when the price is over the guard` (`markup = 110` → prompt text "10% above"; no
    confirm; "Buy anyway" → confirm; new test for "Skip" → next item's quote on the next click;
    "Rescrape" → a new query for the item).
  - `falls back to a confirm click when the client blocks it` (`confirmNeedsHardware = true` →
    first click quotes, blocked recorded once, button reads "Confirm"; second click buys;
    `profile.confirmNeedsClick` true; the next item asks one click to quote, one to confirm).
  - `skips an item bought this visit` (click twice quickly, no `runTimers` between bag updates →
    second click quotes the next item).
  - `buys only what is listed` (listings 10 of 27 needed → quote for 10; row stays "short").
  - `checks a stale item first` (`runTimers(4000)` → click sends a query, no start; next click starts).
  - `ignores a price update it did not ask for` (fire `COMMODITY_PRICE_UPDATED` with no quote →
    no confirm).
  - `says when gold is short` (`money = 1`).
- [ ] **Step 2:** fail. **Step 3:** implement. **Step 4:** `make test` pass.
- [ ] **Step 5:** Commit `feat: Buy next at the AH with the price guard`.

### Task 7: Vendor "Buy all from this vendor" with the guard

**Files:** Modify `Game/Merchant.lua`, `UI/ShoppingList.lua`; Test `spec/ingame_spec.lua`.

**Interfaces:**
- Produces: `App.merchantKnown = { [itemID] = lot price }` snapshot of this vendor's saved
  records taken on `MERCHANT_SHOW` before `capture()` records the visit (cleared on close);
  `App.merchantSkip = {}` per visit; `App:GuardedMerchantBuy(itemID, n)` — live
  `C_MerchantFrame.GetItemInfo(index).price` vs `merchantKnown[itemID]` through `Buying.within`;
  within → `App:BuyFromMerchant(itemID, n)` + `merchantSkip[itemID] = true`; over →
  `App.merchantPrompt = { itemID, n, price, known, overPct }`. `App:BuyAllNext()` =
  `Buying.nextVendor(list, App.merchantItems, App.merchantSkip)` → `GuardedMerchantBuy(row.itemID, row.toBuy)`.
  `App:MerchantAnswer("buy"|"skip")`.
- UI: at a merchant who sells list items, a toolbar button **Buy all from this vendor** (text
  includes how many items are left, e.g. "Buy all from this vendor (2)"); the per-item "Buy N"
  buttons call `GuardedMerchantBuy`; prompt strip "Fine Thread costs 1s 20c here now, 20% above
  the 1s seen before" + **Buy anyway** / **Skip**.

- [ ] **Step 1: Failing ingame tests:** `each click buys the next item the vendor sells` (two
  items → first click buys item 1 in whole lots, second click item 2, third click nothing);
  `asks when the vendor's price went up` (learn at 100, revisit at 120 → prompt "20% above";
  Buy anyway buys); `does not buy the same item twice on a quick second click`; existing
  "Buy N" test still passes.
- [ ] **Step 2:** fail. **Step 3:** implement. **Step 4:** pass.
- [ ] **Step 5:** Commit `feat: guarded Buy all from this vendor`.

### Task 8: Review, release 0.4.0, PR, package

- [ ] **Step 1:** One fresh reviewer subagent (most capable model) on the branch diff, focused on
  `C_AuctionHouse` usage (event names/args, hardware rule, quote lifecycle, throttle) and the
  price guard. Fix confirmed findings with tests (TDD).
- [ ] **Step 2:** `## Version: 0.4.0` in the TOC; `CHANGELOG.md` 0.4.0 entry; `make changelog`;
  README (features, Buy next / Scrape usage, guard 5%); main spec §5.3–§5.5, §5.2 (plans can be
  re-solved after a scrape), §5.8 (guard default 5%); this plan's Status section.
- [ ] **Step 3:** `make test` → all green; commit `release: 0.4.0`.
- [ ] **Step 4:** `git push -u origin plan-3-auction-house`; open the PR (body ends with the
  Claude Code line); link it.
- [ ] **Step 5:** `rm -rf .release && mkdir .release && make install WOW_ADDONS="$PWD/.release"`
  then `cd .release && zip -qr CheapestCrafting-0.4.0.zip CheapestCrafting`.
