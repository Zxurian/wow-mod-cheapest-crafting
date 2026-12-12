local H = require("spec.helper")

local function slot(required, reagentType, quantity, itemIDs)
  local reagents = {}
  for i, id in ipairs(itemIDs) do reagents[i] = { itemID = id } end
  return { required = required, reagentType = reagentType, quantityRequired = quantity, reagents = reagents }
end

-- Shaped like C_TradeSkillUI.GetRecipeSchematic(id, false) output (spec §6).
local function hammer()
  return { outputItemID = 227684, quantityMin = 1, quantityMax = 1,
           reagentSlotSchematics = { slot(true, 1, 20, { 17010 }), slot(true, 1, 10, { 17011 }) } }
end

describe("Capture", function()
  local ns, g
  before_each(function()
    ns = H.load("Plans", "Obs", "DB", "VendorDB", "Capture")
    g = ns.DB.ensure({})
  end)

  describe("recipeFromSchematic", function()
    it("converts a schematic", function()
      local r = ns.Capture.recipeFromSchematic(1001, "Sulfuron Hammer", "Blacksmithing", hammer())
      assert.same({ recipeID = 1001, name = "Sulfuron Hammer", profession = "Blacksmithing",
                    output = { itemID = 227684, min = 1, max = 1 },
                    slots = { { quantity = 20, items = { 17010 } }, { quantity = 10, items = { 17011 } } } }, r)
    end)

    it("skips recipes without an output item", function()
      local s = hammer(); s.outputItemID = 0
      assert.is_nil(ns.Capture.recipeFromSchematic(1, "Enchant", "Enchanting", s))
      s.outputItemID = nil
      assert.is_nil(ns.Capture.recipeFromSchematic(1, "Enchant", "Enchanting", s))
      assert.is_nil(ns.Capture.recipeFromSchematic(1, "Enchant", "Enchanting", nil))
    end)

    it("keeps only required basic slots", function()
      local s = hammer()
      s.reagentSlotSchematics[3] = slot(false, 1, 1, { 555 })
      s.reagentSlotSchematics[4] = slot(true, 0, 1, { 666 })
      local r = ns.Capture.recipeFromSchematic(1, "X", "Blacksmithing", s)
      assert.equal(2, #r.slots)
    end)

    it("clamps output quantity to at least 1", function()
      local s = hammer(); s.quantityMin = 0; s.quantityMax = 0
      local r = ns.Capture.recipeFromSchematic(1, "X", "Blacksmithing", s)
      assert.same({ itemID = 227684, min = 1, max = 1 }, r.output)
      s.quantityMin = 2; s.quantityMax = nil
      assert.same({ itemID = 227684, min = 2, max = 2 }, ns.Capture.recipeFromSchematic(1, "X", "B", s).output)
    end)

    it("multi-item slot keeps every itemID in order", function()
      local s = hammer()
      s.reagentSlotSchematics = { slot(true, 1, 3, { 30, 10, 20 }) }
      assert.same({ 30, 10, 20 }, ns.Capture.recipeFromSchematic(1, "X", "B", s).slots[1].items)
    end)

    it("drops reagents without an itemID and slots left empty", function()
      local s = hammer()
      s.reagentSlotSchematics = { { required = true, reagentType = 1, quantityRequired = 1,
                                    reagents = { { currencyID = 5 } } }, slot(true, 1, 2, { 7 }) }
      local r = ns.Capture.recipeFromSchematic(1, "X", "B", s)
      assert.same({ { quantity = 2, items = { 7 } } }, r.slots)
    end)
  end)

  describe("storeProfession", function()
    local function entries(learned)
      return { { recipeID = 1, learned = true, recipe = { recipeID = 1 } },
               { recipeID = 2, learned = learned, recipe = { recipeID = 2 } },
               { recipeID = 3, learned = true, recipe = nil } }
    end

    it("stores learned and unlearned recipes", function()
      ns.Capture.storeProfession(g, "Main-R", entries(false), false)
      assert.is_table(g.recipes[1]); assert.is_table(g.recipes[2]); assert.is_nil(g.recipes[3])
      assert.is_true(g.known[1]["Main-R"])
      assert.is_nil(g.known[2] and g.known[2]["Main-R"])
      ns.Capture.storeProfession(g, "Main-R", entries(true), false)
      assert.is_true(g.known[2]["Main-R"])
      g.known[1]["Alt-R"] = true
      ns.Capture.storeProfession(g, "Main-R", { { recipeID = 1, learned = false, recipe = { recipeID = 1 } } }, false)
      assert.is_nil(g.known[1]["Main-R"]); assert.is_true(g.known[1]["Alt-R"])
    end)

    it("a linked window records recipes but not known", function()
      ns.Capture.storeProfession(g, "Main-R", entries(true), true)
      assert.is_table(g.recipes[1]); assert.is_table(g.recipes[2])
      assert.same({}, g.known)
      g.known[1] = { ["Main-R"] = true }
      ns.Capture.storeProfession(g, "Main-R", { { recipeID = 1, learned = false, recipe = { recipeID = 1 } } }, true)
      assert.is_true(g.known[1]["Main-R"])
    end)
  end)

  describe("merchantRecord", function()
    local function info(t)
      local base = { name = "Thread", price = 10, stackCount = 1, numAvailable = -1,
                     hasExtendedCost = false, isPurchasable = true }
      for k, v in pairs(t or {}) do base[k] = v end
      return base
    end

    it("builds a vendor record", function()
      assert.same({ price = 10, lot = 1, vendor = "V", zone = "Z", faction = "Alliance", stock = nil, seenAt = 5 },
                  ns.Capture.merchantRecord(info(), 2320, "V", "Z", "Alliance", 5))
    end)

    it("skips extended-cost items", function()
      assert.is_nil(ns.Capture.merchantRecord(info{ hasExtendedCost = true }, 1, "V", "Z", "Neutral", 0))
    end)

    it("skips unpurchasable, zero-price and unidentified items", function()
      assert.is_nil(ns.Capture.merchantRecord(info{ isPurchasable = false }, 1, "V", "Z", "Neutral", 0))
      assert.is_nil(ns.Capture.merchantRecord(info{ price = 0 }, 1, "V", "Z", "Neutral", 0))
      assert.is_nil(ns.Capture.merchantRecord(info{ price = false }, 1, "V", "Z", "Neutral", 0))
      assert.is_nil(ns.Capture.merchantRecord(info(), nil, "V", "Z", "Neutral", 0))
      assert.is_nil(ns.Capture.merchantRecord(nil, 1, "V", "Z", "Neutral", 0))
    end)

    it("reads lot size and limited stock", function()
      local r = ns.Capture.merchantRecord(info{ stackCount = 5, price = 25, numAvailable = 3 }, 159, "V", "Z", "Neutral", 0)
      assert.equal(5, r.lot); assert.equal(3, r.stock)
      assert.is_nil(ns.Capture.merchantRecord(info{ numAvailable = -1 }, 159, "V", "Z", "Neutral", 0).stock)
      assert.equal(1, ns.Capture.merchantRecord(info{ stackCount = 0 }, 159, "V", "Z", "Neutral", 0).lot)
    end)
  end)

  describe("storeProfessions", function()
    it("auto-ticks a profession only the first time", function()
      ns.Capture.storeProfessions(g, "Main-R", { { name = "Tailoring", skill = 150 }, { name = "Herbalism", skill = 75 } })
      assert.same({ Tailoring = { skill = 150 }, Herbalism = { skill = 75 } }, g.chars["Main-R"].professions)
      assert.is_true(g.includedProfessions.Tailoring); assert.is_nil(g.includedProfessions.Herbalism)
      g.includedProfessions.Tailoring = false
      ns.Capture.storeProfessions(g, "Main-R", { { name = "Tailoring", skill = 155 } })
      assert.is_false(g.includedProfessions.Tailoring)
      assert.same({ Tailoring = { skill = 155 } }, g.chars["Main-R"].professions)
    end)

    it("a new character with the same profession is ticked once too", function()
      ns.Capture.storeProfessions(g, "Main-R", { { name = "Tailoring", skill = 150 } })
      g.includedProfessions.Tailoring = false
      ns.Capture.storeProfessions(g, "Alt-R", { { name = "Tailoring", skill = 10 } })
      assert.is_true(g.includedProfessions.Tailoring)
    end)
  end)

  it("itemBop", function()
    assert.is_true(ns.Capture.itemBop(1)); assert.is_nil(ns.Capture.itemBop(2)); assert.is_nil(ns.Capture.itemBop(nil))
  end)

  it("lists crafting professions", function()
    assert.is_true(ns.Capture.CRAFTING.Tailoring); assert.is_true(ns.Capture.CRAFTING["First Aid"])
    assert.is_nil(ns.Capture.CRAFTING.Herbalism); assert.is_nil(ns.Capture.CRAFTING.Skinning)
  end)

  it("Mining counts as crafting (smelting) and is ticked like the others", function()
    assert.is_true(ns.Capture.CRAFTING.Mining)
    ns.Capture.storeProfessions(g, "Miner-R", { { name = "Mining", skill = 100 } })
    assert.is_true(g.includedProfessions.Mining)
  end)

  it("records a Smelting window as Mining", function()
    assert.equal("Mining", ns.Capture.professionName("Smelting"))
    assert.equal("Tailoring", ns.Capture.professionName("Tailoring"))
    assert.is_nil(ns.Capture.professionName(nil))
  end)
end)
