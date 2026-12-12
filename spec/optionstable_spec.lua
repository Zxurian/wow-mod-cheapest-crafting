local H = require("spec.helper")
local F = require("spec.fixtures")

describe("OptionsTable.build", function()
  local ns, g, profile, changes, shown

  before_each(function()
    ns = H.load("Plans", "Obs", "DB", "Capture", "PriceSources", "OptionsTable")
    local w = F.world()
    g = ns.DB.ensure({ recipes = w.db.recipes, known = w.db.known, chars = w.db.chars })
    g.includedProfessions.Tailoring = true
    profile = { priceSource = "auto", priceGuardPct = 5, showChangelog = true, minimap = { angle = 225, hide = false } }
    changes, shown = 0, 0
  end)

  local function build(env)
    return ns.OptionsTable.build(g, profile, {
      env = env or { TSM_API = { GetCustomPriceValue = function() end } }, realm = "R",
      showChangelog = function() shown = shown + 1 end, onChange = function() changes = changes + 1 end })
  end

  it("has one toggle per crafting profession, ordered by name", function()
    local t = build().args.professions.args
    assert.equal("toggle", t.Tailoring.type)
    assert.equal("Characters: Alt-R, Main-R", t.Tailoring.desc)
    assert.truthy(t.Tailoring.name:find("|cff888888", 1, true))
    assert.truthy(t.Tailoring.name:find("Alt-R, Main-R", 1, true))
    assert.equal("No characters yet", t.Cooking.desc); assert.equal("Cooking", t.Cooking.name)
    assert.is_nil(t.Herbalism); assert.equal("toggle", t.Mining.type)
    assert.is_true(t.Alchemy.order < t.Tailoring.order)
  end)

  it("profession toggles read and write includedProfessions", function()
    local t = build().args.professions.args.Tailoring
    assert.is_true(t.get({}))
    t.set({}, false)
    assert.is_false(g.includedProfessions.Tailoring); assert.equal(1, changes)
    assert.is_false(build().args.professions.args.Cooking.get({}))
  end)

  it("price source lists auto and the detected sources", function()
    local o = build().args.priceSource
    assert.equal("select", o.type)
    assert.truthy(o.values.auto); assert.truthy(o.values.TSM); assert.truthy(o.values.Builtin)
    assert.is_nil(o.values.Auctionator)
    assert.equal("auto", o.get({}))
    o.set({}, "Builtin"); assert.equal("Builtin", profile.priceSource)
  end)

  it("price guard is a 0-100 range", function()
    local o = build().args.priceGuardPct
    assert.equal("range", o.type); assert.equal(0, o.min); assert.equal(100, o.max); assert.equal(1, o.step)
    assert.equal(5, o.get({}))
    assert.equal("Stop and ask before buying when the live price is more than this % above the scraped (or known vendor) price.", o.desc)
    o.set({}, 35); assert.equal(35, profile.priceGuardPct)
  end)

  it("changelog options", function()
    local a = build().args
    assert.is_true(a.showChangelog.get({}))
    a.showChangelog.set({}, false); assert.is_false(profile.showChangelog)
    a.changelog.func({}); assert.equal(1, shown)
  end)

  it("minimap button can be hidden", function()
    local o = build().args.minimapHide
    assert.is_false(o.get({}))
    o.set({}, true); assert.is_true(profile.minimap.hide); assert.equal(1, changes)
  end)

  it("adds, edits and removes non-owned crafters", function()
    local a = build().args.guildies.args
    a.add.set({}, "Bob")
    assert.same({}, g.guildies["Bob-R"])
    a.add.set({}, "  ")
    local gb = build().args.guildies.args["Bob-R"]
    assert.is_table(gb)
    gb.args.profs.set({}, "Tailoring", true)
    assert.is_true(g.guildies["Bob-R"].Tailoring); assert.is_true(gb.args.profs.get({}, "Tailoring"))
    assert.is_true(gb.args.profs.values.Alchemy ~= nil)
    gb.args.remove.func({})
    assert.is_nil(g.guildies["Bob-R"])
  end)

  it("asks for First Last crafters on regional-name clients", function()
    local t = ns.OptionsTable.build(g, profile, { env = {}, realm = "R", regional = true,
                                                  showChangelog = function() end })
    assert.truthy(t.args.guildies.args.add.name:find("First Last", 1, true))
    t.args.guildies.args.add.set({}, " deyuz  doomcaller ")
    assert.is_table(g.guildies["deyuz doomcaller"])
  end)
end)


describe("OptionsTable window position", function()
  local H2 = require("spec.helper")
  local ns2 = H2.load("Plans", "Obs", "PriceSources", "Capture", "DB", "OptionsTable")
  it("resets the window to sit beside the profession window", function()
    local profile = { window = { attached = false, point = "CENTER", x = 1, y = 2 }, minimap = {} }
    local called = false
    local t = ns2.OptionsTable.build(ns2.DB.ensure({}), profile,
                                     { env = {}, resetWindow = function() called = true end })
    t.args.resetWindow.func()
    assert.same({ attached = true }, profile.window); assert.is_true(called)
  end)
end)
