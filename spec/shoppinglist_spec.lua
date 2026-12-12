local H = require("spec.helper")
local F = require("spec.fixtures")

local ns = H.load("Listings", "RecipeDB", "ChainSolver", "Plans", "Planner", "ShoppingList")

local SILK = 4306

describe("ShoppingList.build", function()
  local w
  before_each(function() w = F.world() end)

  local function gloves(inventory)
    local store = ns.Plans.newStore()
    ns.Plans.add(store, 3840, 1, {}, {}, "Main-R", 0)
    return ns.Planner.solveAll(store, w.db, w.ctx, w.ps, inventory or {})
  end

  local function build(planned, now)
    return ns.ShoppingList.build(planned, w.ps, { now = now or 100 })
  end

  it("splits gloves x1 into AH and vendor sections with totals", function()
    local list = build(gloves())
    assert.equal(1, #list.ah); assert.equal(1, #list.vendor); assert.equal(0, #list.done)
    local linen = list.ah[1]
    assert.equal(2589, linen.itemID); assert.equal(4, linen.need); assert.equal(0, linen.have)
    assert.equal(4, linen.toBuy); assert.equal(40, linen.cost); assert.equal("ah", linen.source)
    local thread = list.vendor[1]
    assert.equal(2320, thread.itemID); assert.equal(10, thread.cost); assert.equal(10, thread.unitPrice)
    assert.equal("Tailoring Supplies", thread.vendor); assert.equal("Stormwind", thread.zone)
    assert.equal(10, list.vendorSubtotal); assert.equal(40, list.ahTotal); assert.equal(0, list.ahUnpriced)
  end)

  it("moves items already owned to done", function()
    local list = build(gloves({ [2589] = 4 }))
    assert.equal(0, #list.ah); assert.equal(1, #list.done)
    assert.equal(2589, list.done[1].itemID); assert.equal(4, list.done[1].have)
    assert.equal(0, list.done[1].toBuy); assert.equal(0, list.ahTotal)
  end)

  it("buys only what is not owned", function()
    local list = build(gloves({ [2589] = 3 }))
    assert.equal(1, list.ah[1].toBuy); assert.equal(10, list.ah[1].cost)
  end)

  it("walks fresh scraped listings for the spec example", function()
    w.scrapes[SILK] = { scannedAt = 50, listings = { { unitPrice = 100, quantity = 10 },
                                                     { unitPrice = 200, quantity = 20 } } }
    local list = build({ raw = { [SILK] = 30 }, remaining = {} })
    local row = list.ah[1]
    assert.equal(5000, row.cost); assert.is_true(row.actual); assert.is_false(row.short)
    assert.equal(50, row.ageSeconds)
    assert.equal("Actual Prices", list.label); assert.equal(5000, list.ahTotal)
  end)

  it("treats a stale scrape as an estimate", function()
    w.scrapes[SILK] = { scannedAt = 0, listings = { { unitPrice = 100, quantity = 10 },
                                                    { unitPrice = 200, quantity = 20 } } }
    local list = build({ raw = { [SILK] = 30 }, remaining = {} }, 3601)
    local row = list.ah[1]
    -- estimate still walks the (stale) listings, like the solver: 10@100 + 20@200
    assert.is_false(row.actual); assert.equal(5000, row.cost)
    assert.equal("Estimated Prices", list.label)
  end)

  it("an estimate once the scrape is over 15 minutes old", function()
    w.scrapes[SILK] = { scannedAt = 0, listings = { { unitPrice = 100, quantity = 10 } } }
    local list = build({ raw = { [SILK] = 2 }, remaining = {} }, 901)
    assert.is_false(list.ah[1].actual); assert.is_true(list.ah[1].approx); assert.is_true(list.ahApprox)
    assert.equal("Estimated Prices", list.label)
  end)

  it("approx marks AH rows not priced exactly", function()
    w.scrapes[SILK] = { scannedAt = 100, listings = { { unitPrice = 100, quantity = 10 } } }
    local exact = build({ raw = { [SILK] = 2 }, remaining = {} })
    assert.is_false(exact.ah[1].approx); assert.is_false(exact.ahApprox)
    local short = build({ raw = { [SILK] = 30 }, remaining = {} })
    assert.is_true(short.ah[1].approx); assert.is_true(short.ahApprox)
  end)

  it("marks short rows", function()
    w.scrapes[SILK] = { scannedAt = 100, listings = { { unitPrice = 100, quantity = 10 } } }
    local list = build({ raw = { [SILK] = 30 }, remaining = {} })
    local row = list.ah[1]
    assert.is_true(row.short); assert.equal(1000, row.cost); assert.is_true(row.actual)
  end)

  it("keeps unpriced items in the AH section with no cost", function()
    local list = build({ raw = { [7777] = 2, [2589] = 1 }, remaining = {} })
    assert.equal(2, #list.ah)
    assert.equal(2589, list.ah[1].itemID); assert.equal(7777, list.ah[2].itemID)
    assert.is_nil(list.ah[2].cost); assert.equal(1, list.ahUnpriced); assert.equal(10, list.ahTotal)
    assert.equal("Estimated Prices", list.label)
  end)

  it("uses the adapter estimate when there is no fresh scrape", function()
    w.ps.adapter = function(id) if id == SILK then return 150 end end
    local list = build({ raw = { [SILK] = 2 }, remaining = {} })
    assert.equal(300, list.ah[1].cost); assert.is_false(list.ah[1].actual)
  end)

  it("uses a fresh scrape even when an adapter is selected", function()
    w.ps.adapter = function() return 999 end
    w.scrapes[SILK] = { scannedAt = 100, listings = { { unitPrice = 100, quantity = 10 } } }
    local list = build({ raw = { [SILK] = 2 }, remaining = {} })
    assert.equal(200, list.ah[1].cost); assert.is_true(list.ah[1].actual)
  end)

  it("marks a fresh scrape with no listings as actual and short (review fix)", function()
    w.ps.adapter = function() return 7 end
    w.scrapes[SILK] = { scannedAt = 90, listings = {} }
    local list = build({ raw = { [SILK] = 4 }, remaining = {} })
    local row = list.ah[1]
    assert.is_true(row.actual); assert.is_true(row.short); assert.equal(0, row.cost)
  end)

  it("charges vendor lots", function()
    w.vendor[159] = { price = 25, lot = 5, vendor = "Innkeeper", zone = "Goldshire", faction = "Alliance" }
    local list = build({ raw = { [159] = 6 }, remaining = {} })
    local row = list.vendor[1]
    assert.equal(159, row.itemID); assert.equal(50, row.cost); assert.equal(5, row.lot)
    assert.equal(5, row.unitPrice); assert.equal(50, list.vendorSubtotal)
  end)

  it("picks the cheaper total for the quantity to buy, not the per-unit price (lots)", function()
    w.vendor[159] = { price = 25, lot = 5, vendor = "Innkeeper", zone = "Goldshire" }
    w.scrapes[159] = { scannedAt = 100, listings = { { unitPrice = 6, quantity = 100 } } }
    local list = build({ raw = { [159] = 1 }, remaining = {} })
    assert.equal(0, #list.vendor); assert.equal(1, #list.ah); assert.equal(6, list.ah[1].cost)
  end)
end)

