local H = require("spec.helper")

describe("Obs", function()
  local ns
  before_each(function() ns = H.load("Plans", "Obs", "DB", "Tasks") end)

  it("accumulates sent, received and crafted", function()
    local o = ns.Obs.new()
    ns.Obs.commitMail(o, "Main-R", { to = "Alt-R", items = { [2589] = 2 } })
    ns.Obs.commitMail(o, "Main-R", { to = "Alt-R", items = { [2589] = 2, [2320] = 1 } })
    assert.equal(4, o.sent["Main-R"]["Alt-R"][2589]); assert.equal(1, o.sent["Main-R"]["Alt-R"][2320])
    ns.Obs.addReceived(o, "Alt-R", "Main-R", 2589, 3)
    ns.Obs.addReceived(o, "Alt-R", "Main-R", 2589, 1)
    assert.equal(4, o.received["Alt-R"]["Main-R"][2589])
    ns.Obs.addCrafted(o, "Alt-R", 2963, 2)
    assert.equal(2, o.crafted["Alt-R"][2963])
  end)

  it("commitMail(nil) changes nothing", function()
    local o = ns.Obs.new()
    ns.Obs.commitMail(o, "Main-R", nil)
    assert.same(ns.Obs.new(), o)
  end)

  it("onSpell counts recorded recipes only", function()
    local o = ns.Obs.new()
    local recipes = { [2963] = { recipeID = 2963 } }
    assert.is_true(ns.Obs.onSpell(o, recipes, "Main-R", 2963))
    assert.is_true(ns.Obs.onSpell(o, recipes, "Main-R", 2963))
    assert.equal(2, o.crafted["Main-R"][2963])
    assert.is_false(ns.Obs.onSpell(o, recipes, "Main-R", 3100))
    assert.is_nil(o.crafted["Main-R"][3100])
  end)

  it("forTasks exposes counts and stored observations", function()
    local g = ns.DB.ensure({})
    ns.DB.ensureChar(g, "Main-R").counts[2589] = 4
    ns.DB.ensureChar(g, "Alt-R").counts[2996] = 1
    ns.Obs.addSent(g.obs, "Main-R", "Alt-R", 2589, 4)
    local o = ns.Obs.forTasks(g)
    assert.equal(4, o.counts["Main-R"][2589]); assert.equal(1, o.counts["Alt-R"][2996])
    assert.equal(4, o.sent["Main-R"]["Alt-R"][2589])
    assert.equal(g.obs.crafted, o.crafted); assert.equal(g.obs.received, o.received)
  end)

  it("resetIfIdle resets only when no plans remain", function()
    local g = ns.DB.ensure({})
    ns.Obs.addCrafted(g.obs, "Main-R", 1, 1)
    g.overrides["x"] = true
    ns.Plans.add(g.store, 3840, 1, {}, {}, "Main-R", 0)
    assert.is_false(ns.Obs.resetIfIdle(g))
    assert.equal(1, g.obs.crafted["Main-R"][1]); assert.is_true(g.overrides.x)
    ns.Plans.cancel(g.store, 3840)
    assert.is_true(ns.Obs.resetIfIdle(g))
    assert.same(ns.Obs.new(), g.obs); assert.same({}, g.overrides)
  end)

  it("a mail step reads forTasks output", function()
    local g = ns.DB.ensure({})
    local step = { id = "mail:Main-R>Alt-R:2589", kind = "mail", char = "Main-R", from = "Main-R", to = "Alt-R",
                   itemID = 2589, quantity = 4 }
    ns.Obs.commitMail(g.obs, "Main-R", { to = "Alt-R", items = { [2589] = 2 } })
    assert.same({ 2, false }, { ns.Tasks.progress(step, ns.Obs.forTasks(g)) })
    ns.Obs.commitMail(g.obs, "Main-R", { to = "Alt-R", items = { [2589] = 2 } })
    assert.same({ 4, true }, { ns.Tasks.progress(step, ns.Obs.forTasks(g)) })
  end)
end)
