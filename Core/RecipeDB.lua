-- Recipe lookups and "who can craft this". Pure Lua: no WoW API calls.
--
-- Data shapes (Plan 2's capture layer writes exactly these):
--   db.recipes[recipeID] = { recipeID, name, profession, output = { itemID, min, max },
--                            slots = { { quantity, items = { itemID, ... } }, ... } }
--   db.known[recipeID]   = { ["Name-Realm"] = true }
--   db.chars[charKey]    = { professions = { [profName] = { skill = n } } }
--   db.items[itemID]     = { bop = true|nil }
--   ctx = { current = charKey, includedProfessions = { [profName] = true },
--           guildies = { [charKey] = { [profName] = true } } }
local _, ns = ...

local RecipeDB = {}
ns.RecipeDB = RecipeDB

-- Recipe IDs whose output is itemID, ascending.
function RecipeDB.producers(db, itemID)
  local out = {}
  for recipeID, r in pairs(db.recipes or {}) do
    if r.output and r.output.itemID == itemID then out[#out + 1] = recipeID end
  end
  table.sort(out)
  return out
end

local function isBop(db, recipe)
  local item = db.items and recipe.output and db.items[recipe.output.itemID]
  return item and item.bop or false
end

-- An owned character may craft recipe: the current character always may (if it
-- knows it); any other owned character only in a profession ticked in Options.
local function allowed(recipe, ctx, char)
  if char == ctx.current then return true end
  return ctx.includedProfessions and ctx.includedProfessions[recipe.profession] or false
end

-- holder: the character who needs the output. Returns charKey|nil.
-- Order: holder (if it knows it), current character, then alphabetically first
-- other owned character that knows it. A bind-on-pickup output can't be mailed,
-- so only the holder qualifies.
function RecipeDB.ownedCrafter(db, recipeID, ctx, holder)
  local recipe = db.recipes and db.recipes[recipeID]
  if not recipe then return nil end
  local known = (db.known and db.known[recipeID]) or {}
  holder = holder or ctx.current
  if known[holder] and allowed(recipe, ctx, holder) then return holder end
  if isBop(db, recipe) then return nil end
  if known[ctx.current] then return ctx.current end
  local others = {}
  for char, yes in pairs(known) do
    if yes and char ~= holder and char ~= ctx.current then others[#others + 1] = char end
  end
  table.sort(others)
  for _, char in ipairs(others) do
    if allowed(recipe, ctx, char) then return char end
  end
  return nil
end

-- Non-owned crafters (guildies) whose professions include the recipe's, sorted.
function RecipeDB.guildieCrafters(db, recipeID, ctx)
  local recipe = db.recipes and db.recipes[recipeID]
  local out = {}
  if not recipe then return out end
  for char, profs in pairs(ctx.guildies or {}) do
    if profs[recipe.profession] then out[#out + 1] = char end
  end
  table.sort(out)
  return out
end
