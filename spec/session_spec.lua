local H = require("spec.helper")
local F = require("spec.fixtures")

local MODULES = { "Listings", "PriceService", "RecipeDB", "ChainSolver", "Profit", "Plans", "Planner",
                  "ShoppingList", "Tasks", "Obs", "DB", "VendorDB", "Session" }

describe("Session", function()
  local ns, g
  local function now() return 100 end

  before_each(function()
    ns = H.load(unpack(MODULES))
    local w = F.world()
    g = ns.DB.ensure({ recipes = w.db.recipes, known = w.db.known, chars = w.db.chars, items = w.db.items,
                       includedProfessions = w.ctx.includedProfessions, scrapes = w.scrapes })
    for id, rec in pairs(w.vendor) do ns.VendorDB.record(g.vendors, id, rec) end
  end)

  local function args(t)
    local a = { global = g, charKey = "Main-R", faction = "Alliance", inventory = {}, now = now }
    for k, v in pairs(t or {}) do a[k] = v end
    return a
  end

  it("context", function()
    g.guildies["Bob-R"] = { Tailoring = true }
    local ctx = ns.Session.context(g, "Main-R")
    assert.equal("Main-R", ctx.current)
    assert.equal(g.includedProfessions, ctx.includedProfessions); assert.equal(g.guildies, ctx.guildies)
  end)

  it("prices honours faction", function()
    assert.equal(10, (ns.Session.prices(g, "Alliance", nil, now):vendorUnit(2320)))
    assert.is_nil((ns.Session.prices(g, "Horde", nil, now):vendorUnit(2320)))
  end)

  it("prices uses the adapter", function()
    local ps = ns.Session.prices(g, "Alliance", function() return 7 end, now)
    assert.same({ 7, "adapter" }, { ps:ahUnit(2589) })
  end)

  it("compute builds the list, steps and pending counts", function()
    ns.Plans.add(g.store, 3840, 1, {}, {}, "Main-R", 0)
    local s = ns.Session.compute(args())
    assert.equal(40, s.list.ahTotal); assert.equal(10, s.list.vendorSubtotal)
    assert.equal(4, #s.steps); assert.equal(4, s.pending)
    assert.equal(1, #s.planned.solved); assert.is_table(s.obs.counts); assert.equal("Main-R", s.ctx.current)
    assert.equal(0, ns.Session.compute(args{ charKey = "Alt-R" }).pending)
  end)

  it("compute with no plans is empty", function()
    local s = ns.Session.compute(args())
    assert.equal(0, #s.steps); assert.equal(0, s.pending); assert.equal(0, s.list.ahTotal)
  end)

  it("chain prices the profit panel", function()
    local c = ns.Session.chain(args{ recipeID = 3840, quantity = 1 })
    assert.equal(140, c.profit.profit); assert.equal(50, c.profit.fullChainCost)
    assert.same({ unit = 200, source = "scrape", age = 100 }, c.sell)
    assert.is_table(c.result.market)
  end)

  it("chain profit uses the full chain (leftover reuse)", function()
    local c = ns.Session.chain(args{ recipeID = 9005, quantity = 1 })
    assert.equal(20, c.result.market.craftCost)
    assert.equal(10, c.profit.fullChainCost)
  end)

  it("chain profit ignores inventory", function()
    local c = ns.Session.chain(args{ recipeID = 3840, quantity = 1, inventory = { [2996] = 2 } })
    assert.equal(50, c.profit.fullChainCost); assert.equal(0, c.result.actual.children[1].crafts)
  end)

  it("adding the first plan clears observations made before it", function()
    ns.Obs.addCrafted(g.obs, "Main-R", 2963, 20)
    g.overrides["craft:Main-R:2963"] = true
    ns.Session.addPlan(g, 3840, 1, {}, {}, "Main-R", 0)
    assert.same(ns.Obs.new(), g.obs); assert.same({}, g.overrides)
    assert.equal(1, g.store.plans[3840].quantity)
    ns.Obs.addCrafted(g.obs, "Main-R", 2963, 2)
    ns.Session.addPlan(g, 3841, 1, {}, {}, "Main-R", 0)
    assert.equal(2, g.obs.crafted["Main-R"][2963])
  end)
end)

