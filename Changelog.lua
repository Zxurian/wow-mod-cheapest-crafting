-- GENERATED from CHANGELOG.md by tools/gen_changelog.lua. Do not edit.
local _, ns = ...

ns.Changelog = {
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
