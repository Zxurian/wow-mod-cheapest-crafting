local H = require("spec.helper")
local function two(a, b) return { a, b } end
local F = require("spec.fixtures")

local ns = H.load("RecipeDB", "ChainSolver", "Plans", "Planner", "Tasks")

local function ids(steps)
  local out = {}
  for i, s in ipairs(steps) do out[i] = s.id end
  return out
end

local function find(steps, id)
  for _, s in ipairs(steps) do if s.id == id then return s end end
end

describe("Tasks.generate", function()
  local w, store
  before_each(function()
    w = F.world()
    store = ns.Plans.newStore()
  end)

  local function generate(inventory)
    local planned = ns.Planner.solveAll(store, w.db, w.ctx, w.ps, inventory or {})
    return ns.Tasks.generate(planned, w.ctx)
  end

  it("main crafts everything", function()
    ns.Plans.add(store, 3840, 1, {}, {}, "Main-R", 0)
    local steps = generate()
    assert.same({ "buy:Main-R:2320", "buy:Main-R:2589", "craft:Main-R:2963", "craft:Main-R:3840" }, ids(steps))
    assert.equal(2, find(steps, "craft:Main-R:2963").crafts)
    assert.equal(1, find(steps, "craft:Main-R:3840").crafts)
    assert.equal(4, find(steps, "buy:Main-R:2589").quantity)
    local buy = find(steps, "buy:Main-R:2589")
    assert.equal("buy", buy.kind); assert.equal("Main-R", buy.char); assert.equal(2589, buy.itemID)
    assert.same({1}, buy.plans)
  end)

  it("routes an alt craft through mail and back", function()
    w.db.known[2963] = { ["Alt-R"] = true }
    ns.Plans.add(store, 3840, 1, {}, {}, "Main-R", 0)
    local steps = generate()
    assert.same({ "buy:Main-R:2320", "buy:Main-R:2589", "mail:Main-R>Alt-R:2589", "craft:Alt-R:2963",
                  "mail:Alt-R>Main-R:2996", "craft:Main-R:3840" }, ids(steps))
    local out = find(steps, "mail:Main-R>Alt-R:2589")
    assert.equal(4, out.quantity); assert.equal("Main-R", out.from); assert.equal("Alt-R", out.to)
    assert.equal("Main-R", out.char)
    assert.equal(2, find(steps, "craft:Alt-R:2963").crafts)
    assert.equal(2, find(steps, "mail:Alt-R>Main-R:2996").quantity)
  end)

  it("merges mail across plans", function()
    w.db.known[2963] = { ["Alt-R"] = true }
    ns.Plans.add(store, 3840, 1, {}, {}, "Main-R", 0)
    ns.Plans.add(store, 3841, 1, {}, {}, "Main-R", 0)
    local steps = generate()
    local mail = find(steps, "mail:Main-R>Alt-R:2589")
    assert.equal(8, mail.quantity); assert.same({1, 2}, mail.plans)
    assert.equal(4, find(steps, "craft:Alt-R:2963").crafts)
    assert.is_not_nil(find(steps, "craft:Main-R:3840")); assert.is_not_nil(find(steps, "craft:Main-R:3841"))
  end)

  it("sends inputs to a chosen guildie and awaits the result", function()
    w.ctx.guildies = { ["Bob-R"] = { Tailoring = true } }
    ns.Plans.add(store, 3840, 1, {}, { ["4307/2996"] = "Bob-R" }, "Main-R", 0)
    local steps = generate()
    assert.is_not_nil(find(steps, "mail:Main-R>Bob-R:2589"))
    local await = find(steps, "await:Bob-R>Main-R:2996")
    assert.equal(2, await.quantity); assert.equal("Main-R", await.char)
    for _, s in ipairs(steps) do assert.is_nil(s.id:match("^craft:Bob%-R:")) end
  end)

  it("mails an owned intermediate from where it is to the alt who needs it", function()
    -- Gadget (Main): 2x Widget crafted by Main (1 craft, 1 spare after Gear takes it),
    -- Gear crafted by Alt needs 1 Widget -> the spare Widget is mailed Main -> Alt.
    w.db.known[9006] = { ["Alt-R"] = true }
    ns.Plans.add(store, 9005, 1, {}, {}, "Main-R", 0)
    local steps = generate()
    local m = find(steps, "mail:Main-R>Alt-R:9100")
    assert.is_not_nil(m); assert.equal(1, m.quantity)
    assert.is_not_nil(find(steps, "craft:Alt-R:9006"))
    assert.equal(1, find(steps, "mail:Alt-R>Main-R:9401").quantity)
  end)
end)

describe("Tasks progress", function()
  local buy = { id = "buy:Main-R:2589", kind = "buy", char = "Main-R", itemID = 2589, quantity = 4 }
  local mail = { id = "mail:Main-R>Alt-R:2589", kind = "mail", char = "Main-R", from = "Main-R",
                 to = "Alt-R", itemID = 2589, quantity = 4 }
  local craft = { id = "craft:Alt-R:2963", kind = "craft", char = "Alt-R", recipeID = 2963, itemID = 2996,
                  quantity = 2, crafts = 2 }
  local await = { id = "await:Bob-R>Main-R:2996", kind = "await", char = "Main-R", from = "Bob-R",
                  to = "Main-R", itemID = 2996, quantity = 2 }

  it("buy counts items already sent on", function()
    local obs = { counts = { ["Main-R"] = { [2589] = 0 } },
                  sent = { ["Main-R"] = { ["Alt-R"] = { [2589] = 4 } } } }
    assert.same({4, true}, two(ns.Tasks.progress(buy, obs)))
  end)

  it("buy counts bags", function()
    assert.same({3, false}, two(ns.Tasks.progress(buy, { counts = { ["Main-R"] = { [2589] = 3 } } })))
  end)

  it("mail shows partial progress", function()
    local obs = { sent = { ["Main-R"] = { ["Alt-R"] = { [2589] = 2 } } } }
    assert.same({2, false}, two(ns.Tasks.progress(mail, obs)))
  end)

  it("craft compares crafted count with crafts", function()
    assert.same({2, true}, two(ns.Tasks.progress(craft, { crafted = { ["Alt-R"] = { [2963] = 2 } } })))
    assert.same({0, false}, two(ns.Tasks.progress(craft, {})))
  end)

  it("await ticks on receipt", function()
    local obs = { received = { ["Main-R"] = { ["Bob-R"] = { [2996] = 2 } } } }
    assert.same({2, true}, two(ns.Tasks.progress(await, obs)))
  end)

  it("manual overrides win", function()
    local obs = { sent = { ["Main-R"] = { ["Alt-R"] = { [2589] = 2 } } } }
    assert.is_false(ns.Tasks.isDone(mail, obs, {}))
    assert.is_true(ns.Tasks.isDone(mail, obs, { [mail.id] = true }))
    local full = { sent = { ["Main-R"] = { ["Alt-R"] = { [2589] = 4 } } } }
    assert.is_true(ns.Tasks.isDone(mail, full, nil))
    assert.is_false(ns.Tasks.isDone(mail, full, { [mail.id] = false }))
  end)

  it("pendingFor counts only that character's open steps", function()
    local steps = { buy, mail, craft, await }
    assert.equal(1, ns.Tasks.pendingFor(steps, {}, {}, "Alt-R"))
    assert.equal(3, ns.Tasks.pendingFor(steps, {}, {}, "Main-R"))
    assert.equal(2, ns.Tasks.pendingFor(steps, {}, { [buy.id] = true }, "Main-R"))
  end)

  it("buy stays done after its items are used in the owner's own craft (review fix)", function()
    local w = F.world()
    local store = ns.Plans.newStore()
    ns.Plans.add(store, 3840, 1, {}, {}, "Main-R", 0)
    local steps = ns.Tasks.generate(ns.Planner.solveAll(store, w.db, w.ctx, w.ps, {}), w.ctx)
    local buyLinen = find(steps, "buy:Main-R:2589")
    local obs = { counts = { ["Main-R"] = { [2589] = 0, [2996] = 2, [2320] = 1 } },
                  crafted = { ["Main-R"] = { [2963] = 2 } } }
    assert.same({4, true}, two(ns.Tasks.progress(buyLinen, obs)))
    local half = { counts = { ["Main-R"] = { [2589] = 2 } }, crafted = { ["Main-R"] = { [2963] = 1 } } }
    assert.same({4, true}, two(ns.Tasks.progress(buyLinen, half)))
    local none = { counts = { ["Main-R"] = { [2589] = 1 } }, crafted = { ["Main-R"] = { [2963] = 1 } } }
    assert.same({3, false}, two(ns.Tasks.progress(buyLinen, none)))
  end)
end)

describe("Tasks order and readiness", function()
  local w, store
  before_each(function()
    w = F.world()
    store = ns.Plans.newStore()
  end)

  local function generate(inventory)
    return ns.Tasks.generate(ns.Planner.solveAll(store, w.db, w.ctx, w.ps, inventory or {}), w.ctx)
  end

  it("each step waits on the steps that bring its items", function()
    w.db.known[2963] = { ["Alt-R"] = true }
    ns.Plans.add(store, 3840, 1, {}, {}, "Main-R", 0)
    local steps = generate()
    assert.same({ "buy:Main-R:2589" }, find(steps, "mail:Main-R>Alt-R:2589").after)
    assert.same({ "mail:Main-R>Alt-R:2589" }, find(steps, "craft:Alt-R:2963").after)
    assert.same({ "craft:Alt-R:2963" }, find(steps, "mail:Alt-R>Main-R:2996").after)
    local final = find(steps, "craft:Main-R:3840").after
    table.sort(final)
    assert.same({ "buy:Main-R:2320", "mail:Alt-R>Main-R:2996" }, final)
  end)

  it("mail back comes after the craft that makes it", function()
    w.db.known[2963] = { ["Alt-R"] = true }
    ns.Plans.add(store, 3840, 1, {}, {}, "Main-R", 0)
    local list = ids(generate())
    local craftAt, backAt
    for i, id in ipairs(list) do
      if id == "craft:Alt-R:2963" then craftAt = i end
      if id == "mail:Alt-R>Main-R:2996" then backAt = i end
    end
    assert.is_true(craftAt < backAt)
  end)

  it("ready only once what a step waits on is done", function()
    w.db.known[2963] = { ["Alt-R"] = true }
    ns.Plans.add(store, 3840, 1, {}, {}, "Main-R", 0)
    local steps = generate()
    local byId = ns.Tasks.index(steps)
    local back = find(steps, "mail:Alt-R>Main-R:2996")
    local ready, waiting = ns.Tasks.ready(back, byId, {}, {})
    assert.is_false(ready); assert.equal("craft:Alt-R:2963", waiting[1].id)
    assert.is_true((ns.Tasks.ready(back, byId, { crafted = { ["Alt-R"] = { [2963] = 2 } } }, {})))
    assert.is_true((ns.Tasks.ready(back, byId, {}, { ["craft:Alt-R:2963"] = true })))
  end)

  it("craft progress counts items made (perCraft)", function()
    local step = { id = "craft:A:1", kind = "craft", char = "A", recipeID = 1, quantity = 3, crafts = 2, perCraft = 2 }
    assert.same({ 2, false, 3 }, { ns.Tasks.progress(step, { crafted = { A = { [1] = 1 } } }) })
    assert.same({ 4, true, 3 }, { ns.Tasks.progress(step, { crafted = { A = { [1] = 2 } } }) })
  end)

  it("buy counts bags only; the bank is reported apart", function()
    local buy = { id = "buy:A:5", kind = "buy", char = "A", itemID = 5, quantity = 10 }
    local obs = { counts = { A = { [5] = 4 } }, bank = { A = { [5] = 6 } } }
    assert.same({ 4, false }, two(ns.Tasks.progress(buy, obs)))
    assert.equal(6, ns.Tasks.inBank(buy, obs))
  end)

  it("merge adds up the same step from several plans", function()
    w.db.known[2963] = { ["Alt-R"] = true }
    local a = ns.Plans.add(store, 3840, 1, {}, {}, "Main-R", 0)
    a.steps = generate()
    store.plans = {}
    local b = ns.Plans.add(store, 3841, 1, {}, {}, "Main-R", 0)
    b.steps = generate()
    local merged = ns.Tasks.merge({ a, b })
    local mail = find(merged, "mail:Main-R>Alt-R:2589")
    assert.equal(8, mail.quantity); assert.same({ 1, 2 }, mail.plans)
    assert.equal(4, find(a.steps, "mail:Main-R>Alt-R:2589").quantity)   -- plans untouched
  end)
end)

describe("Tasks columns and latch", function()
  local buy = { id = "buy:Main-R:2589", kind = "buy", char = "Main-R", itemID = 2589, quantity = 4 }

  it("columns: required, bags, bank and the other characters' bags + bank", function()
    local obs = { counts = { ["Main-R"] = { [2589] = 3 }, ["Alt-R"] = { [2589] = 2 }, ["Other-R"] = {} },
                  bank = { ["Main-R"] = { [2589] = 5 }, ["Alt-R"] = { [2589] = 1 } } }
    assert.same({ required = 4, onHand = 3, bank = 5, alts = 3, altsBy = { { char = "Alt-R", bags = 2, bank = 1 } } },
                ns.Tasks.columns(buy, obs))
  end)

  it("columns: a character never seen counts as nothing", function()
    assert.same({ required = 4, onHand = 0, bank = 0, alts = 0, altsBy = {} }, ns.Tasks.columns(buy, {}))
  end)

  it("columns list alts by name, bank-only alts included", function()
    local obs = { counts = { ["Zed-R"] = { [2589] = 1 } }, bank = { ["Bea-R"] = { [2589] = 4 } } }
    local c = ns.Tasks.columns(buy, obs)
    assert.equal(5, c.alts)
    assert.same({ { char = "Bea-R", bags = 0, bank = 4 }, { char = "Zed-R", bags = 1, bank = 0 } }, c.altsBy)
  end)

  it("a met step stays ticked once latched; a manual untick still wins", function()
    local latched = {}
    ns.Tasks.latch({ buy }, { counts = { ["Main-R"] = { [2589] = 4 } } }, {}, latched)
    assert.is_true(latched[buy.id])
    local empty = { counts = { ["Main-R"] = { [2589] = 0 } } }
    assert.is_true(ns.Tasks.isDone(buy, empty, {}, latched))
    assert.is_false(ns.Tasks.isDone(buy, empty, { [buy.id] = false }, latched))
    assert.is_false(ns.Tasks.isDone(buy, empty, {}, {}))
  end)

  it("a manual tick doesn't latch", function()
    local latched = {}
    ns.Tasks.latch({ buy }, {}, { [buy.id] = true }, latched)
    assert.is_nil(latched[buy.id])
  end)

  it("ready and pendingFor honour the latch", function()
    local craft = { id = "craft:Main-R:2963", kind = "craft", char = "Main-R", recipeID = 2963, itemID = 2996,
                    quantity = 2, crafts = 2, after = { buy.id } }
    local byId = ns.Tasks.index({ buy, craft })
    assert.is_true((ns.Tasks.ready(craft, byId, {}, {}, { [buy.id] = true })))
    assert.equal(1, ns.Tasks.pendingFor({ buy, craft }, {}, {}, "Main-R", { [buy.id] = true }))
  end)
end)

describe("Tasks shortages", function()
  local buyBolts = { id = "buy:Main-R:2996", kind = "buy", char = "Main-R", itemID = 2996, quantity = 10 }
  local capes = { id = "craft:Main-R:3840", kind = "craft", char = "Main-R", recipeID = 3840, itemID = 4307,
                  quantity = 5, crafts = 5, perCraft = 1, inputs = { [2996] = 2 }, after = { buyBolts.id } }
  local byId = ns.Tasks.index({ buyBolts, capes })
  local function obs(crafted, bolts)
    return { counts = { ["Main-R"] = { [2996] = bolts } }, crafted = { ["Main-R"] = { [3840] = crafted } } }
  end

  it("generate records each craft's inputs per craft", function()
    local w = F.world()
    local store = ns.Plans.newStore()
    ns.Plans.add(store, 3840, 1, {}, {}, "Main-R", 0)
    local steps = ns.Tasks.generate(ns.Planner.solveAll(store, w.db, w.ctx, w.ps, {}), w.ctx)
    assert.same({ [2996] = 2, [2320] = 1 }, find(steps, "craft:Main-R:3840").inputs)
    assert.same({ [2589] = 2 }, find(steps, "craft:Main-R:2963").inputs)
  end)

  it("warns when bags hold less than the remaining crafts need", function()
    local latched = { [buyBolts.id] = true }
    local out = ns.Tasks.shortages({ buyBolts, capes }, byId, obs(3, 2), {}, latched, { [capes.id] = true })
    assert.equal(1, #out)
    assert.equal(capes, out[1].step)
    assert.same({ 2996, 2, 2, 4 }, { out[1].itemID, out[1].remaining, out[1].have, out[1].need })
  end)

  it("no warning when the bags hold enough", function()
    assert.same({}, ns.Tasks.shortages({ buyBolts, capes }, byId, obs(3, 4), {}, { [buyBolts.id] = true },
                                       { [capes.id] = true }))
  end)

  it("no warning before the materials were gathered", function()
    assert.same({}, ns.Tasks.shortages({ buyBolts, capes }, byId, obs(0, 2), {}, {}, { [capes.id] = true }))
  end)

  it("no warning once every craft is made", function()
    assert.same({}, ns.Tasks.shortages({ buyBolts, capes }, byId, obs(5, 0), {}, { [buyBolts.id] = true },
                                       { [capes.id] = true }))
  end)

  it("no warning for steps saved without inputs", function()
    local old = { id = "craft:Main-R:3840", kind = "craft", char = "Main-R", recipeID = 3840, itemID = 4307,
                  quantity = 5, crafts = 5, after = {} }
    assert.same({}, ns.Tasks.shortages({ old }, ns.Tasks.index({ old }), obs(3, 0), {}, {}, { [old.id] = true }))
  end)

  it("no warning until the crafter's bags have held everything once (mail not taken yet, bank)", function()
    local latched = { [buyBolts.id] = true }
    assert.same({}, ns.Tasks.shortages({ buyBolts, capes }, byId, obs(3, 0), {}, latched, {}))
  end)

  it("stock marks an open craft once its bags hold what the remaining crafts need", function()
    local stocked = {}
    ns.Tasks.stock({ buyBolts, capes }, obs(3, 3), {}, {}, stocked)
    assert.is_nil(stocked[capes.id])                       -- 2 left need 4
    ns.Tasks.stock({ buyBolts, capes }, obs(3, 4), {}, {}, stocked)
    assert.is_true(stocked[capes.id])
    local done = {}
    ns.Tasks.stock({ buyBolts, capes }, obs(5, 9), {}, {}, done)
    assert.is_nil(done[capes.id])                          -- every craft made
  end)
end)
