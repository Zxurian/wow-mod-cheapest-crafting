-- Solve every active plan against one shared inventory. Pure Lua: no WoW API calls.
-- Plans are solved in creation order; each actual pass starts from the previous
-- plan's remaining pool, so owned items go to older plans first.
local _, ns = ...

local Planner = {}
ns.Planner = Planner

-- Returns { solved = { { plan, result }, ... }, raw = {[itemID]=qty},
--           leftovers = {[itemID]=qty}, remaining = {[itemID]=n} }
function Planner.solveAll(store, db, ctx, prices, inventory)
  local pool = inventory or {}
  local produced = {}
  local raw = {}
  local solved = {}
  for _, plan in ipairs(ns.Plans.ordered(store)) do
    local planCtx = {}
    for k, v in pairs(ctx) do planCtx[k] = v end
    planCtx.current = plan.owner or ctx.current
    local result = ns.ChainSolver.solve{
      recipeID = plan.recipeID, quantity = plan.quantity, db = db, ctx = planCtx,
      prices = prices, inventory = pool, choices = plan.choices,
      crafterChoices = plan.crafterChoices, produced = produced,
    }
    solved[#solved + 1] = { plan = plan, result = result }
    for id, n in pairs(result.raw) do raw[id] = (raw[id] or 0) + n end
    pool = result.remaining
  end
  local remaining = {}
  for id, n in pairs(pool) do remaining[id] = n end
  local leftovers = {}
  for id, n in pairs(produced) do
    local v = math.min(remaining[id] or 0, n)
    if v > 0 then leftovers[id] = v end
  end
  return { solved = solved, raw = raw, leftovers = leftovers, remaining = remaining }
end
