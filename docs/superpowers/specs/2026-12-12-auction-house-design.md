# CheapestCrafting — Auction House (Plan 3) Design

Date: 2026-12-12. Extends `2026-12-11-cheapest-crafting-design.md` (§5.3–§5.5); where this
document differs, it wins, and the main spec is updated to match after implementation.

## 1. Intent and why

Plans 1–2 answer "what's cheapest" from estimates (TSM, learned vendor prices) and walk the
user through the tasks. Plan 3 closes the loop at the Auction House: get **real listing
prices** with one click, let those prices **re-decide every buy-vs-craft choice** (cheapest
always wins), and **buy** what the list needs quickly without ever quietly overpaying.

Success: at the AH the user clicks Scrape, the plans re-solve against live prices and the
user is told what changed; then each click of Buy next buys one item's whole missing count,
stopping to ask only when the live price is meaningfully above what was scraped.

## 2. Goals, non-goals, anti-goals

**Goals**
- "Scrape Shopping List": search every AH-buyable item in the current character's plans —
  raw materials, crafted intermediates **and the plans' products** — and store every
  listing with a timestamp.
- After a scrape, **re-solve** the current character's plans with the new prices; any line
  (product included) switches Buy↔Craft when the other is now cheaper; notify the user.
- Passive capture of commodity searches the user runs themselves.
- "Buy next" on the Shopping List at the AH, one click per purchase, with the price guard.
- Vendor "Buy all from this vendor" with the same guard; the existing per-item "Buy N"
  buttons get the guard too.
- Purchases advance Task List buy steps (they tick from bag counts; verify only).

**Non-goals**
- Full AH scans. Non-commodity items (gear, anything whose search answers with
  `ITEM_SEARCH_RESULTS_UPDATED`): not scraped, not bought by Buy next — listed as "buy by
  hand".
- Re-solving other characters' plans (their bags and bank aren't readable here).
- Re-solving after passive captures (only after a Scrape or a Rescrape).

**Anti-goals**
- Buying anything whose quoted total is more than the guard above the scraped cost without
  the user saying "Buy anyway".
- A re-solve that loses or double-counts work already done (items bought, crafted, mailed).
- Anything periodic; modifying Blizzard frames; WoW API calls in `Core/`.

## 3. Constraints

- WoW: Forever, interface 16001, Mainline `C_AuctionHouse` only. Probe-confirmed:
  `SendSearchQuery(MakeItemKey(id), {}, true)` → `COMMODITY_SEARCH_RESULTS_UPDATED(itemID)`;
  `GetCommoditySearchResultInfo(id, i)` → `{ unitPrice, quantity, auctionID, ... }`.
  **Not yet probed** (Mainline names, confirmed in game via the checklist):
  `GetNumCommoditySearchResults`, `HasFullCommoditySearchResults`,
  `RequestMoreCommoditySearchResults`, `GetItemCommodityStatus`,
  `StartCommoditiesPurchase(itemID, qty)` → `COMMODITY_PRICE_UPDATED(unit, total)` /
  `COMMODITY_PRICE_UNAVAILABLE`, `ConfirmCommoditiesPurchase(itemID, qty)` →
  `COMMODITY_PURCHASE_SUCCEEDED` / `COMMODITY_PURCHASE_FAILED`, `CancelCommoditiesPurchase`,
  `GetQuoteDurationRemaining`, `IsThrottledMessageSystemReady` /
  `AUCTION_HOUSE_THROTTLED_SYSTEM_READY`, `AUCTION_HOUSE_SHOW` / `AUCTION_HOUSE_CLOSED`.
  Every one is called through an existence check; missing → the feature says so instead of
  erroring.
- **Hardware events:** `ConfirmCommoditiesPurchase` needs a click. A commodity buy is two
  server steps (quote, then confirm); the server fills from the cheapest listings itself —
  we choose only the quantity.
- Nothing periodic: the scrape sends its next query from the previous query's result event
  (or the throttle-ready event), with a one-off timeout per query.
- Money is integer copper; `nil` = no price.

## 4. Approaches

**Buy next chunk (user's pick: A).** A — one click buys an item's whole missing count; the
guard compares the server's quoted total with the scraped cost of the same quantity. B —
buy only the part within the guard after a fresh search, then prompt (rejected: more
searches and clicks for little gain once the guard is tight).

**Re-solving after a scrape (user's pick: A).** A — re-solve each plan from scratch with the
existing freeze code, counting what's already done as owned (one planner; stable step ids
keep progress and ticks). B — diff-patch the frozen steps (rejected: a second planner to
keep in step). C — stop freezing tasks and compute live (rejected: reverses the 0.3.0
decision).

**Scrape scope (user's pick: B).** Products are scraped too, so the profit panel has a real
sell price; the user then extended it: every crafted intermediate is scraped as well, and
cheapest wins at every level including the product.

## 5. Decided behaviour

### 5.1 Scrape Shopping List
- A **"Scrape Shopping List"** button: our own button beside the existing "Shopping List"
  button under `AuctionHouseFrame`, and in the Shopping List tab's footer while the AH is
  open. Disabled (greyed, tooltip) while a scrape runs.
- Items: every item in the current character's plans' trees (raw, intermediates,
  products), skipping items known not to be commodities (`GetItemCommodityStatus` = Item).
- One query in flight. Each `COMMODITY_SEARCH_RESULTS_UPDATED(itemID)` stores that item's
  listings and sends the next query (or waits for `AUCTION_HOUSE_THROTTLED_SYSTEM_READY`
  when the throttle isn't ready). A query with no answer within a one-off timeout (5 s,
  builder's call) is marked "no answer" and the scrape moves on. Progress shows in the
  header: "Scraping 3/12…". Closing the AH stops it; what was stored stays.
- If the received listings don't cover what the plans need and the results aren't full,
  ask for more once (`RequestMoreCommoditySearchResults`) before moving on.
- Stored shape (already read by `PriceService` / `ShoppingList`):
  `global.scrapes[itemID] = { scannedAt, listings = { { unitPrice, quantity }, ... } }`.
  An item with no listings is stored with an empty list (it's "none listed", not "unknown").
- When done: re-solve (§5.3), then the Shopping List reads "Actual Prices".

### 5.2 Passive capture
- While the AH is open, `COMMODITY_SEARCH_RESULTS_UPDATED` for an item the addon didn't ask
  for is stored the same way — only for items that appear in recorded recipes (as reagent or
  output), so the saved data doesn't grow with unrelated searches. No re-solve.

### 5.3 Re-solve after a scrape (cheapest wins)
- After "Scrape Shopping List" completes, and after a guard-prompt **Rescrape**, each plan
  **owned by the current character** is solved again with the new prices.
- **Cheapest wins everywhere:** the user's earlier per-line Buy/Craft clicks don't hold a
  line; switches go both ways (a later scrape can switch a Buy back to Craft).
- **The product too:** if buying the product outright is cheaper than the chain, the plan
  becomes a single buy step for it ("Buy 152 Double-stitched Woolen Shoulders"); such a plan
  is finished when that buy step is done. The Chain tab offers the product's Buy cost too
  and picks it when cheaper; the profit panel is unchanged (always the full craft chain).
- **Work already done is kept:** items in bags/bank, mailed on, or crafted count as owned for
  the re-solve; crafts already done are not asked for again and progress is neither lost
  nor double-counted. Steps whose id is unchanged keep their manual ticks.
- **Notify** (only when something changed): one chat line per plan and a note at the top of
  the Shopping List, e.g. "Prices changed: Bolt of Woolen Cloth is now cheaper to buy
  (saves 1g 20s). Task List updated." Plans owned by other characters are named:
  "Xylos Smith's plan was not re-priced — scrape on Xylos Smith."

### 5.4 Buy next
- At the AH, the Shopping List shows a **Buy next** button. It works down the AH section
  in list order, skipping items marked Skip this visit, items not listed, and non-commodities.
- **One click per purchase:** after a purchase succeeds (and when the AH opens / a scrape
  ends), the addon asks the server for the next item's quote without a click
  (`StartCommoditiesPurchase(item, missing)`); the button then reads
  "Buy 103 Fine Thread — 2g 10s" and one click confirms. If the quote expired or couldn't
  be taken without a click, the click takes a fresh quote and the button asks for a second
  click to confirm.
- **Quantity:** the item's whole missing count, capped at what the scrape shows listed
  (the rest stays on the list as "short").
- **Price guard:** the quoted total is compared with the scraped cost of the same quantity
  (`Listings.costFor`). Within `priceGuardPct` → the button buys. Above → a prompt strip in
  our window: "Live 2g 60s is 24% above scraped 2g 10s — Buy anyway / Skip / Rescrape".
  An item with no scrape (or one older than 1 hour) is searched first, then quoted.
- **Default guard: 5%** (was 20%); configurable in Options.
- Not enough gold for the quote → the button says so and doesn't buy.
- `COMMODITY_PURCHASE_FAILED` → a chat line; the item is quoted again on the next click.
- Buy steps tick from bag counts (commodities arrive in the bags); verified by test, not
  duplicated.

### 5.5 Vendor
- At a merchant, a **"Buy all from this vendor"** button on the Shopping List: each click
  buys the next list item this merchant sells, its whole missing count in whole lots.
- **Guard:** the merchant's live lot price vs the price the addon knew before this visit
  (vendor records keep the previous price when a visit changes it). Above the guard →
  prompt: Buy anyway / Skip. The per-item "Buy N" buttons use the same guard.

## 6. Left to the builder

- Module split (likely: a pure `Core/Scrape.lua` queue/record helper and `Core/Guard.lua`
  decision; `Game/AuctionHouse.lua` for events; `Session.replan`), timeouts, and UI layout.
- How "work already done" is measured for the re-solve (e.g. per-step baselines recorded at
  re-solve time), as long as the tests in the plan prove no loss/double count.
- Fake-client (`spec/wowmock.lua`) extensions for every AH API/event used; scenarios in
  `spec/ingame_spec.lua` for each feature.
- Version 0.4.0; CHANGELOG, README and main spec updated.
