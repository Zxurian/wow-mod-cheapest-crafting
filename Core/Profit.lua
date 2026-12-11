-- Profit panel numbers. Pure Lua: no WoW API calls.
-- Always uses the market tree (full market cost), never the inventory pass:
-- owning materials must not make an unprofitable craft look profitable.
local _, ns = ...

local Profit = {}
ns.Profit = Profit

local AH_CUT_KEEP = 0.95

-- marketRoot: result.market from ChainSolver.solve; recipe: db.recipes[id];
-- sellUnit: copper|nil (AH price of one product).
function Profit.compute(marketRoot, recipe, sellUnit)
  local baseCost = 0
  for _, c in ipairs(marketRoot.children or {}) do
    if baseCost == nil or c.buyCost == nil then baseCost = nil else baseCost = baseCost + c.buyCost end
  end
  local full = marketRoot.craftCost
  local quantityMade = marketRoot.crafts * recipe.output.min
  local sellTotal = sellUnit ~= nil and sellUnit * quantityMade or nil
  local sellAfterCut = sellTotal ~= nil and math.floor(sellTotal * AH_CUT_KEEP) or nil
  local saved, profit
  if baseCost ~= nil and full ~= nil then saved = baseCost - full end
  if sellAfterCut ~= nil and full ~= nil then profit = sellAfterCut - full end
  return { baseCost = baseCost, fullChainCost = full, saved = saved, quantityMade = quantityMade,
           sellUnit = sellUnit, sellTotal = sellTotal, sellAfterCut = sellAfterCut, profit = profit }
end
