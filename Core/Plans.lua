-- Plan store: one plan per recipe, kept in creation order. Pure Lua: no WoW API calls.
--   store = { nextOrder = 1, plans = { [recipeID] = plan } }   (SavedVariables from Plan 2)
--   plan  = { recipeID, quantity, choices, crafterChoices, order, createdAt, owner }
local _, ns = ...

local Plans = {}
ns.Plans = Plans

function Plans.newStore()
  return { nextOrder = 1, plans = {} }
end

-- Adding a recipe that already has a plan adds to its quantity; the newest
-- buy/craft and crafter choices replace the old ones; order/createdAt/owner stay.
function Plans.add(store, recipeID, quantity, choices, crafterChoices, owner, now)
  local plan = store.plans[recipeID]
  if plan then
    plan.quantity = plan.quantity + quantity
    plan.choices = choices or {}
    plan.crafterChoices = crafterChoices or {}
    return plan
  end
  plan = { recipeID = recipeID, quantity = quantity, choices = choices or {},
           crafterChoices = crafterChoices or {}, order = store.nextOrder,
           createdAt = now, owner = owner }
  store.nextOrder = store.nextOrder + 1
  store.plans[recipeID] = plan
  return plan
end

function Plans.cancel(store, recipeID)
  if store.plans[recipeID] == nil then return false end
  store.plans[recipeID] = nil
  return true
end

function Plans.ordered(store)
  local out = {}
  for _, plan in pairs(store.plans) do out[#out + 1] = plan end
  table.sort(out, function(a, b) return a.order < b.order end)
  return out
end
