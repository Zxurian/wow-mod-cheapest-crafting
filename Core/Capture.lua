-- Converts what the game reports (profession schematics, merchant items, profession
-- lists) into saved data. Pure Lua: no WoW API calls; Game/ passes the tables in.
local _, ns = ...

local Capture = {}
ns.Capture = Capture

-- Professions with recipes that make items. Mining is here for smelting (ore -> bars).
Capture.CRAFTING = {
  Alchemy = true, Blacksmithing = true, Enchanting = true, Engineering = true,
  Leatherworking = true, Tailoring = true, Cooking = true, ["First Aid"] = true,
  Jewelcrafting = true, Inscription = true, Mining = true,
}

-- Window names that belong to another profession.
local PROFESSION_ALIASES = { Smelting = "Mining" }

function Capture.professionName(name)
  if name == nil then return nil end
  return PROFESSION_ALIASES[name] or name
end

local REAGENT_TYPE_BASIC = 1

-- schematic: the recipe schematic table from the game. Returns a RecipeDB recipe,
-- or nil for recipes without an output item (enchants and the like). Only required
-- basic reagent slots count.
function Capture.recipeFromSchematic(recipeID, name, profession, schematic)
  if type(schematic) ~= "table" then return nil end
  local out = schematic.outputItemID
  if out == nil or out == 0 then return nil end
  local min = math.max(1, schematic.quantityMin or 1)
  local max = math.max(min, schematic.quantityMax or min)
  local slots = {}
  for _, s in ipairs(schematic.reagentSlotSchematics or {}) do
    if s.required == true and s.reagentType == REAGENT_TYPE_BASIC then
      local items = {}
      for _, r in ipairs(s.reagents or {}) do
        if r.itemID then items[#items + 1] = r.itemID end
      end
      if #items > 0 then slots[#slots + 1] = { quantity = s.quantityRequired, items = items } end
    end
  end
  return { recipeID = recipeID, name = name, profession = profession,
           output = { itemID = out, min = min, max = max }, slots = slots }
end

-- entries = { { recipeID, learned, recipe|nil }, ... }. A linked or guild window
-- records recipes but never changes what this character knows.
function Capture.storeProfession(global, charKey, entries, linked)
  for _, e in ipairs(entries) do
    if e.recipe ~= nil then global.recipes[e.recipeID] = e.recipe end
    if not linked then
      if e.learned then
        global.known[e.recipeID] = global.known[e.recipeID] or {}
        global.known[e.recipeID][charKey] = true
      elseif global.known[e.recipeID] then
        global.known[e.recipeID][charKey] = nil
      end
    end
  end
end

-- info: the merchant item info table. Items with an extended (currency/token) cost,
-- unpurchasable or without a copper price are not recorded.
function Capture.merchantRecord(info, itemID, vendor, zone, faction, now)
  if itemID == nil or type(info) ~= "table" then return nil end
  if info.hasExtendedCost or info.isPurchasable == false then return nil end
  if type(info.price) ~= "number" or info.price <= 0 then return nil end
  local stock = info.numAvailable
  if type(stock) ~= "number" or stock < 0 then stock = nil end
  return { price = info.price, lot = math.max(1, info.stackCount or 1), vendor = vendor, zone = zone,
           faction = faction, stock = stock, seenAt = now }
end

-- list = { { name, skill }, ... }. A crafting profession is ticked in Options the
-- first time this character-profession pair is seen, so a later untick sticks.
function Capture.storeProfessions(global, charKey, list)
  local char = ns.DB.ensureChar(global, charKey)
  local profs = {}
  global.seenCharProfs[charKey] = global.seenCharProfs[charKey] or {}
  local seen = global.seenCharProfs[charKey]
  for _, p in ipairs(list) do
    profs[p.name] = { skill = p.skill }
    if Capture.CRAFTING[p.name] and not seen[p.name] then
      global.includedProfessions[p.name] = true
      seen[p.name] = true
    end
  end
  char.professions = profs
end

function Capture.itemBop(bindType)
  if bindType == 1 then return true end
  return nil
end
