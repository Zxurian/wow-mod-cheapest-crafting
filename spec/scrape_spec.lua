local H = require("spec.helper")
local F = require("spec.fixtures")

local ns = H.load("RecipeDB", "Plans", "Scrape")
local Scrape = ns.Scrape

describe("Scrape", function()
  local g
  before_each(function()
    local w = F.world()
    g = { recipes = w.db.recipes, known = w.db.known, chars = w.db.chars, items = {},
          store = ns.Plans.newStore() }
  end)

  it("lists every item of this character's plans", function()
    ns.Plans.add(g.store, 3840, 1, {}, {}, "Main-R", 0)
    ns.Plans.add(g.store, 3841, 1, {}, {}, "Alt-R", 0)
    assert.same({ 2320, 2589, 2996, 4307 }, Scrape.itemsFor(g, "Main-R", 12))
    assert.same({}, Scrape.itemsFor(g, "Nobody-R", 12))
  end)

  it("records sorted listings with a time", function()
    local scrapes = {}
    Scrape.record(scrapes, 2589, { { unitPrice = 30, quantity = 2 }, { unitPrice = 10, quantity = 5, auctionID = 9 },
                                   { unitPrice = 20, quantity = 0 }, { quantity = 4 } }, 500)
    assert.same({ scannedAt = 500, listings = { { unitPrice = 10, quantity = 5 }, { unitPrice = 30, quantity = 2 } } },
                scrapes[2589])
  end)

  it("stores an empty list when nothing is listed", function()
    local scrapes = { [2589] = { scannedAt = 1, listings = { { unitPrice = 10, quantity = 5 } } } }
    Scrape.record(scrapes, 2589, {}, 600)
    assert.same({ scannedAt = 600, listings = {} }, scrapes[2589])
  end)

  it("recognises recipe items", function()
    assert.is_true(Scrape.isRecipeItem(g.recipes, 4307))   -- an output
    assert.is_true(Scrape.isRecipeItem(g.recipes, 9300))   -- an alternative reagent
    assert.is_false(Scrape.isRecipeItem(g.recipes, 99999))
  end)

  it("names other characters with plans", function()
    ns.Plans.add(g.store, 3840, 1, {}, {}, "Main-R", 0)
    ns.Plans.add(g.store, 3841, 1, {}, {}, "Zed-R", 0)
    ns.Plans.add(g.store, 3841, 1, {}, {}, "Alt-R", 0)
    ns.Plans.add(g.store, 3840, 1, {}, {}, "Alt-R", 0)
    assert.same({ "Alt-R", "Zed-R" }, Scrape.othersWithPlans(g, "Main-R"))
  end)
end)
