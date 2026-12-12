local H = require("spec.helper")
local F = require("spec.fixtures")

describe("RecipeDB", function()
  local ns, w
  before_each(function()
    ns = H.load("RecipeDB")
    w = F.world()
  end)

  it("lists producers of an item", function()
    assert.same({2963}, ns.RecipeDB.producers(w.db, 2996))
    assert.same({}, ns.RecipeDB.producers(w.db, 2589))
  end)

  it("lists several producers in ascending recipeID", function()
    w.db.recipes[9999] = { recipeID = 9999, profession = "Tailoring",
                           output = { itemID = 2996, min = 1, max = 1 }, slots = {} }
    assert.same({2963, 9999}, ns.RecipeDB.producers(w.db, 2996))
  end)

  it("prefers the current character", function()
    w.db.known[2963]["Alt-R"] = true
    assert.equal("Main-R", ns.RecipeDB.ownedCrafter(w.db, 2963, w.ctx, "Main-R"))
  end)

  it("prefers the holder when it knows the recipe", function()
    w.db.known[2963]["Alt-R"] = true
    assert.equal("Alt-R", ns.RecipeDB.ownedCrafter(w.db, 2963, w.ctx, "Alt-R"))
  end)

  it("falls back to an alt whose profession is included", function()
    w.db.known[2963] = { ["Alt-R"] = true }
    assert.equal("Alt-R", ns.RecipeDB.ownedCrafter(w.db, 2963, w.ctx, "Main-R"))
  end)

  it("picks the alphabetically first alt", function()
    w.db.known[2963] = { ["Zed-R"] = true, ["Alt-R"] = true }
    assert.equal("Alt-R", ns.RecipeDB.ownedCrafter(w.db, 2963, w.ctx, "Main-R"))
  end)

  it("ignores alts whose profession is not included", function()
    w.db.known[2963] = { ["Alt-R"] = true }
    w.ctx.includedProfessions.Tailoring = nil
    assert.is_nil(ns.RecipeDB.ownedCrafter(w.db, 2963, w.ctx, "Main-R"))
  end)

  it("only the holder may craft a bind-on-pickup output", function()
    w.db.known[2963] = { ["Alt-R"] = true }
    w.db.items[2996] = { bop = true }
    assert.is_nil(ns.RecipeDB.ownedCrafter(w.db, 2963, w.ctx, "Main-R"))
    assert.equal("Alt-R", ns.RecipeDB.ownedCrafter(w.db, 2963, w.ctx, "Alt-R"))
  end)

  it("lists guildies whose professions match", function()
    w.ctx.guildies = { ["Bob-R"] = { Tailoring = true }, ["Ann-R"] = { Alchemy = true },
                       ["Cat-R"] = { Tailoring = true } }
    assert.same({"Bob-R", "Cat-R"}, ns.RecipeDB.guildieCrafters(w.db, 2963, w.ctx))
  end)

  describe("reachableItems", function()
    local function keys(t)
      local out = {}
      for k, v in pairs(t) do if v then out[#out + 1] = k end end
      table.sort(out)
      return out
    end

    it("lists every output and reagent reachable from the recipes", function()
      assert.same({2320, 2589, 2996, 4307}, keys(ns.RecipeDB.reachableItems(w.db, {3840}, 12)))
    end)

    it("terminates on loops", function()
      assert.same({9200, 9201}, keys(ns.RecipeDB.reachableItems(w.db, {9002}, 12)))
    end)

    it("stops at maxDepth", function()
      assert.same({2320, 2996, 4307}, keys(ns.RecipeDB.reachableItems(w.db, {3840}, 1)))
    end)

    it("ignores unknown recipe IDs", function()
      assert.same({}, keys(ns.RecipeDB.reachableItems(w.db, {123}, 12)))
    end)
  end)

  describe("ownedCrafters", function()
    it("lists the default pick first, then the rest alphabetically", function()
      w.db.known[2963] = { ["Main-R"] = true, ["Alt-R"] = true, ["Zed-R"] = true }
      assert.same({"Main-R", "Alt-R", "Zed-R"}, ns.RecipeDB.ownedCrafters(w.db, 2963, w.ctx, "Main-R"))
      assert.same({"Zed-R", "Alt-R", "Main-R"}, ns.RecipeDB.ownedCrafters(w.db, 2963, w.ctx, "Zed-R"))
    end)

    it("leaves out alts whose profession is not included", function()
      w.db.known[2963] = { ["Main-R"] = true, ["Alt-R"] = true }
      w.ctx.includedProfessions.Tailoring = nil
      assert.same({"Main-R"}, ns.RecipeDB.ownedCrafters(w.db, 2963, w.ctx, "Main-R"))
    end)

    it("only the holder for a bind-on-pickup output", function()
      w.db.known[2963] = { ["Main-R"] = true, ["Alt-R"] = true }
      w.db.items[2996] = { bop = true }
      assert.same({"Alt-R"}, ns.RecipeDB.ownedCrafters(w.db, 2963, w.ctx, "Alt-R"))
      w.db.known[2963] = { ["Alt-R"] = true }
      assert.same({}, ns.RecipeDB.ownedCrafters(w.db, 2963, w.ctx, "Main-R"))
    end)
  end)
end)

