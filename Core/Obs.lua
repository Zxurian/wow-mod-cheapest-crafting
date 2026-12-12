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

-- counts: bags only (char.counts); bank: char.bank (as last seen at the bank).
function Obs.forTasks(global)
  local o = global.obs or Obs.new()
  local counts, bank = {}, {}
  for charKey, c in pairs(global.chars or {}) do
    counts[charKey] = c.counts or {}
    bank[charKey] = c.bank or {}
  end
  return { counts = counts, bank = bank, sent = o.sent, received = o.received, crafted = o.crafted }
end

local function take(t, n, ...)
  local keys = { ... }
  for i = 1, #keys - 1 do
    t = t[keys[i]]
    if t == nil then return end
  end
  local last = keys[#keys]
  if t[last] == nil then return end
  local left = t[last] - n
  t[last] = left > 0 and left or nil
end

-- A finished (or removed) plan uses up the mail, receipts and crafts its steps
-- counted, so they don't tick the steps of the plans still open.
function Obs.consume(obs, steps)
  for _, s in ipairs(steps or {}) do
    if s.kind == "mail" then
      take(obs.sent, s.quantity, s.from, s.to, s.itemID)
    elseif s.kind == "await" then
      take(obs.received, s.quantity, s.to, s.from, s.itemID)
    elseif s.kind == "craft" then
      take(obs.crafted, s.crafts or 0, s.char, s.recipeID)
    end
  end
end

-- Observations only mean something against active plans: clear them (and manual
-- overrides) once the last plan is gone.
function Obs.resetIfIdle(global)
  if next(global.store.plans) ~= nil then return false end
  global.obs = Obs.new()
  global.overrides = {}
  global.latched = {}
  global.stocked = {}
  return true
end

-- Inbox takes are confirmed by the bags: the request alone may fail (bags full).
--   pending = { [itemID] = { before = bagCount, entries = { { from, n }, ... } } }
-- expectReceipt records a requested take; before is the bag count at the first request.
function Obs.expectReceipt(pending, itemID, bagCount, from, n)
  local p = pending[itemID]
  if not p then
    p = { before = bagCount, entries = {} }
    pending[itemID] = p
  end
  p.entries[#p.entries + 1] = { from = from, n = n }
  return pending
end

-- counts = { [itemID] = bag count now }. Records what arrived, in request order, and
-- returns what is still waiting.
function Obs.settleReceipts(obs, char, pending, counts)
  local left = {}
  for itemID, p in pairs(pending) do
    local gained = math.max(0, (counts[itemID] or 0) - p.before)
    local rest = {}
    for _, e in ipairs(p.entries) do
      local take = math.min(gained, e.n)
      if take > 0 then
        Obs.addReceived(obs, char, e.from, itemID, take)
        gained = gained - take
      end
      if e.n - take > 0 then rest[#rest + 1] = { from = e.from, n = e.n - take } end
    end
    if #rest > 0 then
      left[itemID] = { before = math.max(p.before, counts[itemID] or 0), entries = rest }
    end
  end
  return left
end
