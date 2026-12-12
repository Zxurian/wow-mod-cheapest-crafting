local H = require("spec.helper")
local F = require("spec.fixtures")

local ns = H.load("Listings", "PriceService", "RecipeDB", "ChainSolver", "ChainView")

local function names(id) return ({ [4307] = "Heavy Linen Gloves", [2996] = "Bolt of Linen Cloth",
                                   [2589] = "Linen Cloth", [2320] = "Coarse Thread" })[id] end

describe("ChainView.rows", function()
  local w
  before_each(function() w = F.world() end)

  local function solve(recipeID, inventory)
    return ns.ChainSolver.solve{ recipeID = recipeID, quantity = 1, db = w.db, ctx = w.ctx, prices = w.ps,
                                 inventory = inventory }
  end

  local function paths(rows)
    local out = {}
    for i, r in ipairs(rows) do out[i] = r.path end
    return out
  end

  local function row(rows, path)
    for _, r in ipairs(rows) do if r.path == path then return r end end
  end

  it("lines under a bought root are not needed", function()
    w.scrapes[4307] = { scannedAt = 0, listings = { { unitPrice = 40, quantity = 1000 } } }
    local rows = ns.ChainView.rows(solve(3840), {}, names)
    assert.is_true(#rows > 1)
    for i = 2, #rows do assert.is_true(rows[i].unneeded, rows[i].path) end
  end)

  it("walks the gloves tree depth-first with craft lines expanded", function()
    local rows = ns.ChainView.rows(solve(3840), {}, names)
    assert.same({ "4307", "4307/2996", "4307/2996/2589", "4307/2320" }, paths(rows))
    local root, bolt, linen, thread = rows[1], rows[2], rows[3], rows[4]
    assert.equal("Heavy Linen Gloves", root.name); assert.equal(0, root.indent)
    assert.is_true(root.expandable); assert.is_true(root.expanded); assert.equal("craft", root.cheaper)
    assert.is_true(bolt.expandable); assert.is_true(bolt.expanded); assert.equal("craft", bolt.cheaper)
    assert.equal(1, bolt.indent); assert.equal(2, linen.indent)
    assert.is_false(linen.expandable); assert.equal("buy", linen.cheaper); assert.equal("buy", thread.cheaper)
    assert.equal(bolt.node.path, bolt.actual.path); assert.equal(2, bolt.actual.crafts)
    assert.is_nil(root.marker)
  end)

  it("collapsing a line hides its children", function()
    local rows = ns.ChainView.rows(solve(3840), { ["4307/2996"] = false }, names)
    assert.same({ "4307", "4307/2996", "4307/2320" }, paths(rows))
    assert.is_false(rows[2].expanded)
  end)

  it("buy lines start collapsed and can be expanded", function()
    w.scrapes[2996] = { scannedAt = 0, listings = { { unitPrice = 15, quantity = 1000 } } }
    local r = solve(3840)
    assert.same({ "4307", "4307/2996", "4307/2320" }, paths(ns.ChainView.rows(r, {}, names)))
    assert.same({ "4307", "4307/2996", "4307/2996/2589", "4307/2320" },
                paths(ns.ChainView.rows(r, { ["4307/2996"] = true }, names)))
  end)

  it("uses a placeholder name for uncached items", function()
    local rows = ns.ChainView.rows(solve(3840), {}, function() return nil end)
    assert.equal("Item #2589", rows[3].name)
  end)

  it("actual is nil under an owned parent", function()
    local rows = ns.ChainView.rows(solve(3840, { [2996] = 2 }), {}, names)
    assert.equal(0, rows[2].actual.crafts)
    assert.is_nil(rows[3].actual)
  end)

  it("lines under a bought line are unneeded, not owned", function()
    local rows = ns.ChainView.rows(solve(3840), { ["4307/2996"] = true }, names)
    assert.is_falsy(row(rows, "4307/2996/2589").unneeded)
    local bought = ns.ChainSolver.solve{ recipeID = 3840, quantity = 1, db = w.db, ctx = w.ctx, prices = w.ps,
                                         choices = { ["4307/2996"] = "buy" } }
    rows = ns.ChainView.rows(bought, { ["4307/2996"] = true }, names)
    local linen = row(rows, "4307/2996/2589")
    assert.is_true(linen.unneeded); assert.is_nil(linen.actual)
    assert.is_false(row(rows, "4307/2996").unneeded)
  end)

  it("marks loops", function()
    local rows = ns.ChainView.rows(solve(9002), { ["9200/9201"] = true }, names)
    assert.equal("loop", row(rows, "9200/9201/9200").marker)
    assert.equal("noprice", row(rows, "9200/9201").marker)
  end)

  it("marks lines a guildie could craft", function()
    w.db.known[2963] = nil
    w.ctx.guildies = { ["Bob-R"] = { Tailoring = true } }
    local rows = ns.ChainView.rows(solve(3840), {}, names)
    assert.equal("guildie", row(rows, "4307/2996").marker)
    local r2 = ns.ChainSolver.solve{ recipeID = 3840, quantity = 1, db = w.db, ctx = w.ctx, prices = w.ps,
                                     crafterChoices = { ["4307/2996"] = "Bob-R" } }
    assert.is_nil(row(ns.ChainView.rows(r2, {}, names), "4307/2996").marker)
  end)

  it("cheaper uses the known cost when only one is known", function()
    local rows = ns.ChainView.rows(solve(9001), {}, names)
    assert.equal("craft", rows[1].cheaper)  -- no AH price for the widget
  end)
end)

describe("ChainView helpers", function()
  it("summary sorts raw materials by itemID", function()
    assert.same({ { itemID = 2320, quantity = 1 }, { itemID = 2589, quantity = 4 } },
                ns.ChainView.summary({ raw = { [2589] = 4, [2320] = 1 } }))
  end)

  it("toggleChoice flips the line's choice", function()
    local choices = {}
    ns.ChainView.toggleChoice(choices, { path = "4307/2996", node = { choice = "craft" } })
    assert.equal("buy", choices["4307/2996"])
    ns.ChainView.toggleChoice(choices, { path = "4307/2996", node = { choice = "buy" } })
    assert.equal("craft", choices["4307/2996"])
  end)

  it("nextCrafter cycles and then returns to the default", function()
    local c = { "Alt-R", "Bob-R" }
    assert.equal("Alt-R", ns.ChainView.nextCrafter(c, nil))
    assert.equal("Bob-R", ns.ChainView.nextCrafter(c, "Alt-R"))
    assert.is_nil(ns.ChainView.nextCrafter(c, "Bob-R"))
    assert.equal("Alt-R", ns.ChainView.nextCrafter(c, "Gone-R"))
    assert.is_nil(ns.ChainView.nextCrafter({}, nil))
  end)

  it("nextCrafter's first click moves past the crafter already shown", function()
    local c = { "Main-R", "Alt-R" }
    assert.equal("Alt-R", ns.ChainView.nextCrafter(c, nil, "Main-R"))
    assert.is_nil(ns.ChainView.nextCrafter(c, "Alt-R", "Main-R"))
    assert.is_nil(ns.ChainView.nextCrafter({ "Main-R" }, nil, "Main-R"))
    assert.equal("Main-R", ns.ChainView.nextCrafter(c, nil, nil))
  end)
end)
