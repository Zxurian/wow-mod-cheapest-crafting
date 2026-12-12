# CheapestCrafting — Design

Date: 2026-12-11
Target client: **WoW: Forever** (Classic-era content on the modern/Mainline client). Probe-confirmed: version 1.60.1, build 71346, `## Interface: 16001`, Mainline APIs (see §6 Phase 0 results).

## 1. Intent and why

Working out the cheapest way to craft X of an item today is manual: run between vendors, search the Auction House item by item, and do the arithmetic yourself to decide, at every level of the reagent tree, whether to buy or craft. CheapestCrafting removes that friction in three steps:

1. **The answer** — the cheapest full crafting chain for N of a recipe, with cost and profit.
2. **The shopping** — one Auction House scrape for real listing prices, a shopping list of what to buy where, and assisted buying.
3. **The doing** — a stateful task list (buy → mail to alt → alt crafts → mail back → craft) that resumes on whichever character logs in.

Success: the user picks a recipe, types a quantity, and the addon tells them exactly what to buy, where, for how much, which character crafts what, and whether it's worth it — then walks them through it across characters.

## 2. Goals, non-goals, anti-goals

**Goals**
- Craft Chain window with full reagent tree, buy-vs-craft per line, profit panel.
- Multiple concurrent plans feeding one combined Shopping List and Task List.
- Cross-character crafting using recipes known by the user's own characters (and, opt-in per line, named non-owned crafters).
- Shopping List with Estimated vs Actual (scraped) prices.
- AH scrape of shopping-list items, "Buy next" with price guard, vendor "Buy all from this vendor".
- Pluggable price sources (built-in, TSM, Auctioneer, Auctionator, others).
- Proper release hygiene: TOC metadata, CHANGELOG.md, README.md, in-game changelog shown on version change.

**Non-goals (v1)**
- Other game versions (Retail, Classic Era, Mists/Cata Classic) — listed as future TODO.
- Full AH scans (explicitly rejected by the user).
- Counting alts' inventories when planning — future TODO. Only the current character's bags + bank count.
- Automatically sending mail or attaching items (task list tracks mail; it doesn't do it). *(Builder's call to revisit; not requested.)*

**Anti-goals (failure even if it "works")**
- Moving, hiding, or writing to any Blizzard UI element. Only reading and `hooksecurefunc`/`HookScript`-style observation are allowed.
- Owning materials making an unprofitable craft look profitable (profit always uses full market cost).
- Silently buying at prices meaningfully above what was scraped.
- Debug/API-probe code shipping in a release.
- Maths bugs (rounding, loops, shared-mat allocation) discovered only in game.

## 3. Constraints

- **Forever API (confirmed by the Phase 0 probe):** Mainline APIs only — `C_AuctionHouse` commodity search/buy, `C_TradeSkillUI`, `C_MerchantFrame`, `C_Container`, `C_Item`, `C_Bank`. The Classic AH/trade-skill functions and the old globals `GetItemInfo`, `GetItemCount`, `GetMerchantItemInfo` do not exist. See §6.
- **Hardware-event rule:** every AH/vendor purchase must come from a user click. One click = one purchase action (Mainline commodity buys may also need start+confirm within that click flow).
- **SavedVariables** are account-wide (or per-character) and written on logout/reload — this is how state passes between characters.
- Recipe details for a profession are generally only readable while that profession window is open; at login only the profession list/levels are cheaply available.
- AH prices are not available to addons except by querying the AH while it's open.

## 4. Approaches considered

| | Approach | Trade-off |
|---|---|---|
| **A (chosen)** | Ace3 (embedded via `.pkgmeta` externals) + pure-Lua core logic tested out of game with `busted`; vendor data learned at merchants; price sources behind one adapter interface | Small library footprint; options/DB/events for free; maths proven before in-game testing |
| B | Same split, no libraries | Nothing to ship, but hand-rolled options panel and SavedVariables handling |
| C | Everything in-game, no external tests | Fastest start; every maths bug found in game |

**Ace3 distribution:** embedded (not a CurseForge required dependency), so manual/Wago/GitHub installs work. Libraries come from `.pkgmeta` externals at package time and are not committed to source. Ace3 may additionally be listed as an optional relation on CurseForge.

## 5. Decided behaviour

### 5.1 Cheapest Crafting window (Chain tab)
- One window with three tabs: **Chain**, **Task List**, **Shopping List** (0.3.0; replaced the separate Task List and Shopping List windows). It opens beside the native professions window on the Chain tab (clear of any tabs on that window's right edge) and closes with it when it opened with it. It can also be opened on its own (minimap button, slash command), and dragged anywhere; a dragged position is kept until "Reset window position" in Options.
- The Chain tab shows the recipe currently selected in the profession window.
- Lines under a line that is bought, or under items already owned, read "not needed". Lines owned in full and "not needed" lines highlight neither Buy nor Craft (no gold box, no green; 0.4.4). Every line shows what is already owned ("4 (have 4)"), bought lines included.
- **Reagent tree:** follows every craftable reagent down to what must be bought/gathered. Each line: item, quantity, buy cost, craft cost, crafter; the cheaper cost is green. Clicking the Buy or Craft cost chooses it for that line; the chosen one has a gold box (there is no separate "Use" column). Lines where crafting is cheaper start expanded.
- **The product line** has a Buy cost too (0.4.0): when buying the finished item outright is cheaper than crafting it, Buy is chosen, and lines under it read "not needed". The Profit Panel still uses the full crafting chain.
- **Multi-item slots:** cheapest acceptable item is used.
- **Loops:** a recipe that needs its own product further down shows as "loop" and is treated as buy-only at that point.
- **Depth limit:** 12 levels.
- **Quantity box ("How many to make"):** crafts round up to whole crafts at every level; surplus output is listed as "left over".
- **Craftable means:** current character knows the recipe, OR another owned character knows it in a profession ticked in Options. Non-owned crafters (see Options) are **never** chosen automatically; lines they could craft show a marker, and the user can choose them per line.
- **Inventory:** current character's bags + bank (bank as last seen) reduce what needs to be bought/crafted. The Profit Panel always uses full market cost regardless of inventory.
- **Cheapest Build List:** a table of what to buy/gather for the chain (item, need, have, to buy, from, each, total) with the total to buy, then any leftovers.
- **Money** is shown as text with the unit letters coloured: g gold, s silver, c copper.
- **Profit Panel** (below the tree):
  - Base crafting cost — cost of buying all first-level reagents.
  - Full chain cost — cost of the cheapest chain with all raw materials purchased.
  - Saved by crafting vs buying first-level reagents (base − full chain).
  - AH sell information for the product (price, source, age; per-unit and × quantity).
  - Profit of the full chain, with fine print under it: "after 5% AH cut".
- **"Add Work Order"** (was "Add to Task List" before 0.5.0) adds this chain, with the user's buy/craft choices, as a plan. The Shopping List follows from the plans' buy steps.

### 5.2 Plans
- Multiple plans may be active. Each plan = recipe + quantity + chosen chain (+ any per-line crafter overrides).
- Buy and mail steps merge across plans (one AH trip, one mail per recipient). A plan can be cancelled on its own.
- **A plan's tasks are worked out once, when it is added** (0.3.0), from the adding character's bags + bank less what older plans already count on, and saved with the plan. They are never recomputed by inventory changing as the plan is worked (items bought, crafted, mailed), another character logging in, or another recipe being selected; only their progress changes. **The one exception is a Scrape at the Auction House** (0.4.0, §5.5): the current character's plans are then solved again with the scraped prices.
- **When a plan's final craft is done, the plan and all its steps leave the Task List**, and the mail/crafts its steps counted are used up so they don't tick other plans.
- Owned materials shared between plans are allocated in plan-creation order.
- **Recipes are added to plans only from the Craft Chain window.** There is no other way to add a recipe.
- **Per-line buy/craft choice:** each line defaults to the cheaper option, and the user can switch any line between Buy and Craft before adding. The plan stores these choices until a scrape re-solves it (then the cheapest wins everywhere).
- **Adding a recipe again, or another recipe with shared materials, combines into the one Task List:** each add is stored as its own plan with its own fixed tasks, and the list shows them merged (same step = one line with the quantities added up), with a **Work Orders** section (called Making before 0.5.0) totalling each recipe (e.g. "152 Double-stitched Woolen Shoulders"; Remove removes all of it; **View Chain** (0.4.5) opens the Chain tab on that recipe at that quantity with the plan's Buy/Craft choices; **Craft N** (0.5.2), for work orders whose last craft is the current character's, calls C_TradeSkillUI.CraftRecipe for the crafts left in one click, enabled only with that profession open and the reagents for every craft left in the bags). Steps that now need more are un-ticked (hand ticks on them are cleared), and show what is missing.

### 5.3 Shopping List (tab)
- A tab of the Cheapest Crafting window. Opened via a "Shopping List" button on the profession window, or by slash command; at the Auction House it opens itself when there is something to buy there (0.4.1: nothing is added to the Auction House window). The profession-window button only opens the list; it does not add recipes. View-only.
- Lists what the Task List's buy steps still need: items already bought (in bags, mailed on or used) or in the bank count as had.
- **At a merchant** who sells something the list still needs, the window opens on the Shopping List tab and those rows get a **Buy N** button that buys what is missing (whole lots), plus **Buy all from this vendor** (§5.5). Both use the price guard.
- **At the Auction House**, the top of the tab has **Scrape Auction House** and **Buy next** (§5.5), the price guard's prompt when it stops, and a note of what the last scrape changed.
- Sections: **Auction House**, **Vendor**, **Done**.
- Crafted reagents never appear; their materials do.
- Footer: vendor subtotal and AH total.
- Header label: **"Estimated Prices"** unless the items have been scraped, then **"Actual Prices"**.
- AH total walks the scraped listings cheapest-first by quantity (need 30 Silk; 10 @ 1s + 20 @ 2s = 50s).
- Vendor items show vendor name and zone (from vendor data).
- Vendors sell in lots (e.g. 5 water for 25c): a vendor buy of N costs `ceil(N / lot) × lot price`. Only vendors of the current character's faction (or neutral) are used.

### 5.4 Pricing
- One price service used by every window.
- Sources: **Built-in**, **TSM**, **Auctioneer**, **Auctionator**, others as adapters. Options dropdown; default = a detected 3rd-party addon, else Built-in.
- **Built-in AH prices** come only from (a) Shopping List scrapes and (b) passive capture of AH searches the user runs themselves (commodity results, items recipes use). No full scans. Items with no price show "no price — scrape at AH". The user's own auctions are left out of both.
- **A scrape less than 15 minutes old beats a 3rd-party source** (0.4.0; an hour in 0.4.0, 15 minutes since 0.4.1): real listings win over a market average; a recent scrape with nothing listed means no AH price.
- **`~` marks estimates** (0.4.1): an Auction House buy price that isn't an exact price from a scrape in the last 15 minutes (no recent scrape, or fewer listed than needed) is shown with `~` in front — Chain Buy costs, the Cheapest Build List, Shopping List rows and the AH total. "Actual Prices" means no row has a `~`.
- Each price carries its age; stale prices are visibly marked. Scraped data persists until overwritten.
- A Shopping List scrape always provides exact per-listing data and the "Actual Prices" total, even when a 3rd-party source is selected for estimates.
- **Vendor prices: learned only, nothing bundled** (user decision). Whenever any of the user's characters opens a merchant, the addon records each item sold: lot price, lot size, vendor name, zone, faction and limited stock if shown. Items with an extended (currency/token) cost are not recorded. The data is account-wide and updated on every visit. Items never seen at a vendor are priced from the AH only.
  - Rejected: a library (none exists for Forever: Lib-ItemDB_VendorPrices1 is from 2008 and sell-price only), ForeverDB as a dependency (a full addon overhaul, not just data), and extracting VendorScout's GPL-3.0 data (would force GPL-3.0).

### 5.5 Auction House integration
*(0.4.0; details in `2026-12-12-auction-house-design.md`.)*
- **"Scrape Auction House"** (on the Shopping List tab at the AH; nothing is added to the AH window): searches every item of the current character's plans — raw materials, crafted reagents and products — one commodity search at a time (the next sent when the results arrive or the AH throttle is ready; a search with no answer in 5 s is skipped), and stores every listing (unit price, quantity) with a timestamp. Items that don't stack are not searched; an item whose search answers with single items (`ITEM_SEARCH_RESULTS_UPDATED`) is not a commodity and is bought by hand. (`C_AuctionHouse.GetItemCommodityStatus` takes an item location, not an item ID — found in game in 0.4.0.)
- **Re-solve after a scrape:** the current character's plans are solved again with the new prices; cheapest wins at every level, earlier per-line choices included, and the product itself may become a buy. Only what is left to make is solved, with bags and bank counted as owned and the old steps' observations used up. Plans with work already on another character, and other characters' plans, are left alone. A chat line and a note on the Shopping List say what switched and what it saves.
- **"Buy next":** each click buys the next AH row's missing count (capped at what the scrape shows listed). The click asks the server for the price (`StartCommoditiesPurchase` needs a click); within the guard the purchase is confirmed at once. **Price guard:** if the server's total is more than X% (default **5%**) above the scraped cost of the same quantity, stop and prompt: *Buy anyway / Skip / Rescrape*. If the client refuses to confirm outside a click, the button asks for a confirm click from then on. Items with no scrape in the last 15 minutes are searched first; items not listed are skipped; non-commodities are listed "Buy by hand"; prices that never answer are dropped after 15 s; an expired price is asked again; a price that may belong to another purchase started meanwhile is never confirmed. Bought items are skipped for the rest of the visit.
- Purchases advance Task List buy steps through the bag counts (commodities arrive in the bags) and move items to Done.
- **Vendor:** at a merchant, **"Buy all from this vendor"** buys the next list item sold there per click (whole lots). Guard: the live lot price against what that vendor charged before this visit; above the guard → *Buy anyway / Skip*. The per-item Buy N buttons use the same guard.

### 5.6 Task List (tab)
- A tab of the Cheapest Crafting window; opens on its own via slash command (`/cc`), independent of any profession window. *(Claude's call: also opens itself at the mailbox when the current character has mail steps.)*
- Minimap button: left-click opens/closes the window, right-click opens Options.
- At login, if the current character has pending steps, a one-line chat message: "N tasks waiting — /cc".
- Generated from active plans: Buy (AH/vendor), Mail X to Character, Craft on Character, Mail back, Craft final — with quantities.
- Stored account-wide; resumes on any character. Each step knows which steps must be done first (the items aren't there before): those still waiting are dimmed; ready steps for the logged-in character are highlighted. Mail back always follows the craft that makes the items. Craft steps read "Craft 24 Copper Bar on Character" (items, no "×").
- **Automatic ticking** by comparing what the relevant character has (bags, mail sent/received, crafted counts) against what is needed. Only items on the character count: items in the bank don't tick a step. A step met once stays ticked (crafting uses its items up); a step whose quantity grows (a new work order merges into it, or a replan) is un-ticked. Every step has a manual tick/untick override.
- **Lines state the task's total (0.5.0)**: "Obtain 152 Fine Thread" (buy steps), "Craft 3 … on <char>"; mail and waiting lines unchanged. Columns: **Alts** (other characters' bags + bank as last seen; hover lists each), **In Bank**, **On Hand** (the line's character's bags), **Required** (the quantity).
- **Shortage warning (0.5.0)**: once an open craft's crafter has had everything its remaining crafts need in the bags, a red line under its work order says what is short if some of it leaves ("short 2 Bolt of Woolen Cloth for the last 2 Woolen Cape (have 2, need 4)").
- **At a mailbox**, a mail step for the current character gets a **Mail** button when all of its remaining items are in the bags: it attaches them (splitting a stack when needed) and sends them to the recipient.
- Non-owned crafter steps: "Mail to Guildie" ticks on send; "Waiting on N from Guildie" ticks on receipt.

### 5.7 Character & profession tracking
- At login and whenever a profession window opens, record the character's professions, skill levels and known recipes (with reagent schematics) to account-wide data.
- **Recipe data comes from the game, including unlearned recipes** (probe: Tailoring lists 472 recipes, 16 learned, with readable schematics for all). Opening a profession on any character records every recipe of that profession; only learned ones are marked known for that character. No bundled recipe dataset. Recipes without an output item (e.g. enchants) are skipped; only required basic reagent slots count. A linked or guild profession window never marks recipes known.
- Non-owned crafters can only be used for professions whose recipes have been recorded (some owned character has opened that profession).
- **Crafts** are detected from `UNIT_SPELLCAST_SUCCEEDED` (player) where the spell ID is a recorded recipe ID (`TRADE_SKILL_CRAFT_RESULT` does not exist on Forever).
- **Mail:** `MAIL_SEND_SUCCESS` has no payload, so the recipient and attachments are captured when Send is pressed (hook on `SendMail`, attachments read from the send slots) and committed on `MAIL_SEND_SUCCESS`, dropped on `MAIL_FAILED`. Items taken from the inbox are recorded with their sender. Names are stored as the full character key: "First Last" on WoW: Forever (regionally unique names; realms are only rulesets), `Name-Realm` on realm clients.
- **Bag/bank counts** for items in active plans are snapshotted per character (bags live, bank as last seen) and feed both planning (current character) and task ticking (all characters).
- Task-progress observations (sent / received / crafted counts) are reset when the last active plan is removed.

### 5.8 Options (Ace3 config)
- **Professions to Include:** one checkbox per crafting profession; grey text naming which characters have it; tooltip listing them. When a character with a profession logs in (addon enabled), that profession is auto-ticked and the character is listed. *(Auto-tick happens the first time that character–profession pair is seen, so a later untick sticks.)*
- **Non-owned crafters:** add character name + profession(s); used only when chosen per line.
- **Price source** dropdown (auto-defaults to detected TSM/Auctioneer/etc.).
- **Price guard %** (default 5; 20 before 0.4.0).
- Show changelog on update (default on).

### 5.9 Versioning & docs
- TOC: `## Title`, `## Version`, `## Author`, `## Interface` (value from Phase 0), `## SavedVariables`.
- `CHANGELOG.md` with all changes; changelog also viewable in game (slash command + Options button).
- On login, if the addon version differs from the last version seen on this account, show the in-game changelog.
- `README.md` maintained as the addon progresses.
- Future TODO list (in README): other game versions; counting alts' inventories.

- **Nothing runs on a schedule:** everything reacts to game events or clicks. Only one-off delays (folding event bursts, a typing pause, waiting for an inbox item to land, login messages) and an OnUpdate while dragging the minimap button.

## 6. Delivery phases

- **Phase 0 — API probe (throwaway, never shipped):** separate addon folder `CheapestCrafting_Debug` with `/ccdebug`, excluded from packaging. Reports `GetBuildInfo`/interface number; which of `C_AuctionHouse` vs Classic AH functions exist and work; `C_TradeSkillUI` recipe/schematic/slot functions and their return shapes; merchant and mail APIs; presence of TSM/Auctioneer/Auctionator APIs. **Unlearned recipes:** whether the profession recipe list (e.g. `C_TradeSkillUI.GetAllRecipeIDs`) includes recipes the character hasn't learned (with a learned flag), and whether their reagent schematics can be read. If both work, recipe data for unknown recipes (and for non-owned crafters' professions) comes from the game; if not, a bundled recipe dataset is considered, with its licence checked first. The user runs it in game and returns output; the addon is then built against exactly that API.
- **Phase 0 results (probe run 2026-12-11):** `GetBuildInfo()` → `1.60.1`, `71346`, interface `16001`. AH: `C_AuctionHouse.SendSearchQuery(MakeItemKey(id), {}, true)` → `COMMODITY_SEARCH_RESULTS_UPDATED(itemID)`; `GetCommoditySearchResultInfo(id, i)` → `{ unitPrice, quantity, auctionID, ... }`. Professions: `C_TradeSkillUI.GetAllRecipeIDs` lists learned and unlearned recipes; `GetRecipeInfo(id).learned`; `GetRecipeSchematic(id, false)` → `{ outputItemID, quantityMin, quantityMax, reagentSlotSchematics = { { required, reagentType, quantityRequired, reagents = { { itemID } } } } }`; `GetBaseProfessionInfo()` → `{ professionName, skillLevel, maxSkillLevel }`; `GetTradeSkillLine` absent. Merchant: `C_MerchantFrame.GetItemInfo(i)` → `{ name, price, stackCount, numAvailable (-1 = unlimited), hasExtendedCost, isPurchasable }`; `GetMerchantItemID(i)`. Items: `C_Item.GetItemInfo` (14th return = bindType), `C_Item.GetItemCount(id, includeBank)`. Events: `MAIL_SHOW`, `MAIL_SEND_SUCCESS` (no args), `BANKFRAME_OPENED`, `BAG_UPDATE_DELAYED`, `UNIT_SPELLCAST_SUCCEEDED(unit, castGUID, spellID)`; `AUCTION_ITEM_LIST_UPDATE` and `TRADE_SKILL_CRAFT_RESULT` do not exist. 3rd party: TSM (`TSM_API.GetCustomPriceValue`) present; Auctionator, Auctioneer absent.
- Later phases: left to the plan.

## 7. Decided by Claude (user may override)

- Addon name/folder: `CheapestCrafting`. No runtime dependencies beyond embedded libraries.
- Libraries: AceAddon, AceDB, AceEvent, AceConsole, AceGUI, AceConfig/AceConfigDialog, LibStub, CallbackHandler. The minimap button is hand-built (no LibDBIcon).
- Core logic (pricing maths, chain solver, rounding, plan merge/allocation, task generation/ticking) in pure Lua with no WoW API calls, tested with `busted` on Lua 5.1.
- Profit after 5% AH cut; deposit ignored.
- Passive capture of user-initiated AH searches into built-in prices.
- Inventory reduces needs at every level (owning intermediates reduces crafts).
- Crafter selection when several owned characters know a recipe: current character first, else first in a stable order; user can change per line.
- "Never write to Blizzard UI" means Blizzard's own frames/elements are never moved, hidden, resized or modified. Our own buttons may be anchored to the edges of Blizzard windows (Profession, AH, Merchant) and shown/hidden via `HookScript("OnShow"/"OnHide")` and events; they are separate frames we create.
- Planning order: the implementation plan covers Phase 0 (probe), the pure-Lua core, data capture, options, Craft Chain, Shopping List, Task List and versioning first. The AH scrape / Buy next / passive-capture work is planned only after Phase 0 results confirm which AH API Forever uses — no dual-API code.
- Bind-on-pickup reagents can't be mailed: such a reagent must be crafted/gathered by the character who uses it; the chain solver treats cross-character routes for it as unavailable.
- In-game changelog: `CHANGELOG.md` is the source of truth; a build script generates `Changelog.lua`, and a test checks they match.

## 8. Left to the builder

- Window layout details, frame styling, and widget choice (Ace3 GUI vs hand-built frames).
- SavedVariables schema and migrations.
- Exact AH query pacing/throttling for scrapes.
- Packaging pipeline (BigWigs packager via GitHub Actions or CurseForge).
- CraftLib (standalone recipe-data library) may also help with recipe data for non-owned crafters.
