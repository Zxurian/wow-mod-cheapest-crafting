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

-- a = { global, charKey, faction, inventory, adapter, now }
-- Returns { ctx, ps, planned, list, steps, obs, pending }.
function Session.compute(a)
  local global = a.global
  local ctx = Session.context(global, a.charKey)
  local ps = Session.prices(global, a.faction, a.adapter, a.now)
  local planned = ns.Planner.solveAll(global.store, global, ctx, ps, a.inventory or {})
  local list = ns.ShoppingList.build(planned, ps, { now = a.now() })
  local steps = ns.Tasks.generate(planned, ctx)
  local obs = ns.Obs.forTasks(global)
  local pending = ns.Tasks.pendingFor(steps, obs, global.overrides, a.charKey)
  return { ctx = ctx, ps = ps, planned = planned, list = list, steps = steps, obs = obs, pending = pending }
end

-- a = { global, charKey, faction, inventory, adapter, now, recipeID, quantity, choices, crafterChoices }
-- Returns { result, profit, sell = { unit, source, age } }. Profit always uses the
-- full chain (market decisions, no inventory).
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
  return { result = result, profit = ns.Profit.compute(result.full, recipe, unit), sell = sell }
end

-- Adds (or adds to) a plan. Observations and manual ticks made while no plan was
-- active are cleared first, so earlier crafts and mail don't pre-tick new steps.
function Session.addPlan(global, recipeID, quantity, choices, crafterChoices, owner, now)
  ns.Obs.resetIfIdle(global)
  return ns.Plans.add(global.store, recipeID, quantity, choices, crafterChoices, owner, now)
end
