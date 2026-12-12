-- Everything a window needs, in one call. Pure Lua: no WoW API calls; Main.lua passes
-- in the saved data, the current character, inventory, price adapter and clock.
-- global serves as RecipeDB's db (it has recipes, known, chars, items).
local _, ns = ...

local Session = {}
ns.Session = Session

function Session.context(global, charKey)
  return { current = charKey, includedProfessions = global.includedProfessions, guildies = global.guildies }
end

function Session.prices(global, faction, adapter, now)
  return ns.PriceService.new{ vendor = ns.VendorDB.flatten(global.vendors, faction), scrapes = global.scrapes,
                              adapter = adapter, now = now }
end

local function sumOwned(node, out)
  if (node.owned or 0) > 0 then out[node.itemID] = (out[node.itemID] or 0) + node.owned end
  for _, c in ipairs(node.children or {}) do sumOwned(c, out) end
  return out
end

-- Works out a plan's tasks once, from its owner's inventory (a.inventory: bags +
-- bank) less what the other plans have already set aside, and stores them in the
-- plan. a = { charKey, faction, inventory, adapter, now }.
--   plan.reserved: items this plan counts on (owned, bought or crafted), so a later
--   plan doesn't count them as spare.
function Session.freeze(global, plan, a)
  local ctx = Session.context(global, plan.owner or a.charKey)
  local ps = Session.prices(global, a.faction, a.adapter, a.now)
  local pool = {}
  for id, n in pairs(a.inventory or {}) do pool[id] = n end
  for _, other in pairs(global.store.plans) do
    if other ~= plan then
      for id, n in pairs(other.reserved or {}) do
        if pool[id] then pool[id] = math.max(0, pool[id] - n) end
      end
    end
  end
  local id = plan.id or plan.recipeID
  local planned = ns.Planner.solveAll({ plans = { [id] = plan } }, global, ctx, ps, pool)
  plan.steps = ns.Tasks.generate(planned, ctx)
  local actual = planned.solved[1].result.actual
  local reserved = sumOwned(actual, {})
  for _, s in ipairs(plan.steps) do
    if s.kind == "buy" or s.kind == "craft" then
      reserved[s.itemID] = (reserved[s.itemID] or 0) + s.quantity
    end
  end
  plan.reserved = reserved
  -- A product cheaper to buy than to make is one buy step; the plan is done when bought.
  plan.rootBuy = actual.choice ~= "craft" or nil
  if plan.rootBuy then
    plan.rootStep = "buy:" .. ctx.current .. ":" .. actual.itemID
  else
    plan.rootStep = "craft:" .. ctx.current .. ":" .. plan.recipeID
  end
  plan.rootCrafts = actual.crafts
  return plan
end

-- Manual ticks of steps no plan has any more.
local function dropStaleOverrides(global)
  local live = {}
  for _, plan in pairs(global.store.plans) do
    for _, s in ipairs(plan.steps or {}) do live[s.id] = true end
  end
  for id in pairs(global.overrides) do
    if not live[id] then global.overrides[id] = nil end
  end
end

-- Removes a plan and the observations its steps used.
function Session.removePlan(global, id)
  local plan = global.store.plans[id]
  if not plan then return false end
  ns.Obs.consume(global.obs, plan.steps)
  ns.Plans.cancel(global.store, id)
  dropStaleOverrides(global)
  ns.Obs.resetIfIdle(global)
  return true
end

-- Plans whose final craft is done are removed with all their tasks, oldest first.
-- Returns the finished plans.
function Session.finishPlans(global)
  local finished = {}
  local obs
  for _, plan in ipairs(ns.Plans.ordered(global.store)) do
    if plan.steps and plan.rootBuy then
      obs = obs or ns.Obs.forTasks(global)
      for _, s in ipairs(plan.steps) do
        if s.id == plan.rootStep and select(2, ns.Tasks.progress(s, obs)) then
          Session.removePlan(global, plan.id)
          finished[#finished + 1] = plan
          break
        end
      end
    elseif plan.steps and plan.rootCrafts then
      local byChar = global.obs.crafted[plan.owner]
      local crafted = byChar and byChar[plan.recipeID] or 0
      if crafted >= plan.rootCrafts then
        Session.removePlan(global, plan.id)
        finished[#finished + 1] = plan
      end
    end
  end
  return finished
end

-- Shopping list from the open buy steps: what the tasks still need bought.
local function shopping(steps, obs, ps, now)
  local raw, remaining = {}, {}
  for _, s in ipairs(steps) do
    if s.kind == "buy" then
      local have = ns.Tasks.progress(s, obs) + ns.Tasks.inBank(s, obs)
      raw[s.itemID] = (raw[s.itemID] or 0) + s.quantity
      remaining[s.itemID] = (remaining[s.itemID] or 0) + math.min(have, s.quantity)
    end
  end
  return ns.ShoppingList.build({ raw = raw, remaining = remaining }, ps, { now = now })
end

-- a = { global, charKey, faction, inventory, adapter, now }
-- Plans saved by older versions get their tasks worked out here, once.
-- Returns { ctx, ps, list, steps, byId, obs, pending }.
function Session.compute(a)
  local global = a.global
  local ctx = Session.context(global, a.charKey)
  local ps = Session.prices(global, a.faction, a.adapter, a.now)
  local plans = ns.Plans.ordered(global.store)
  for _, plan in ipairs(plans) do
    if plan.steps == nil then Session.freeze(global, plan, a) end
  end
  local steps = ns.Tasks.merge(plans)
  local obs = ns.Obs.forTasks(global)
  local list = shopping(steps, obs, ps, a.now())
  local pending = ns.Tasks.pendingFor(steps, obs, global.overrides, a.charKey)
  return { ctx = ctx, ps = ps, list = list, steps = steps, byId = ns.Tasks.index(steps), obs = obs,
           pending = pending }
end

-- The Cheapest Build List: every bought item with what is owned, what is left to buy
-- and its price. Returns { rows = { { itemID, quantity, have, toBuy, unit, cost, source } },
-- total, unpriced }.
local function buildList(result, ps, inventory)
  local out = { rows = {}, total = 0, unpriced = 0 }
  for itemID, qty in pairs(result.raw or {}) do
    local have = math.min(qty, inventory[itemID] or 0)
    local toBuy = qty - have
    local cost, source = ps:buyCost(itemID, toBuy > 0 and toBuy or qty)
    local unit = ps:buyUnit(itemID)
    if toBuy == 0 then cost = 0 end
    out.rows[#out.rows + 1] = { itemID = itemID, quantity = qty, have = have, toBuy = toBuy,
                                unit = unit, cost = cost, source = source }
    if cost == nil then out.unpriced = out.unpriced + 1 else out.total = out.total + cost end
  end
  table.sort(out.rows, function(x, y) return x.itemID < y.itemID end)
  return out
end

-- a = { global, charKey, faction, inventory, adapter, now, recipeID, quantity, choices, crafterChoices }
-- Returns { result, profit, sell = { unit, source, age }, build, inventory }. Profit always uses
-- the full chain (market decisions, no inventory).
function Session.chain(a)
  local global = a.global
  local ctx = Session.context(global, a.charKey)
  local ps = Session.prices(global, a.faction, a.adapter, a.now)
  local recipe = global.recipes[a.recipeID]
  local result = ns.ChainSolver.solve{
    recipeID = a.recipeID, quantity = a.quantity, db = global, ctx = ctx, prices = ps,
    inventory = a.inventory or {}, choices = a.choices, crafterChoices = a.crafterChoices,
  }
  local unit, source, age = ps:ahUnit(recipe.output.itemID)
  local sell = { unit = unit, source = source, age = age }
  return { result = result, profit = ns.Profit.compute(result.full, recipe, unit), sell = sell,
           build = buildList(result, ps, a.inventory or {}), inventory = a.inventory or {} }
end

-- Adds a plan and, given a (see freeze), works out its tasks now. Observations and
-- manual ticks made while no plan was active are cleared first, so earlier crafts
-- and mail don't pre-tick new steps.
function Session.addPlan(global, recipeID, quantity, choices, crafterChoices, owner, now, a)
  ns.Obs.resetIfIdle(global)
  local plan = ns.Plans.add(global.store, recipeID, quantity, choices, crafterChoices, owner, now)
  if a then
    Session.freeze(global, plan, a)
    -- Steps this plan adds to now need more: hand ticks on them no longer hold.
    for _, s in ipairs(plan.steps) do global.overrides[s.id] = nil end
  end
  return plan
end
