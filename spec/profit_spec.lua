local H = require("spec.helper")
local F = require("spec.fixtures")

local ns = H.load("RecipeDB", "ChainSolver", "Profit")

describe("Profit.compute", function()
  local w, market, recipe
  before_each(function()
    w = F.world()
    market = ns.ChainSolver.solve{ recipeID = 3840, quantity = 1, db = w.db, ctx = w.ctx, prices = w.ps }.market
    recipe = w.db.recipes[3840]
  end)

  it("gives the anchor numbers for gloves x1", function()
    local p = ns.Profit.compute(market, recipe, 200)
    assert.same({ baseCost = 70, fullChainCost = 50, saved = 20, quantityMade = 1, sellUnit = 200,
                  sellTotal = 200, sellAfterCut = 190, profit = 140 }, p)
  end)

  it("has no profit without a sell price, but still the savings", function()
    local p = ns.Profit.compute(market, recipe, nil)
    assert.is_nil(p.profit); assert.is_nil(p.sellTotal); assert.is_nil(p.sellAfterCut)
    assert.equal(20, p.saved)
  end)

  it("floors the AH cut", function()
    assert.equal(31, ns.Profit.compute(market, recipe, 33).sellAfterCut)
  end)

  it("has no base cost when a first-level reagent has no buy price", function()
    w.scrapes[2996] = nil
    local m = ns.ChainSolver.solve{ recipeID = 3840, quantity = 1, db = w.db, ctx = w.ctx, prices = w.ps }.market
    local p = ns.Profit.compute(m, recipe, 200)
    assert.is_nil(p.baseCost); assert.is_nil(p.saved)
    assert.equal(50, p.fullChainCost); assert.equal(140, p.profit)
  end)

  it("sells everything the crafts make", function()
    local m = ns.ChainSolver.solve{ recipeID = 9001, quantity = 10, db = w.db, ctx = w.ctx, prices = w.ps }.market
    local p = ns.Profit.compute(m, w.db.recipes[9001], 10)
    assert.equal(12, p.quantityMade); assert.equal(120, p.sellTotal); assert.equal(114, p.sellAfterCut)
    assert.equal(40, p.fullChainCost); assert.equal(74, p.profit)
  end)
end)

describe("Profit full chain (review fix)", function()
  it("counts leftovers reused within the chain", function()
    local w = F.world()
    local r = ns.ChainSolver.solve{ recipeID = 9005, quantity = 1, db = w.db, ctx = w.ctx, prices = w.ps }
    local p = ns.Profit.compute(r.full, w.db.recipes[9005], 100)
    assert.equal(10, p.fullChainCost); assert.equal(85, p.profit)
  end)
end)
