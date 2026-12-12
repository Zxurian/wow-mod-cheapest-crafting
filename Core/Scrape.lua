-- Auction House scrapes: which items to search, and storing what came back.
-- Pure Lua: no WoW API calls.
--   scrapes = { [itemID] = { scannedAt, listings = { { unitPrice, quantity }, ... } } }
--   listings are cheapest first; an empty list means nothing was listed.
local _, ns = ...

local Scrape = {}
ns.Scrape = Scrape

-- Every item of charKey's plans (products, crafted reagents and raw materials),
-- sorted by item ID: anything in them may be bought if that is cheaper.
function Scrape.itemsFor(global, charKey, maxDepth)
  local ids = {}
  for _, plan in pairs(global.store.plans) do
    if plan.owner == charKey then ids[#ids + 1] = plan.recipeID end
  end
  local out = {}
  for itemID in pairs(ns.RecipeDB.reachableItems(global, ids, maxDepth)) do out[#out + 1] = itemID end
  table.sort(out)
  return out
end

-- Replaces itemID's scrape with these listings ({ unitPrice, quantity, ... }; other
-- fields and empty entries are dropped), cheapest first.
function Scrape.record(scrapes, itemID, listings, now)
  local kept = {}
  for _, l in ipairs(listings or {}) do
    if l.unitPrice ~= nil and (l.quantity or 0) > 0 then
      kept[#kept + 1] = { unitPrice = l.unitPrice, quantity = l.quantity }
    end
  end
  table.sort(kept, function(a, b) return a.unitPrice < b.unitPrice end)
  scrapes[itemID] = { scannedAt = now, listings = kept }
  return scrapes[itemID]
end

-- Whether itemID is the product or a reagent of any recorded recipe.
function Scrape.isRecipeItem(recipes, itemID)
  for _, recipe in pairs(recipes or {}) do
    if recipe.output and recipe.output.itemID == itemID then return true end
    for _, slot in ipairs(recipe.slots or {}) do
      for _, id in ipairs(slot.items) do
        if id == itemID then return true end
      end
    end
  end
  return false
end

-- The other characters that have plans, sorted.
function Scrape.othersWithPlans(global, charKey)
  local seen, out = {}, {}
  for _, plan in pairs(global.store.plans) do
    if plan.owner and plan.owner ~= charKey and not seen[plan.owner] then
      seen[plan.owner] = true
      out[#out + 1] = plan.owner
    end
  end
  table.sort(out)
  return out
end
