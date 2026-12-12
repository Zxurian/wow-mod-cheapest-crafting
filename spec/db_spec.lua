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
    assert.equal("auto", d.priceSource); assert.equal(5, d.priceGuardPct); assert.is_false(d.confirmNeedsClick); assert.is_true(d.showChangelog)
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

  describe("realm fallbacks", function()
    it("realmName prefers the normalized realm, then the display name without spaces", function()
      assert.equal("AreaFiftyTwo", ns.DB.realmName("AreaFiftyTwo", "Area Fifty Two"))
      assert.equal("AreaFiftyTwo", ns.DB.realmName("", "Area Fifty Two"))
      assert.equal("AreaFiftyTwo", ns.DB.realmName(nil, "Area Fifty Two"))
      assert.equal("AzjolNerub", ns.DB.realmName(nil, "Azjol-Nerub"))
      assert.is_nil(ns.DB.realmName("", ""))
      assert.is_nil(ns.DB.realmName(nil, nil))
    end)

    it("without a realm a key is the bare name, never Name-", function()
      assert.equal("Xandai", ns.DB.charKey("Xandai", nil))
      assert.equal("Xandai", ns.DB.charKey("Xandai", ""))
      assert.equal("Bob", ns.DB.normalizeName("Bob", ""))
      assert.equal("Bob", ns.DB.normalizeName("Bob", nil))
      assert.equal("Bob-R", ns.DB.normalizeName("Bob-", "R"))
    end)
  end)

  describe("repairing a character saved as Name-", function()
    local function broken()
      local g = ns.DB.ensure({})
      local old = "Xandai-"
      g.chars[old] = { professions = { Tailoring = { skill = 50 } }, counts = { [1] = 2 }, faction = "Alliance" }
      g.known[100] = { [old] = true, ["Alt-R"] = true }
      g.seenCharProfs[old] = { Tailoring = true }
      local plan = ns.Plans.add(g.store, 100, 2, {}, { ["1/2"] = old }, old, 0)
      plan.steps = { { id = "mail:Xandai->Alt-R:5", kind = "mail", char = old, from = old, to = "Alt-R",
                       after = { "buy:Xandai-:5" } } }
      plan.rootStep = "craft:Xandai-:100"
      ns.Obs.addSent(g.obs, old, "Alt-R", 5, 3)
      ns.Obs.addSent(g.obs, "Alt-R", old, 6, 1)
      ns.Obs.addReceived(g.obs, old, "Alt-R", 6, 1)
      ns.Obs.addReceived(g.obs, "Alt-R", old, 5, 3)
      ns.Obs.addCrafted(g.obs, old, 100, 4)
      g.overrides["buy:Xandai-:5"] = true
      g.overrides["mail:Xandai->Alt-R:5"] = false
      g.overrides["mail:Alt-R>Xandai-:6"] = true
      g.overrides["buy:Alt-R:5"] = true
      return g
    end

    it("moves everything to the corrected key", function()
      local g = broken()
      assert.is_true(ns.DB.repairCharKey(g, "Xandai", "Xandai-R"))
      local new = "Xandai-R"
      assert.is_nil(g.chars["Xandai-"]); assert.equal(50, g.chars[new].professions.Tailoring.skill)
      assert.is_true(g.known[100][new]); assert.is_nil(g.known[100]["Xandai-"]); assert.is_true(g.known[100]["Alt-R"])
      assert.is_true(g.seenCharProfs[new].Tailoring); assert.is_nil(g.seenCharProfs["Xandai-"])
      local plan = g.store.plans[1]
      assert.equal(new, plan.owner); assert.equal(new, plan.crafterChoices["1/2"])
      assert.same({ id = "mail:Xandai-R>Alt-R:5", kind = "mail", char = new, from = new, to = "Alt-R",
                    after = { "buy:Xandai-R:5" } }, plan.steps[1])
      assert.equal("craft:Xandai-R:100", plan.rootStep)
      assert.equal(3, g.obs.sent[new]["Alt-R"][5]); assert.equal(1, g.obs.sent["Alt-R"][new][6])
      assert.equal(1, g.obs.received[new]["Alt-R"][6]); assert.equal(3, g.obs.received["Alt-R"][new][5])
      assert.equal(4, g.obs.crafted[new][100])
      assert.same({ ["buy:Xandai-R:5"] = true, ["mail:Xandai-R>Alt-R:5"] = false,
                    ["mail:Alt-R>Xandai-R:6"] = true, ["buy:Alt-R:5"] = true }, g.overrides)
    end)

    it("merges into an existing record without losing the newer one", function()
      local g = broken()
      g.chars["Xandai-R"] = { professions = { Mining = { skill = 10 } }, counts = {} }
      ns.DB.repairCharKey(g, "Xandai", "Xandai-R")
      assert.equal(10, g.chars["Xandai-R"].professions.Mining.skill)
      assert.is_nil(g.chars["Xandai-R"].professions.Tailoring)
      assert.is_nil(g.chars["Xandai-"])
    end)

    it("does nothing when there is no broken key", function()
      local g = ns.DB.ensure({})
      ns.DB.ensureChar(g, "Xandai-R")
      assert.is_false(ns.DB.repairCharKey(g, "Xandai", "Xandai-R"))
      assert.is_false(ns.DB.repairCharKey(g, "Xandai", "Xandai-"))
    end)
  end)

  describe("regionally unique names (WoW: Forever)", function()
    it("keys a character by first name and surname, never a realm", function()
      assert.equal("Xandai Xikar", ns.DB.playerKey{ name = "Xandai", surname = "Xikar", realm = "Realm6927", regional = true })
      assert.equal("Xandai", ns.DB.playerKey{ name = "Xandai", surname = "", regional = true })
      assert.equal("Xandai", ns.DB.playerKey{ name = "Xandai", regional = true })
      assert.equal("Xandai-R", ns.DB.playerKey{ name = "Xandai", surname = "Xikar", realm = "R", regional = false })
    end)

    it("normalizes typed names without adding a realm", function()
      assert.equal("Bob Smith", ns.DB.normalizeName("  Bob   Smith ", "R", true))
      assert.equal("Bob", ns.DB.normalizeName("Bob", "R", true))
      assert.is_nil(ns.DB.normalizeName(" ", "R", true))
    end)

    it("matches typed names to owned characters by full name or unique first name", function()
      local g = ns.DB.ensure({})
      ns.DB.ensureChar(g, "Xandai Xikar")
      ns.DB.ensureChar(g, "Xylos Xikar")
      g.guildies["Deyuz Doomcaller"] = {}
      assert.equal("Xandai Xikar", ns.DB.canonicalName(g, "xandai xikar", "R", true))
      assert.equal("Xylos Xikar", ns.DB.canonicalName(g, "xylos", "R", true))
      assert.equal("Deyuz Doomcaller", ns.DB.canonicalName(g, "Deyuz", "R", true))
      assert.equal("Stranger", ns.DB.canonicalName(g, "Stranger", "R", true))
      ns.DB.ensureChar(g, "Xylos Other")
      assert.equal("Xylos", ns.DB.canonicalName(g, "Xylos", "R", true))  -- ambiguous: left as typed
    end)

    it("repairs data saved under Name- or Name-Realm", function()
      local g = ns.DB.ensure({})
      g.chars["Xandai-"] = { professions = { Tailoring = { skill = 120 } }, counts = {} }
      g.known[1] = { ["Xandai-"] = true }
      assert.is_true(ns.DB.repairCharKey(g, "Xandai", "Xandai Xikar", true))
      assert.equal(120, g.chars["Xandai Xikar"].professions.Tailoring.skill)
      assert.is_true(g.known[1]["Xandai Xikar"]); assert.is_nil(g.chars["Xandai-"])
      g.chars["Xandai-Realm6927"] = { professions = {}, counts = {} }
      g.chars["Xandai"] = { professions = {}, counts = {} }
      assert.is_true(ns.DB.repairCharKey(g, "Xandai", "Xandai Xikar", true))
      assert.is_nil(g.chars["Xandai-Realm6927"]); assert.is_nil(g.chars["Xandai"])
      assert.is_false(ns.DB.repairCharKey(g, "Xandai", "Xandai Xikar", true))
    end)

    it("does not touch other realms' characters on realm-based clients", function()
      local g = ns.DB.ensure({})
      g.chars["Xandai-Other"] = { professions = {}, counts = {} }
      assert.is_false(ns.DB.repairCharKey(g, "Xandai", "Xandai-R", false))
      assert.is_table(g.chars["Xandai-Other"])
    end)
  end)
end)

