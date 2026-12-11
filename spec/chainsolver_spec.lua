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
