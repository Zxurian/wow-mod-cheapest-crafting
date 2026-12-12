-- Reagent tree, buy-vs-craft, rounding, loops, inventory. Pure Lua: no WoW API calls.
--
-- solve(args) -> result
--   args   = { recipeID, quantity, db, ctx, prices, inventory = {[itemID]=n}|nil,
--              choices = {[path]="buy"|"craft"}|nil, crafterChoices = {[path]=charKey}|nil,
--              maxDepth = 12 }
--   result = { market = node, full = node, actual = node, raw = {[itemID]=qty}, leftovers = {[itemID]=qty},
--              remaining = {[itemID]=n}, produced = {[itemID]=n} }
--   market: priced with no inventory; fixes every line's choice, slot pick and crafter.
--           The root (the product) is bought when that is cheaper than crafting it.
--   full:   the same decisions with in-chain leftover reuse and no inventory, product always
--           crafted (Profit uses it).
--   actual: the same decisions walked with (a copy of) the inventory.
--   args.produced / result.produced: tally of craft surplus, threaded by the Planner.
--   node   = { itemID, path, depth, needed, owned, toMake, recipeID, crafter, guildies,
--              crafts, leftover, buyUnit, buyCost, craftCost, cost, choice, defaultChoice,
--              flag, children }
-- Money is integer copper; nil means "no price" and propagates through sums.
local _, ns = ...

local ChainSolver = {}
ns.ChainSolver = ChainSolver

local DEFAULT_MAX_DEPTH = 12

local function addCost(a, b)
  if a == nil or b == nil then return nil end
  return a + b
end

-- a < b with nil meaning +infinity.
local function cheaper(a, b)
  if a == nil then return false end
  if b == nil then return true end
  return a < b
end

local function contains(list, value)
  for _, v in ipairs(list) do
    if v == value then return true end
  end
  return false
end

local buildNode

-- Crafter for recipe at path: a valid per-line choice wins, else the owned default.
-- Returns charKey|nil, guildies list.
local function resolveCrafter(S, recipeID, path, holder)
  local db, ctx = S.db, S.ctx
  local recipe = db.recipes[recipeID]
  local item = db.items and db.items[recipe.output.itemID]
  local bop = item and item.bop
  local guildies = bop and {} or ns.RecipeDB.guildieCrafters(db, recipeID, ctx)
  local chosen = S.crafterChoices[path]
  if chosen then
    if contains(guildies, chosen) then return chosen, guildies end
    local known = db.known and db.known[recipeID] or {}
    local allowed = chosen == ctx.current
      or (ctx.includedProfessions and ctx.includedProfessions[recipe.profession])
    if known[chosen] and allowed and (not bop or chosen == holder) then
      return chosen, guildies
    end
  end
  return ns.RecipeDB.ownedCrafter(db, recipeID, ctx, holder), guildies
end

-- Expand one recipe for a node needing `needed` items: crafts, leftover, children
-- (one per slot, cheapest acceptable item), craftCost.
local function expand(S, recipe, needed, path, depth, holderForChildren, ancestors)
  local made = recipe.output.min or 1
  local crafts = math.ceil(needed / made)
  local e = { recipeID = recipe.recipeID, crafts = crafts, leftover = crafts * made - needed,
              children = {}, craftCost = 0 }
  for i, slot in ipairs(recipe.slots or {}) do
    local qty = slot.quantity * crafts
    local best
    for _, itemID in ipairs(slot.items) do
      local c = buildNode(S, itemID, qty, path .. "/" .. itemID, depth + 1, holderForChildren, ancestors)
      if best == nil
        or cheaper(c.cost, best.cost)
        or (c.cost ~= nil and c.cost == best.cost and c.itemID < best.itemID) then
        best = c
      end
    end
    e.children[i] = best
    e.craftCost = addCost(e.craftCost, best and best.cost)
  end
  return e
end

local function applyExpansion(node, e)
  node.recipeID = e.recipeID
  node.crafts = e.crafts
  node.leftover = e.leftover
  node.children = e.children
  node.craftCost = e.craftCost
end

-- Market node for itemID (never the root).
function buildNode(S, itemID, needed, path, depth, holder, ancestors)
  local unit = S.prices:buyUnit(itemID)
  local node = { itemID = itemID, path = path, depth = depth, needed = needed, owned = 0,
                 toMake = needed, buyUnit = unit, buyCost = (S.prices:buyCost(itemID, needed)),
                 guildies = {}, children = {}, crafts = 0, leftover = 0 }

  local producers = ns.RecipeDB.producers(S.db, itemID)
  if #producers == 0 then
    node.choice, node.defaultChoice = "buy", "buy"
    node.cost = node.buyCost
    if node.buyCost == nil then node.flag = "noprice" end
    return node
  end

  -- A recipe that needs its own product further down is a loop; past the depth
  -- limit we stop expanding. Both are buy-only at that point.
  local stop = (ancestors[itemID] and "loop") or (depth >= S.maxDepth and "depth") or nil
  if stop then
    node.flag = stop
    node.choice, node.defaultChoice = "buy", "buy"
    node.cost = node.buyCost
    node.recipeID = producers[1]
    return node
  end

  ancestors[itemID] = true
  -- Evaluate each producer recipe; prefer craftable ones, lowest craftCost, then lowest ID.
  local best, bestCrafter, bestGuildies, bestCraftable
  for _, recipeID in ipairs(producers) do
    local recipe = S.db.recipes[recipeID]
    local crafter, guildies = resolveCrafter(S, recipeID, path, holder)
    local e = expand(S, recipe, needed, path, depth, crafter or holder, ancestors)
    local craftable = crafter ~= nil
    local better
    if best == nil then
      better = true
    elseif craftable ~= bestCraftable then
      better = craftable
    else
      better = cheaper(e.craftCost, best.craftCost)
    end
    if better then
      best, bestCrafter, bestGuildies, bestCraftable = e, crafter, guildies, craftable
    end
  end
  ancestors[itemID] = nil
  applyExpansion(node, best)
  node.crafter = bestCrafter
  node.guildies = bestGuildies

  if bestCraftable and cheaper(node.craftCost, node.buyCost) then
    node.defaultChoice = "craft"
  else
    node.defaultChoice = "buy"
  end
  if node.buyCost == nil and node.craftCost == nil then node.flag = "noprice" end

  local choice = S.choices[path]
  if choice == "buy" then
    node.choice = "buy"
  elseif choice == "craft" and bestCraftable then
    node.choice = "craft"
  else
    node.choice = node.defaultChoice
  end
  if node.choice == "craft" then node.cost = node.craftCost else node.cost = node.buyCost end
  return node
end

local function buildRoot(S, recipeID, needed)
  local recipe = S.db.recipes[recipeID]
  local itemID = recipe.output.itemID
  local path = tostring(itemID)
  local unit = S.prices:buyUnit(itemID)
  local node = { itemID = itemID, path = path, depth = 0, needed = needed, owned = 0,
                 toMake = needed, buyUnit = unit, buyCost = (S.prices:buyCost(itemID, needed)),
                 crafter = S.ctx.current, choice = "craft", defaultChoice = "craft" }
  local item = S.db.items and S.db.items[itemID]
  node.guildies = (item and item.bop) and {} or ns.RecipeDB.guildieCrafters(S.db, recipeID, S.ctx)
  applyExpansion(node, expand(S, recipe, needed, path, 0, S.ctx.current, { [itemID] = true }))
  -- The product itself may be cheaper to buy than to make: cheapest wins here too.
  if node.buyCost ~= nil and (node.craftCost == nil or node.buyCost < node.craftCost) then
    node.defaultChoice = "buy"
  end
  local choice = S.choices[path]
  node.choice = (choice == "buy" or choice == "craft") and choice or node.defaultChoice
  node.cost = node.choice == "craft" and node.craftCost or node.buyCost
  if node.buyCost == nil and node.craftCost == nil then node.flag = "noprice" end
  return node
end

-- Actual pass: walk the market tree's decisions with the inventory pool.
-- Craft lines take owned items from the pool first (never at the root), craft the
-- rest, and put craft surplus back into the pool so later lines reuse it. Buy lines
-- add their full need to raw and leave the pool alone (the shopping list deducts).
local function walkActual(S, W, m, needed, isRoot)
  local a = { itemID = m.itemID, path = m.path, depth = m.depth, needed = needed,
              recipeID = m.recipeID, crafter = m.crafter, guildies = m.guildies,
              buyUnit = m.buyUnit, buyCost = (S.prices:buyCost(m.itemID, needed)),
              choice = m.choice, defaultChoice = m.defaultChoice, flag = m.flag,
              owned = 0, toMake = needed, crafts = 0, leftover = 0, children = {} }
  local item = m.itemID
  if m.choice ~= "craft" then
    W.raw[item] = (W.raw[item] or 0) + needed
    a.cost = a.buyCost
    return a
  end

  local pool = W.pool
  local owned = 0
  if not isRoot then
    owned = math.min(pool[item] or 0, needed)
    if owned > 0 then pool[item] = pool[item] - owned end
  end
  local recipe = S.db.recipes[m.recipeID]
  local made = recipe.output.min or 1
  a.owned = owned
  a.toMake = needed - owned
  a.crafts = math.ceil(a.toMake / made)
  a.leftover = a.crafts * made - a.toMake
  a.craftCost = 0
  if a.crafts > 0 then
    for i, mc in ipairs(m.children) do
      local c = walkActual(S, W, mc, recipe.slots[i].quantity * a.crafts, false)
      a.children[i] = c
      a.craftCost = addCost(a.craftCost, c.cost)
    end
  end
  if a.leftover > 0 then
    pool[item] = (pool[item] or 0) + a.leftover
    W.produced[item] = (W.produced[item] or 0) + a.leftover
  end
  a.cost = a.craftCost
  return a
end

function ChainSolver.solve(args)
  local S = {
    db = args.db, ctx = args.ctx, prices = args.prices,
    choices = args.choices or {}, crafterChoices = args.crafterChoices or {},
    maxDepth = args.maxDepth or DEFAULT_MAX_DEPTH,
  }
  local q = tonumber(args.quantity) or 1
  local needed = math.max(1, math.floor(q))
  local market = buildRoot(S, args.recipeID, needed)

  -- Full chain for the Profit panel: the market decisions with in-chain leftover
  -- reuse but no inventory (profit always uses full market cost), and the product
  -- always crafted, even when buying it is cheaper.
  local crafted = market
  if market.choice ~= "craft" then
    crafted = {}
    for k, v in pairs(market) do crafted[k] = v end
    crafted.choice = "craft"
  end
  local full = walkActual(S, { pool = {}, raw = {}, produced = {} }, crafted, needed, true)

  local W = { pool = {}, raw = {}, produced = args.produced or {} }
  for id, n in pairs(args.inventory or {}) do W.pool[id] = n end
  local actual = walkActual(S, W, market, needed, true)

  local leftovers = {}
  for id, n in pairs(W.produced) do
    local v = math.min(W.pool[id] or 0, n)
    if v > 0 then leftovers[id] = v end
  end
  return { market = market, full = full, actual = actual, raw = W.raw, leftovers = leftovers,
           remaining = W.pool, produced = W.produced }
end
