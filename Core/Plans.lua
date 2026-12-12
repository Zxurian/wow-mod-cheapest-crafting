-- Plan store: every "Add to Task List" is its own plan, kept in creation order.
-- Pure Lua: no WoW API calls.
--   store = { nextOrder = 1, plans = { [id] = plan } }
--   plan  = { id, recipeID, quantity, choices, crafterChoices, order, createdAt, owner,
--             steps, reserved, rootStep, rootCrafts }
--   steps/reserved/rootStep/rootCrafts are filled once by Session.freeze: a plan's
--   tasks are worked out when it is added and never recomputed, so later inventory
--   (on this or another character) can't change or remove them.
local _, ns = ...

local Plans = {}
ns.Plans = Plans

function Plans.newStore()
  return { nextOrder = 1, plans = {} }
end

function Plans.add(store, recipeID, quantity, choices, crafterChoices, owner, now)
  local id = store.nextOrder
  local plan = { id = id, recipeID = recipeID, quantity = quantity, choices = choices or {},
                 crafterChoices = crafterChoices or {}, order = id, createdAt = now, owner = owner }
  store.nextOrder = id + 1
  store.plans[id] = plan
  return plan
end

function Plans.cancel(store, id)
  if store.plans[id] == nil then return false end
  store.plans[id] = nil
  return true
end

function Plans.ordered(store)
  local out = {}
  for _, plan in pairs(store.plans) do out[#out + 1] = plan end
  table.sort(out, function(a, b) return a.order < b.order end)
  return out
end

-- Versions before 0.3.0 keyed plans by recipe ID and had no id field.
function Plans.migrate(store)
  local old = {}
  for k, plan in pairs(store.plans) do
    if plan.id == nil then old[#old + 1] = k end
  end
  for _, k in ipairs(old) do
    local plan = store.plans[k]
    store.plans[k] = nil
    plan.id = plan.order
    store.plans[plan.id] = plan
  end
  return #old > 0
end

-- Every recipe ID with an active plan (no duplicates).
function Plans.recipeIDs(store)
  local seen, out = {}, {}
  for _, plan in pairs(store.plans) do
    if not seen[plan.recipeID] then
      seen[plan.recipeID] = true
      out[#out + 1] = plan.recipeID
    end
  end
  table.sort(out)
  return out
end

-- The plans as one list of what is being made: plans of the same recipe and owner
-- added together, in the order first added.
--   { { recipeID, owner, quantity, ids = { planID, ... } }, ... }
function Plans.summary(store)
  local out, byKey = {}, {}
  for _, plan in ipairs(Plans.ordered(store)) do
    local key = plan.recipeID .. "|" .. tostring(plan.owner)
    local entry = byKey[key]
    if not entry then
      entry = { recipeID = plan.recipeID, owner = plan.owner, quantity = 0, ids = {} }
      byKey[key] = entry
      out[#out + 1] = entry
    end
    entry.quantity = entry.quantity + plan.quantity
    entry.ids[#entry.ids + 1] = plan.id
  end
  return out
end
