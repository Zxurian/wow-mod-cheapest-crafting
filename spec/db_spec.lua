local H = require("spec.helper")

describe("DB", function()
  local ns
  before_each(function() ns = H.load("Plans", "Obs", "DB") end)

  it("builds char keys", function()
    assert.equal("Main-R", ns.DB.charKey("Main", "R"))
  end)

  it("normalizes names to Name-Realm", function()
    assert.equal("Bob-Realm", ns.DB.normalizeName("Bob", "Realm"))
    assert.equal("Bob-Other", ns.DB.normalizeName("Bob-Other", "Realm"))
    assert.equal("Bob-Realm", ns.DB.normalizeName(" Bob ", "Realm"))
    assert.is_nil(ns.DB.normalizeName("", "Realm"))
    assert.is_nil(ns.DB.normalizeName(nil, "Realm"))
  end)

  it("ensure fills the whole global shape", function()
    local g = ns.DB.ensure({})
    assert.equal(1, g.schema)
    for _, k in ipairs({ "recipes", "known", "items", "chars", "vendors", "scrapes", "store", "obs",
                         "overrides", "includedProfessions", "seenCharProfs", "guildies" }) do
      assert.is_table(g[k], k)
    end
    assert.is_nil(g.lastSeenVersion)
    assert.equal(1, g.store.nextOrder); assert.is_table(g.store.plans)
    assert.is_table(g.obs.sent); assert.is_table(g.obs.received); assert.is_table(g.obs.crafted)
  end)

  it("ensure keeps existing values", function()
    local r = { recipeID = 1 }
    local store = { nextOrder = 5, plans = {} }
    local g = ns.DB.ensure({ recipes = { [1] = r }, lastSeenVersion = "0.1.0", store = store })
    assert.equal(r, g.recipes[1]); assert.equal("0.1.0", g.lastSeenVersion); assert.equal(store, g.store)
  end)

  it("profile defaults", function()
    local d = ns.DB.PROFILE_DEFAULTS
    assert.equal("auto", d.priceSource); assert.equal(20, d.priceGuardPct); assert.is_true(d.showChangelog)
    assert.same({ angle = 225, hide = false }, d.minimap)
  end)

  it("ensureChar is idempotent", function()
    local g = ns.DB.ensure({})
    local c = ns.DB.ensureChar(g, "Main-R")
    assert.same({ professions = {}, counts = {} }, c)
    c.counts[1] = 3
    assert.equal(c, ns.DB.ensureChar(g, "Main-R")); assert.equal(3, g.chars["Main-R"].counts[1])
  end)

  it("canonicalName matches known characters and guildies ignoring case", function()
    local g = ns.DB.ensure({})
    ns.DB.ensureChar(g, "Alt-Realm")
    g.guildies["Bob-Other"] = {}
    assert.equal("Alt-Realm", ns.DB.canonicalName(g, "alt", "Realm"))
    assert.equal("Alt-Realm", ns.DB.canonicalName(g, "ALT-realm", "Realm"))
    assert.equal("Bob-Other", ns.DB.canonicalName(g, "bob-other", "Realm"))
    assert.equal("stranger-Realm", ns.DB.canonicalName(g, "stranger", "Realm"))
    assert.is_nil(ns.DB.canonicalName(g, "", "Realm"))
  end)
end)

