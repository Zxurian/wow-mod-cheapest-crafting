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

-- Every output and reagent item reachable from recipeIDs through producers, at most
-- maxDepth levels below the recipes' outputs. Cycle-safe. Returns { [itemID] = true }.
function RecipeDB.reachableItems(db, recipeIDs, maxDepth)
  local out = {}
  local depthSeen = {}
  local function visitRecipe(recipeID, depth)
    local recipe = db.recipes and db.recipes[recipeID]
    if not recipe then return end
    if recipe.output then out[recipe.output.itemID] = true end
    if depth >= maxDepth then return end
    for _, slot in ipairs(recipe.slots or {}) do
      for _, itemID in ipairs(slot.items) do
        out[itemID] = true
        -- Revisit only when reached at a shallower depth (more levels left below it).
        if depthSeen[itemID] == nil or depthSeen[itemID] > depth + 1 then
          depthSeen[itemID] = depth + 1
          for _, producer in ipairs(RecipeDB.producers(db, itemID)) do
            visitRecipe(producer, depth + 1)
          end
        end
      end
    end
  end
  for _, recipeID in ipairs(recipeIDs) do visitRecipe(recipeID, 0) end
  return out
end

-- Every owned character the ownedCrafter rules allow for recipeID: ownedCrafter's
-- pick first, then the rest alphabetically. A bind-on-pickup output: holder only.
function RecipeDB.ownedCrafters(db, recipeID, ctx, holder)
  local recipe = db.recipes and db.recipes[recipeID]
  if not recipe then return {} end
  holder = holder or ctx.current
  local first = RecipeDB.ownedCrafter(db, recipeID, ctx, holder)
  local known = (db.known and db.known[recipeID]) or {}
  local bop = isBop(db, recipe)
  local rest = {}
  for char, yes in pairs(known) do
    if yes and char ~= first and allowed(recipe, ctx, char) and (not bop or char == holder) then
      rest[#rest + 1] = char
    end
  end
  table.sort(rest)
  local out = {}
  if first then out[1] = first end
  for _, char in ipairs(rest) do out[#out + 1] = char end
  return out
end
