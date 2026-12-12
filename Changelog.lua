-- GENERATED from CHANGELOG.md by tools/gen_changelog.lua. Do not edit.
local _, ns = ...

ns.Changelog = {
  {
    version = "0.5.2",
    date = "2026-12-12",
    lines = {
      "Task List: a **Craft N** button beside each work order you craft yourself crafts what is left of it in one click. It is greyed (hover says why) until the profession window is open and your bags hold the reagents for every craft left.",
    },
  },
  {
    version = "0.5.1",
    date = "2026-12-12",
    lines = {
      "Picking another recipe in the profession window switches the Cheapest Crafting window back to the Chain tab.",
    },
  },
  {
    version = "0.5.0",
    date = "2026-12-12",
    lines = {
      "Task List: every line states its task's total: **Obtain N item** (was \"Buy …\" / \"Take … from the bank\", which counted down) or **Craft N item**; Mail and Waiting lines are unchanged.",
      "Task List: new columns **Alts**, **In Bank**, **On Hand**, **Required**. Alts adds up your other characters' bags and banks; hover it for each one.",
      "Task List: a line stays ticked once met, so crafting that uses up its items no longer unticks it.",
      "Task List: \"Making\" is now **Work Orders**. When a work order's crafter once had everything for its remaining crafts in the bags and some has since left, a red line under it says what is short.",
      "Chain tab: \"Add to Task List\" is now **Add Work Order**.",
    },
  },
  {
    version = "0.4.5",
    date = "2026-12-12",
    lines = {
      "Task List: each recipe under \"Making\" has a **View Chain** button that opens the Chain tab on that recipe, at that quantity, with the Buy/Craft choices of that work order.",
    },
  },
  {
    version = "0.4.4",
    date = "2026-12-12",
    lines = {
      "Chain: a line you already have in full, and the lines under it, no longer highlight Buy or Craft (no gold box, no green): you are doing neither. Both costs stay visible in grey and can still be clicked.",
    },
  },
  {
    version = "0.4.3",
    date = "2026-12-12",
    lines = {
      "After a scrape, \"Prices changed\" is said once for all your plans (with the savings added up), not once per plan: adding the same recipe twice no longer repeats the note.",
    },
  },
  {
    version = "0.4.2",
    date = "2026-12-12",
    lines = {
      "Debug: `/cc clearah` clears all saved Auction House data — every scraped or captured price, which items aren't commodities, and whether buying needs a confirm click.",
    },
  },
  {
    version = "0.4.1",
    date = "2026-12-12",
    lines = {
      "Fixed an error when opening the window at the Auction House (and from the minimap while it was open): commodities are now told apart from gear by whether they stack, and by how the Auction House answers a search.",
      "Auction House buy prices show a `~` in front whenever they aren't exact prices from a scrape in the last 15 minutes (the Chain tab's Buy costs and Cheapest Build List, the Shopping List and its AH total). A scrape now counts as current for 15 minutes (it was an hour): for \"Actual Prices\", for beating the 3rd-party price source, and for Buy next.",
      "Nothing is added to the Auction House window any more: the Shopping List opens itself at the Auction House when there is something to buy there, and **Scrape Auction House** is at the top of the Shopping List.",
    },
  },
  {
    version = "0.4.0",
    date = "2026-12-12",
    lines = {
      "Auction House: **Scrape Shopping List** (beside the Shopping List button on the Auction House, and at the top of the Shopping List there) searches every item of your plans — materials, crafted reagents and the products — one at a time, and the Shopping List shows \"Actual Prices\". Your own auctions are left out.",
      "After a scrape, your plans are worked out again with the new prices: wherever buying is now cheaper than crafting (or the other way round), the Task List switches, and a chat line and a note on the Shopping List say what changed and what it saves. Work already done is kept. Plans with items already on another character, and other characters' plans, are left as they are (the note says so).",
      "The finished item can be bought too: when buying it outright is cheaper than crafting it, the plan becomes \"Buy N …\" (the Chain tab offers Buy on the product line; profit still shows the full crafting chain).",
      "Searches you run yourself at the Auction House are kept as prices for items your recipes use.",
      "A recent scrape beats the 3rd-party price source (TSM, …) for an hour: real listings win. A scrape that found none listed means no Auction House price.",
      "**Buy next** on the Shopping List at the Auction House: each click buys the next item's missing count from the cheapest listings. If the price is more than the price guard above what was scraped, it asks first: Buy anyway / Skip / Rescrape. Items not listed at all are skipped; items that aren't commodities are listed as \"Buy by hand\". If the game won't let the addon confirm a purchase by itself, the button asks for a second click to confirm.",
      "Price guard default is now 5%.",
      "At a merchant: **Buy all from this vendor** buys the next list item they sell with each click; it and the per-item Buy buttons ask first when the vendor's price went up by more than the price guard since your last visit.",
    },
  },
  {
    version = "0.3.2",
    date = "2026-12-12",
    lines = {
      "Chain: bought lines show what you already have (\"4 (have 4)\"), and reagents of items you already own read \"not needed\" instead of \"(have)\".",
    },
  },
  {
    version = "0.3.1",
    date = "2026-12-12",
    lines = {
      "Adding a recipe again, or another recipe that uses the same materials, combines into one Task List; \"Making\" shows the total of each recipe, and steps that now need more are un-ticked.",
      "Buy steps say how many are still missing (\"Buy 103 Fine Thread\" when you have 49 of 152), and \"Take N … from the bank\" when it's all in the bank. They update however the items arrive (buying, trade, mail).",
      "At a merchant who sells something you still need, the window opens on the Shopping List with a \"Buy N\" button for each of those items.",
      "Chain: lines under a bought line read \"not needed\" instead of \"(have)\".",
    },
  },
  {
    version = "0.3.0",
    date = "2026-12-12",
    lines = {
      "One Cheapest Crafting window with three tabs: Chain, Task List and Shopping List. It opens beside the profession window clear of its side tabs, and can be dragged anywhere (Options: \"Reset window position\").",
      "Minimap button: left-click opens/closes the window, right-click opens Options.",
      "Chain tab: the Use column is gone; click the Buy or Craft cost to choose it (a gold box marks the choice). \"Raw materials\" is now the Cheapest Build List table (need, have, to buy, where, each, total). \"Add to Shopping List\" is now \"Add to Task List\".",
      "Money shows g in gold, s in silver and c in copper everywhere.",
      "Task List no longer changes under you: a plan's tasks are fixed when you add it, so steps no longer disappear, change size or lose their ticks when you craft, mail, open a profession or log into another character.",
      "Steps wait for the steps before them (dimmed until ready), mail back always follows the craft, and craft steps read \"Craft 24 Copper Bar on …\" (no ×).",
      "Only items in your bags tick a step; items in the bank are shown as \"N in bank\".",
      "At a mailbox, a \"Mail\" button on your mail steps attaches the items from your bags and sends them.",
      "When the final item of a plan is made, the plan and all its steps leave the Task List.",
      "The Shopping List follows from the Task List's buy steps.",
    },
  },
  {
    version = "0.2.3",
    date = "2026-12-12",
    lines = {
      "Characters are now known by their full First Last name, as WoW: Forever names them (realms are only rulesets there). Data saved under \"Name-\" or \"Name-Realm\" by earlier versions moves to the full name automatically at login.",
      "Adding a crafter in Options asks for \"First Last\"; mail typed to an alt's first name is matched when only one known character has it.",
    },
  },
  {
    version = "0.2.2",
    date = "2026-12-12",
    lines = {
      "Fixed characters showing as \"Name-\" (no realm) in Options and elsewhere; data saved under the broken name is moved to the full Name-Realm automatically at login.",
    },
  },
  {
    version = "0.2.1",
    date = "2026-12-12",
    lines = {
      "All windows now use the game's own window style (title bar, close button, scroll bar, tabs) instead of plain grey frames.",
      "Craft Chain: item icons, arrow buttons to expand and collapse, a table with Need / Buy / Craft / Use / Crafter columns, raw materials with icons, and a cleaner profit panel.",
      "\"How many to make\" updates as you type and has up/down arrows (mouse wheel works too).",
      "Shopping List and Task List rebuilt with icons; fixed the Shopping List opening empty.",
      "Minimap button sits on the minimap's edge; shift-click it for Options. Options open in the game's Settings panel.",
      "Mining is now a profession you can include, so smelting ore is compared with buying bars.",
    },
  },
  {
    version = "0.2.0",
    date = "2026-12-11",
    lines = {
      "Craft Chain window beside the profession window: reagent tree with buy and craft costs (cheaper in green), per-line Buy/Craft and crafter choice, \"How many to make\", raw materials, leftovers and a profit panel; \"Add to Shopping List\".",
      "Shopping List window (Auction House, Vendor, Done; vendor lots and vendor name/zone; Estimated/Actual prices) with buttons on the profession window and the Auction House.",
      "Task List window and Craft Chain tab: buy, mail, craft and waiting steps across characters with automatic and manual ticking; remove plans; login reminder.",
      "Data capture: professions and every recipe of an opened profession, vendors (learned at merchants, faction-aware), bags and bank, mail sent and received, crafts.",
      "Price sources: TSM, Auctionator, Auctioneer or built-in, chosen in Options.",
      "Options (professions to include, non-owned crafters, price source, price guard, minimap button, changelog), minimap button, and this changelog on update.",
    },
  },
  {
    version = "0.1.0",
    date = "2026-12-11",
    lines = {
      "Core calculations: AH listing costs, price service, reagent tree solver (buy vs craft, rounding to whole crafts, leftovers, loops, 12-level depth limit, inventory), profit after the 5% AH cut.",
      "Plans, combined planning across plans with shared inventory, shopping list sections and totals, task list generation and progress.",
      "Addon TOC, changelog pipeline and README.",
    },
  },
}
