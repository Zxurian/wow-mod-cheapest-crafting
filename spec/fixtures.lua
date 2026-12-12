-- Shared test world (the linen chain). F.world() returns fresh tables each call.
local H = require("spec.helper")

local F = {}

local function recipe(recipeID, name, profession, outItem, outQty, slots)
  return { recipeID = recipeID, name = name, profession = profession,
           output = { itemID = outItem, min = outQty, max = outQty }, slots = slots }
end

local function slot(quantity, items) return { quantity = quantity, items = items } end

local function scrape(unitPrice)
  return { scannedAt = 0, listings = { { unitPrice = unitPrice, quantity = 1000 } } }
end

function F.recipes()
  return {
    [2963] = recipe(2963, "Bolt of Linen Cloth", "Tailoring", 2996, 1, { slot(2, {2589}) }),
    [3840] = recipe(3840, "Heavy Linen Gloves", "Tailoring", 4307, 1, { slot(2, {2996}), slot(1, {2320}) }),
    [9001] = recipe(9001, "Widget", "Engineering", 9100, 3, { slot(1, {2589}) }),
    [9002] = recipe(9002, "Loop A", "Alchemy", 9200, 1, { slot(1, {9201}) }),
    [9003] = recipe(9003, "Loop B", "Alchemy", 9201, 1, { slot(1, {9200}) }),
    [9004] = recipe(9004, "Padding", "Tailoring", 9400, 1, { slot(3, {2589, 9300}) }),
    [3841] = recipe(3841, "Linen Belt", "Tailoring", 9600, 1, { slot(2, {2996}) }),
    [9006] = recipe(9006, "Gear", "Engineering", 9401, 1, { slot(1, {9100}) }),
    [9005] = recipe(9005, "Gadget", "Engineering", 9500, 1, { slot(2, {9100}), slot(1, {9401}) }),
  }
end

function F.world()
  local ns = H.load("Listings", "PriceService")
  local recipes = F.recipes()
  local known = {}
  for id in pairs(recipes) do known[id] = { ["Main-R"] = true } end
  local db = {
    recipes = recipes,
    known = known,
    chars = {
      ["Main-R"] = { professions = { Tailoring = { skill = 300 }, Engineering = { skill = 300 },
                                      Alchemy = { skill = 300 } } },
      ["Alt-R"] = { professions = { Tailoring = { skill = 150 } } },
    },
    items = {},
  }
  local ctx = { current = "Main-R",
                includedProfessions = { Tailoring = true, Engineering = true, Alchemy = true },
                guildies = {} }
  local scrapes = {
    [2589] = scrape(10),
    [2996] = scrape(30),
    [4307] = scrape(200),
    [9300] = scrape(5),
    [9600] = scrape(150),
  }
  local vendor = {
    [2320] = { price = 10, lot = 1, vendor = "Tailoring Supplies", zone = "Stormwind",
               faction = "Alliance", seenAt = 0 },
  }
  local ps = ns.PriceService.new{ vendor = vendor, scrapes = scrapes, now = function() return 100 end }
  return { db = db, ctx = ctx, ps = ps, scrapes = scrapes, vendor = vendor }
end

return F
