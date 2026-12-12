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
    assert.same({ id = 1, recipeID = 3840, quantity = 2, choices = { a = "buy" }, crafterChoices = { b = "Alt-R" },
                  order = 1, createdAt = 50, owner = "Main-R" }, p)
    assert.equal(p, store.plans[1]); assert.equal(2, store.nextOrder)
  end)

  it("adding the same recipe again makes a second plan (each keeps its own tasks)", function()
    local a = ns.Plans.add(store, 3840, 2, {}, {}, "Main-R", 50)
    local b = ns.Plans.add(store, 3840, 3, {}, {}, "Main-R", 70)
    assert.are_not.equal(a.id, b.id)
    assert.equal(2, #ns.Plans.ordered(store)); assert.same({ 3840 }, ns.Plans.recipeIDs(store))
  end)

  it("defaults missing choice tables to empty", function()
    local p = ns.Plans.add(store, 3840, 1, nil, nil, "Main-R", 0)
    assert.same({}, p.choices); assert.same({}, p.crafterChoices)
  end)

  it("cancels a plan by id", function()
    local p = ns.Plans.add(store, 3840, 1, {}, {}, "Main-R", 0)
    assert.is_true(ns.Plans.cancel(store, p.id)); assert.is_nil(store.plans[p.id])
    assert.is_false(ns.Plans.cancel(store, p.id))
  end)

  it("orders plans by creation", function()
    ns.Plans.add(store, 9001, 1, {}, {}, "Main-R", 0)
    local b = ns.Plans.add(store, 3840, 1, {}, {}, "Main-R", 0)
    ns.Plans.add(store, 3841, 1, {}, {}, "Main-R", 0)
    ns.Plans.cancel(store, b.id)
    ns.Plans.add(store, 3840, 1, {}, {}, "Main-R", 0)
    local ids = {}
    for _, p in ipairs(ns.Plans.ordered(store)) do ids[#ids + 1] = p.recipeID end
    assert.same({9001, 3841, 3840}, ids)
  end)

  it("migrates plans keyed by recipe ID", function()
    store = { nextOrder = 3, plans = { [3840] = { recipeID = 3840, quantity = 1, order = 2 },
                                       [9001] = { recipeID = 9001, quantity = 1, order = 1 } } }
    assert.is_true(ns.Plans.migrate(store))
    assert.equal(3840, store.plans[2].recipeID); assert.equal(2, store.plans[2].id)
    assert.equal(9001, store.plans[1].recipeID); assert.is_nil(store.plans[3840])
    assert.is_false(ns.Plans.migrate(store))
  end)
end)

describe("Plans.summary", function()
  local H2 = require("spec.helper")
  local ns2 = H2.load("Plans")
  it("adds up plans of the same recipe and owner, in the order first added", function()
    local store = ns2.Plans.newStore()
    ns2.Plans.add(store, 3840, 2, {}, {}, "Main-R", 0)
    ns2.Plans.add(store, 9001, 1, {}, {}, "Main-R", 0)
    ns2.Plans.add(store, 3840, 3, {}, {}, "Main-R", 0)
    assert.same({ { recipeID = 3840, owner = "Main-R", quantity = 5, ids = { 1, 3 } },
                  { recipeID = 9001, owner = "Main-R", quantity = 1, ids = { 2 } } }, ns2.Plans.summary(store))
  end)
end)
