local H = require("spec.helper")
local ns = H.load("Plans")

describe("Plans", function()
  local store
  before_each(function() store = ns.Plans.newStore() end)

  it("starts empty", function()
    assert.same({ nextOrder = 1, plans = {} }, store)
  end)

  it("adds a new plan", function()
    local p = ns.Plans.add(store, 3840, 2, { a = "buy" }, { b = "Alt-R" }, "Main-R", 50)
    assert.same({ recipeID = 3840, quantity = 2, choices = { a = "buy" }, crafterChoices = { b = "Alt-R" },
                  order = 1, createdAt = 50, owner = "Main-R" }, p)
    assert.equal(p, store.plans[3840]); assert.equal(2, store.nextOrder)
  end)

  it("adding the same recipe again sums quantity and takes the newest choices", function()
    ns.Plans.add(store, 3840, 2, { a = "buy" }, {}, "Main-R", 50)
    ns.Plans.add(store, 3841, 1, {}, {}, "Main-R", 60)
    local p = ns.Plans.add(store, 3840, 3, { a = "craft" }, { b = "Bob-R" }, "Alt-R", 70)
    assert.equal(5, p.quantity)
    assert.same({ a = "craft" }, p.choices); assert.same({ b = "Bob-R" }, p.crafterChoices)
    assert.equal(1, p.order); assert.equal(50, p.createdAt); assert.equal("Main-R", p.owner)
    assert.equal(2, #ns.Plans.ordered(store))
  end)

  it("defaults missing choice tables to empty", function()
    local p = ns.Plans.add(store, 3840, 1, nil, nil, "Main-R", 0)
    assert.same({}, p.choices); assert.same({}, p.crafterChoices)
  end)

  it("cancels a plan", function()
    ns.Plans.add(store, 3840, 1, {}, {}, "Main-R", 0)
    assert.is_true(ns.Plans.cancel(store, 3840)); assert.is_nil(store.plans[3840])
    assert.is_false(ns.Plans.cancel(store, 3840))
  end)

  it("orders plans by creation", function()
    ns.Plans.add(store, 9001, 1, {}, {}, "Main-R", 0)
    ns.Plans.add(store, 3840, 1, {}, {}, "Main-R", 0)
    ns.Plans.add(store, 3841, 1, {}, {}, "Main-R", 0)
    ns.Plans.cancel(store, 3840)
    ns.Plans.add(store, 3840, 1, {}, {}, "Main-R", 0)
    local ids = {}
    for _, p in ipairs(ns.Plans.ordered(store)) do ids[#ids + 1] = p.recipeID end
    assert.same({9001, 3841, 3840}, ids)
  end)
end)
