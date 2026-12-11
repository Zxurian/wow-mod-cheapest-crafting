local H = require("spec.helper")
local F = require("spec.fixtures")

local ns = H.load("RecipeDB", "ChainSolver", "Plans", "Planner")

local function child(node, itemID)
  for _, c in ipairs(node.children or {}) do
    if c.itemID == itemID then return c end
  end
  error("no child " .. tostring(itemID))
end

local function byRecipe(planned, recipeID)
  for _, s in ipairs(planned.solved) do
    if s.plan.recipeID == recipeID then return s.result end
  end
end

describe("Planner.solveAll", function()
  local w, store
  before_each(function()
    w = F.world()
    store = ns.Plans.newStore()
  end)

  it("allocates owned intermediates in plan order", function()
    ns.Plans.add(store, 3840, 1, {}, {}, "Main-R", 0)
    ns.Plans.add(store, 3841, 1, {}, {}, "Main-R", 0)
    local planned = ns.Planner.solveAll(store, w.db, w.ctx, w.ps, { [2996] = 2 })
    assert.equal(3840, planned.solved[1].plan.recipeID)
    local a = child(byRecipe(planned, 3840).actual, 2996)
    local b = child(byRecipe(planned, 3841).actual, 2996)
    assert.equal(2, a.owned); assert.equal(0, a.crafts)
    assert.equal(0, b.owned); assert.equal(2, b.crafts)
    assert.equal(4, planned.raw[2589]); assert.equal(1, planned.raw[2320])
  end)

  it("swapping the orders swaps which plan uses the owned bolts", function()
    ns.Plans.add(store, 3841, 1, {}, {}, "Main-R", 0)
    ns.Plans.add(store, 3840, 1, {}, {}, "Main-R", 0)
    local planned = ns.Planner.solveAll(store, w.db, w.ctx, w.ps, { [2996] = 2 })
    assert.equal(3841, planned.solved[1].plan.recipeID)
    assert.equal(2, child(byRecipe(planned, 3841).actual, 2996).owned)
    assert.equal(0, child(byRecipe(planned, 3840).actual, 2996).owned)
    assert.equal(2, child(byRecipe(planned, 3840).actual, 2996).crafts)
  end)

  it("solves each plan as its owner", function()
    w.db.known[3841]["Alt-R"] = true
    ns.Plans.add(store, 3841, 1, {}, {}, "Alt-R", 0)
    local planned = ns.Planner.solveAll(store, w.db, w.ctx, w.ps, {})
    assert.equal("Alt-R", planned.solved[1].result.actual.crafter)
    assert.equal("Main-R", w.ctx.current)
  end)

  it("shares craft leftovers between plans", function()
    -- Widget x1 makes 3 (2 spare); Gear then uses one spare Widget instead of crafting
    ns.Plans.add(store, 9001, 1, {}, {}, "Main-R", 0)
    ns.Plans.add(store, 9006, 1, {}, {}, "Main-R", 0)
    local planned = ns.Planner.solveAll(store, w.db, w.ctx, w.ps, {})
    assert.equal(1, planned.raw[2589]); assert.equal(1, planned.leftovers[9100])
    assert.equal(0, child(byRecipe(planned, 9006).actual, 9100).crafts)
  end)

  it("passes each plan's choices to the solver", function()
    ns.Plans.add(store, 3840, 2, { ["4307/2996"] = "buy" }, {}, "Main-R", 0)
    local planned = ns.Planner.solveAll(store, w.db, w.ctx, w.ps, {})
    assert.equal(4, planned.raw[2996]); assert.is_nil(planned.raw[2589])
  end)

  it("does not mutate the caller's inventory", function()
    ns.Plans.add(store, 3840, 1, {}, {}, "Main-R", 0)
    local inv = { [2996] = 2 }
    ns.Planner.solveAll(store, w.db, w.ctx, w.ps, inv)
    assert.equal(2, inv[2996])
  end)
end)
