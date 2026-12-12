local H = require("spec.helper")
local F = require("spec.fixtures")

local ns = H.load("RecipeDB", "ChainSolver")
local w

local function solve(args)
  args.db = args.db or w.db
  args.ctx = args.ctx or w.ctx
  args.prices = args.prices or w.ps
  return ns.ChainSolver.solve(args)
end

local function child(node, itemID)
  for _, c in ipairs(node.children or {}) do
    if c.itemID == itemID then return c end
  end
  error("no child " .. tostring(itemID) .. " under " .. tostring(node.itemID))
end

describe("ChainSolver market pass", function()
  before_each(function() w = F.world() end)

  it("buys the product when that is cheaper", function()
    w.scrapes[4307] = { scannedAt = 0, listings = { { unitPrice = 40, quantity = 1000 } } }
    local r = solve{ recipeID = 3840, quantity = 2 }
    assert.equal("buy", r.market.choice); assert.equal("buy", r.market.defaultChoice)
    assert.equal(100, r.market.craftCost); assert.equal(80, r.market.cost)
    assert.equal(2, r.raw[4307]); assert.is_nil(r.raw[2589]); assert.is_nil(r.raw[2320])
    assert.equal("buy", r.actual.choice)
    assert.equal(100, r.full.craftCost); assert.equal(2, r.full.crafts)
  end)

  it("honours a craft choice at the root", function()
    w.scrapes[4307] = { scannedAt = 0, listings = { { unitPrice = 40, quantity = 1000 } } }
    local r = solve{ recipeID = 3840, quantity = 1, choices = { ["4307"] = "craft" } }
    assert.equal("craft", r.market.choice); assert.equal("buy", r.market.defaultChoice)
    assert.is_nil(r.raw[4307]); assert.equal(4, r.raw[2589])
  end)

  it("prices the linen gloves chain", function()
    local r = solve{ recipeID = 3840, quantity = 1 }
    local bolt = child(r.market, 2996)
    assert.equal("craft", bolt.choice); assert.equal(60, bolt.buyCost); assert.equal(40, bolt.craftCost)
    assert.equal(50, r.market.craftCost)
  end)

  it("builds paths and depths from the root product", function()
    local r = solve{ recipeID = 3840, quantity = 1 }
    assert.equal("4307", r.market.path); assert.equal(0, r.market.depth)
    local linen = child(child(r.market, 2996), 2589)
    assert.equal("4307/2996/2589", linen.path); assert.equal(2, linen.depth)
  end)

  it("roots always craft with the current character", function()
    local r = solve{ recipeID = 3840, quantity = 1 }
    assert.equal("craft", r.market.choice); assert.equal("Main-R", r.market.crafter)
    assert.equal(3840, r.market.recipeID)
  end)

  it("rounds up to whole crafts and reports leftover", function()
    local r = solve{ recipeID = 9001, quantity = 10 }
    assert.equal(4, r.market.crafts); assert.equal(2, r.market.leftover)
    assert.equal(4, child(r.market, 2589).needed)
  end)

  it("clamps quantity", function()
    for _, q in ipairs({0, -3, 0.4}) do assert.equal(1, solve{ recipeID = 3840, quantity = q }.market.needed) end
    assert.equal(2, solve{ recipeID = 3840, quantity = 2.7 }.market.needed)
  end)

  it("honours a user choice over the default", function()
    local r = solve{ recipeID = 3840, quantity = 1, choices = { ["4307/2996"] = "buy" } }
    local bolt = child(r.market, 2996)
    assert.equal("buy", bolt.choice); assert.equal("craft", bolt.defaultChoice); assert.equal(70, r.market.craftCost)
  end)

  it("picks the cheapest item for a multi-item slot", function()
    local r = solve{ recipeID = 9004, quantity = 1 }
    assert.equal(9300, r.market.children[1].itemID); assert.equal(15, r.market.craftCost)
  end)

  it("picks the cheapest craftable producer recipe", function()
    -- second bolt recipe: 1x Wool -> 1 bolt (5c) beats 2x Linen (20c)
    w.db.recipes[9998] = { recipeID = 9998, name = "Cheap Bolt", profession = "Tailoring",
      output = { itemID = 2996, min = 1, max = 1 }, slots = { { quantity = 1, items = {9300} } } }
    w.db.known[9998] = { ["Main-R"] = true }
    local bolt = child(solve{ recipeID = 3840, quantity = 1 }.market, 2996)
    assert.equal(9998, bolt.recipeID); assert.equal(10, bolt.craftCost)
  end)

  it("does not default to craft when nobody owned knows the recipe", function()
    w.db.known[2963] = {}
    local bolt = child(solve{ recipeID = 3840, quantity = 1 }.market, 2996)
    assert.equal("buy", bolt.choice); assert.is_nil(bolt.crafter)
  end)

  it("flags a line with no buy and no craft price", function()
    w.scrapes[2589] = nil; w.scrapes[2996] = nil
    local bolt = child(solve{ recipeID = 3840, quantity = 1 }.market, 2996)
    assert.equal("buy", bolt.choice); assert.equal("noprice", bolt.flag)
  end)
end)

local function deepestNode(node)
  local best = node
  for _, c in ipairs(node.children or {}) do
    local d = deepestNode(c)
    if d.depth > best.depth then best = d end
  end
  return best
end

describe("ChainSolver loops, depth, inventory, crafters", function()
  before_each(function() w = F.world() end)

  it("marks a loop and treats it as buy-only", function()
    local r = solve{ recipeID = 9002, quantity = 1 }
    local b = child(r.market, 9201); local a = child(b, 9200)
    assert.equal("loop", a.flag); assert.equal("buy", a.choice); assert.same({}, a.children)
  end)

  it("stops at maxDepth", function()
    -- item 10000+i is made from 1x item 10000+i+1 by recipe 20000+i, i = 0..13
    for i = 0, 13 do
      w.db.recipes[20000 + i] = { recipeID = 20000 + i, name = "Deep " .. i, profession = "Alchemy",
        output = { itemID = 10000 + i, min = 1, max = 1 },
        slots = { { quantity = 1, items = { 10000 + i + 1 } } } }
      w.db.known[20000 + i] = { ["Main-R"] = true }
    end
    local chainTop = 20000
    local deepest = deepestNode(solve{ recipeID = chainTop, quantity = 1 }.market)
    assert.equal(12, deepest.depth); assert.equal("depth", deepest.flag)
    assert.equal("buy", deepest.choice); assert.same({}, deepest.children)
  end)

  it("nil buy price is never treated as free", function()
    w.scrapes[2589] = nil
    local r = solve{ recipeID = 3840, quantity = 1 }
    assert.equal("buy", child(r.market, 2996).choice); assert.equal(70, r.market.craftCost)
    w.scrapes[2996] = nil
    assert.is_nil(solve{ recipeID = 3840, quantity = 1 }.market.craftCost)
  end)

  it("uses owned intermediates in the actual pass only", function()
    local r = solve{ recipeID = 3840, quantity = 1, inventory = { [2996] = 1 } }
    assert.equal(2, child(r.market, 2996).crafts)
    local bolt = child(r.actual, 2996)
    assert.equal(1, bolt.owned); assert.equal(1, bolt.crafts); assert.equal(2, r.raw[2589])
    assert.equal(0, r.remaining[2996] or 0)
  end)

  it("never applies inventory at the root", function()
    local r = solve{ recipeID = 3840, quantity = 1, inventory = { [4307] = 5 } }
    assert.equal(0, r.actual.owned); assert.equal(1, r.actual.crafts)
    assert.equal(5, r.remaining[4307])
  end)

  it("fully owned intermediate needs no children", function()
    local r = solve{ recipeID = 3840, quantity = 1, inventory = { [2996] = 5 } }
    local bolt = child(r.actual, 2996)
    assert.equal(2, bolt.owned); assert.equal(0, bolt.crafts); assert.same({}, bolt.children)
    assert.is_nil(r.raw[2589]); assert.equal(3, r.remaining[2996])
  end)

  it("does not mutate the caller's inventory", function()
    local inv = { [2996] = 1 }
    solve{ recipeID = 3840, quantity = 1, inventory = inv }
    assert.equal(1, inv[2996])
  end)

  it("leaves raw leaves un-deducted for the shopping list", function()
    local r = solve{ recipeID = 3840, quantity = 1, inventory = { [2589] = 3 } }
    assert.equal(4, r.raw[2589]); assert.equal(3, r.remaining[2589])
  end)

  it("reuses leftovers within a chain", function()
    -- 9005: slot 1 needs 2x Widget -> 1 craft makes 3, 1 left over;
    -- slot 2 Gear needs 1x Widget -> taken from that leftover, no second Widget craft
    local r = solve{ recipeID = 9005, quantity = 1 }
    assert.equal(1, r.raw[2589]); assert.equal(0, r.leftovers[9100] or 0)
    assert.equal(0, child(child(r.actual, 9401), 9100).crafts)
  end)

  it("reports unused craft surplus as leftovers", function()
    local r = solve{ recipeID = 9001, quantity = 10 }
    assert.equal(2, r.leftovers[9100])
    local g = solve{ recipeID = 9006, quantity = 1 }
    assert.equal(2, g.leftovers[9100])
  end)

  it("buys a bought intermediate as a raw item", function()
    local r = solve{ recipeID = 3840, quantity = 1, choices = { ["4307/2996"] = "buy" } }
    assert.equal(2, r.raw[2996]); assert.is_nil(r.raw[2589])
  end)

  it("routes crafting to an alt that knows the recipe", function()
    w.db.known[2963] = { ["Alt-R"] = true }
    assert.equal("Alt-R", child(solve{ recipeID = 3840, quantity = 1 }.actual, 2996).crafter)
  end)

  it("uses a guildie only when chosen", function()
    w.db.known[2963] = {}; w.ctx.guildies = { ["Bob-R"] = { Tailoring = true } }
    local auto = child(solve{ recipeID = 3840, quantity = 1 }.actual, 2996)
    assert.equal("buy", auto.choice); assert.same({"Bob-R"}, auto.guildies)
    local chosen = child(solve{ recipeID = 3840, quantity = 1, crafterChoices = { ["4307/2996"] = "Bob-R" } }.actual, 2996)
    assert.equal("Bob-R", chosen.crafter); assert.equal("craft", chosen.choice)
  end)

  it("threads a produced tally through args and result", function()
    local produced = { [9100] = 1 }
    local r = solve{ recipeID = 9001, quantity = 1, produced = produced }
    assert.equal(r.produced, produced); assert.equal(3, r.produced[9100])
  end)

  it("prices bulk AH buys across the listings, not at the cheapest one (review fix)", function()
    w.scrapes[2589] = { scannedAt = 0, listings = { { unitPrice = 1, quantity = 1 },
                                                    { unitPrice = 100, quantity = 999 } } }
    local r = solve{ recipeID = 3840, quantity = 10 }
    local bolt = child(r.market, 2996)
    assert.equal(3901, child(bolt, 2589).buyCost)
    assert.equal("buy", bolt.choice)
    assert.equal(700, r.market.craftCost)
  end)

  it("gives a leftover-aware full chain without inventory (review fix)", function()
    local r = solve{ recipeID = 9005, quantity = 1, inventory = { [2589] = 50, [9100] = 9 } }
    assert.equal(20, r.market.craftCost)
    assert.equal(10, r.full.craftCost)
    assert.equal(0, child(r.full, 9100).owned); assert.equal(1, child(r.full, 9100).crafts)
    assert.equal(1, child(child(r.full, 9401), 9100).owned)  -- from the chain's own leftover
    assert.is_nil(r.raw[2589]); assert.equal(6, r.remaining[9100])
  end)
end)
