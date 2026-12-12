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
    ns.Session.addPlan(g, 3840, 1, {}, {}, "Main-R", 0, args())
    local s = ns.Session.compute(args())
    assert.equal(40, s.list.ahTotal); assert.equal(10, s.list.vendorSubtotal)
    assert.equal(4, #s.steps); assert.equal(4, s.pending)
    assert.is_table(s.obs.counts); assert.equal("Main-R", s.ctx.current); assert.is_table(s.byId)
    assert.equal(0, ns.Session.compute(args{ charKey = "Alt-R" }).pending)
  end)

  it("compute with no plans is empty", function()
    local s = ns.Session.compute(args())
    assert.equal(0, #s.steps); assert.equal(0, s.pending); assert.equal(0, s.list.ahTotal)
  end)

  it("a plan's tasks are frozen when added: later inventory or another character can't change them", function()
    ns.Session.addPlan(g, 3840, 1, {}, {}, "Main-R", 0, args())
    local before = ns.Session.compute(args())
    -- Bolts now in the bags (crafted for this plan) and logged in on an alt.
    local after = ns.Session.compute(args{ charKey = "Alt-R", inventory = { [2996] = 2 } })
    assert.equal(#before.steps, #after.steps)
    assert.equal(2, after.byId["craft:Main-R:2963"].crafts)
  end)

  it("freezing uses the owner's inventory, less what older plans set aside", function()
    ns.Session.addPlan(g, 3840, 1, {}, {}, "Main-R", 0, args{ inventory = { [2996] = 2 } })
    local first = ns.Session.compute(args())
    assert.is_nil(first.byId["craft:Main-R:2963"])          -- owned bolts used
    ns.Session.addPlan(g, 3840, 1, {}, {}, "Main-R", 0, args{ inventory = { [2996] = 2 } })
    local both = ns.Session.compute(args())
    assert.equal(2, both.byId["craft:Main-R:2963"].crafts)   -- the bolts are spoken for
  end)

  it("a finished plan is removed with its tasks and uses up its observations", function()
    local a = ns.Session.addPlan(g, 3840, 1, {}, {}, "Main-R", 0, args())
    local b = ns.Session.addPlan(g, 3840, 2, {}, {}, "Main-R", 0, args())
    ns.Obs.addCrafted(g.obs, "Main-R", 2963, 2)
    ns.Obs.addCrafted(g.obs, "Main-R", 3840, 1)
    local done = ns.Session.finishPlans(g)
    assert.equal(1, #done); assert.equal(a, done[1])
    assert.is_nil(g.store.plans[a.id]); assert.equal(b, g.store.plans[b.id])
    assert.is_nil(g.obs.crafted["Main-R"][3840]); assert.is_nil(g.obs.crafted["Main-R"][2963])
    assert.equal(0, #ns.Session.finishPlans(g))
    ns.Obs.addCrafted(g.obs, "Main-R", 3840, 2)
    assert.equal(1, #ns.Session.finishPlans(g))
    assert.is_nil(next(g.store.plans))
  end)

  it("a plan that buys its product finishes when bought", function()
    g.scrapes[4307] = { scannedAt = 0, listings = { { unitPrice = 40, quantity = 1000 } } }
    local p = ns.Session.addPlan(g, 3840, 3, {}, {}, "Main-R", 0, args())
    assert.is_true(p.rootBuy); assert.equal("buy:Main-R:4307", p.rootStep)
    assert.equal(1, #p.steps); assert.equal("buy:Main-R:4307", p.steps[1].id)
    assert.equal(0, #ns.Session.finishPlans(g))
    g.chars["Main-R"].counts = { [4307] = 3 }
    local done = ns.Session.finishPlans(g)
    assert.equal(1, #done); assert.equal(p, done[1])
  end)

  it("adding to the list combines with what is there and un-ticks steps that now need more", function()
    ns.Session.addPlan(g, 3840, 1, {}, {}, "Main-R", 0, args())
    g.overrides["buy:Main-R:2589"] = true
    g.overrides["other"] = true
    ns.Session.addPlan(g, 3840, 1, {}, {}, "Main-R", 0, args())
    assert.is_nil(g.overrides["buy:Main-R:2589"]); assert.is_true(g.overrides.other)
    local s = ns.Session.compute(args())
    assert.equal(8, s.byId["buy:Main-R:2589"].quantity); assert.equal(2, s.byId["craft:Main-R:3840"].crafts)
    assert.equal(4, #s.steps)
  end)

  it("a buy step's toBuy is what is missing (bags and bank count)", function()
    ns.Session.addPlan(g, 3840, 1, {}, {}, "Main-R", 0, args())
    g.chars["Main-R"].counts = { [2589] = 1 }
    g.chars["Main-R"].bank = { [2589] = 2 }
    local s = ns.Session.compute(args())
    assert.equal(1, ns.Tasks.toBuy(s.byId["buy:Main-R:2589"], s.obs))
  end)

  it("removing a plan drops ticks of steps no plan has any more", function()
    local a = ns.Session.addPlan(g, 3840, 1, {}, {}, "Main-R", 0, args())
    ns.Session.addPlan(g, 3840, 1, {}, {}, "Main-R", 0, args())
    g.overrides["craft:Main-R:3840"] = true
    g.overrides["gone"] = true
    ns.Session.removePlan(g, a.id)
    assert.is_true(g.overrides["craft:Main-R:3840"]); assert.is_nil(g.overrides.gone)
  end)

  it("the shopping list is what the buy steps still need (bank counts as had)", function()
    ns.Session.addPlan(g, 3840, 1, {}, {}, "Main-R", 0, args())
    g.chars["Main-R"].counts = { [2589] = 1 }
    g.chars["Main-R"].bank = { [2589] = 1 }
    local list = ns.Session.compute(args()).list
    local linen
    for _, row in ipairs(list.ah) do if row.itemID == 2589 then linen = row end end
    assert.equal(4, linen.need); assert.equal(2, linen.have); assert.equal(2, linen.toBuy)
  end)

  it("plans saved without tasks get them on the next compute", function()
    ns.Plans.add(g.store, 3840, 1, {}, {}, "Main-R", 0)
    assert.equal(4, #ns.Session.compute(args()).steps)
    assert.is_table(g.store.plans[1].steps)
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

  it("chain lists what to buy with prices (the Cheapest Build List)", function()
    local c = ns.Session.chain(args{ recipeID = 3840, quantity = 1, inventory = { [2589] = 1 } })
    local rows = {}
    for _, r in ipairs(c.build.rows) do rows[r.itemID] = r end
    assert.equal(4, rows[2589].quantity); assert.equal(1, rows[2589].have); assert.equal(3, rows[2589].toBuy)
    assert.equal("vendor", rows[2320].source)
    assert.equal(rows[2589].cost + rows[2320].cost, c.build.total)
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
    assert.equal(1, g.store.plans[1].quantity)
    ns.Obs.addCrafted(g.obs, "Main-R", 2963, 2)
    ns.Session.addPlan(g, 3841, 1, {}, {}, "Main-R", 0)
    assert.equal(2, g.obs.crafted["Main-R"][2963])
  end)
end)

