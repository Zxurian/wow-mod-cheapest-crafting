-- Task observations: what was sent, received and crafted. Pure Lua: no WoW API calls.
--   obs = { sent = {[from]={[to]={[itemID]=n}}}, received = {[char]={[from]={[itemID]=n}}},
--           crafted = {[char]={[recipeID]=n}} }
-- Tasks.progress reads these plus counts (Obs.forTasks).
local _, ns = ...

local Obs = {}
ns.Obs = Obs

function Obs.new()
  return { sent = {}, received = {}, crafted = {} }
end

local function bump(t, n, ...)
  local keys = { ... }
  for i = 1, #keys - 1 do
    local k = keys[i]
    t[k] = t[k] or {}
    t = t[k]
  end
  local last = keys[#keys]
  t[last] = (t[last] or 0) + n
end

function Obs.addSent(obs, from, to, itemID, n)
  bump(obs.sent, n, from, to, itemID)
end

function Obs.addReceived(obs, char, from, itemID, n)
  bump(obs.received, n, char, from, itemID)
end

function Obs.addCrafted(obs, char, recipeID, n)
  bump(obs.crafted, n, char, recipeID)
end

-- pending = { to = charKey, items = { [itemID] = n } } captured when Send was pressed.
function Obs.commitMail(obs, from, pending)
  if pending == nil or pending.to == nil then return end
  for itemID, n in pairs(pending.items or {}) do Obs.addSent(obs, from, pending.to, itemID, n) end
end

-- A spell cast is a craft when its ID is a recorded recipe ID.
function Obs.onSpell(obs, recipes, char, spellID)
  if spellID ~= nil and recipes and recipes[spellID] then
    Obs.addCrafted(obs, char, spellID, 1)
    return true
  end
  return false
end

function Obs.forTasks(global)
  local o = global.obs or Obs.new()
  local counts = {}
  for charKey, c in pairs(global.chars or {}) do counts[charKey] = c.counts or {} end
  return { counts = counts, sent = o.sent, received = o.received, crafted = o.crafted }
end

-- Observations only mean something against active plans: clear them (and manual
-- overrides) once the last plan is gone.
function Obs.resetIfIdle(global)
  if next(global.store.plans) ~= nil then return false end
  global.obs = Obs.new()
  global.overrides = {}
  return true
end
