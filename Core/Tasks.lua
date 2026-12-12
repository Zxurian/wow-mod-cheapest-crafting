-- Task list: generation from a solved plan, merging plans, progress and readiness.
-- Pure Lua: no WoW API calls.
--
--   step = { id, kind ("buy"|"mail"|"craft"|"await"), char, itemID, recipeID, quantity, crafts, inputs,
--            perCraft, from, to, depth, phase, plans = { planID, ... }, after = { stepID, ... },
--            uses = { [recipeID] = perCraft }|nil }
--   quantity: items (for crafts, the items needed; crafts * perCraft can be more).
--   after: steps that must be done first (the items aren't there before).
--   inputs (craft steps): { [itemID] = per craft }, for the shortage check.
--   uses (buy steps): the buyer's own crafts that consume the item, so progress
--   counts consumed items and a buy step doesn't un-tick once its items are used.
--   ids (stable, so manual ticks survive):
--     "buy:<char>:<itemID>"  "mail:<from>><to>:<itemID>"  "craft:<char>:<recipeID>"
--     "await:<from>><to>:<itemID>"
--   step.char: who acts — buyer, sender (mail), crafter, receiver (await).
--
--   obs = { counts = {[char]={[itemID]=n}} (bags only), bank = {[char]={[itemID]=n}},
--           sent = {[from]={[to]={[itemID]=n}}}, received = {[char]={[from]={[itemID]=n}}},
--           crafted = {[char]={[recipeID]=n}} }
local _, ns = ...

local Tasks = {}
ns.Tasks = Tasks

-- Sort phases within one depth: buys, mails into crafters, crafts, then mails/awaits back.
local PHASE_BUY, PHASE_IN, PHASE_CRAFT, PHASE_BACK = 0, 1, 2, 3

local function union(list, more)
  for _, v in ipairs(more or {}) do
    local seen = false
    for _, x in ipairs(list) do if x == v then seen = true break end end
    if not seen then list[#list + 1] = v end
  end
  return list
end

-- Buys first (by item), then deepest first, then phase.
function Tasks.sort(list)
  table.sort(list, function(a, b)
    local abuy, bbuy = a.kind == "buy", b.kind == "buy"
    if abuy ~= bbuy then return abuy end
    if abuy then
      if a.itemID ~= b.itemID then return a.itemID < b.itemID end
      return a.id < b.id
    end
    if a.depth ~= b.depth then return a.depth > b.depth end
    if a.phase ~= b.phase then return a.phase < b.phase end
    return a.id < b.id
  end)
  return list
end

-- planned: Planner.solveAll result (usually one plan); ctx: Session.context.
-- step.plans holds plan.id (plan.recipeID when the plan has no id).
function Tasks.generate(planned, ctx)
  local list, byId = {}, {}
  local guildies = ctx.guildies or {}

  local function add(id, proto, qty, crafts, depth, phase, planID, after)
    local s = byId[id]
    if not s then
      s = proto
      s.id, s.quantity, s.depth, s.phase, s.plans, s.after = id, 0, depth, phase, {}, {}
      byId[id] = s
      list[#list + 1] = s
    end
    s.quantity = s.quantity + qty
    if crafts then s.crafts = (s.crafts or 0) + crafts end
    if depth > s.depth then s.depth = depth end
    union(s.plans, { planID })
    union(s.after, after)
    return s
  end

  -- Move qty of item from one character to another: mail from an owned character,
  -- "await" from a guildie. Returns the step's id, or nil when nothing moves.
  local function deliver(from, to, item, qty, depth, phase, planID, after)
    if from == to or qty <= 0 then return nil end
    local s
    if guildies[from] then
      s = add("await:" .. from .. ">" .. to .. ":" .. item,
              { kind = "await", char = to, from = from, to = to, itemID = item }, qty, nil, depth, phase, planID, after)
    else
      s = add("mail:" .. from .. ">" .. to .. ":" .. item,
              { kind = "mail", char = from, from = from, to = to, itemID = item }, qty, nil, depth, phase, planID, after)
    end
    return s.id
  end

  -- Craft surplus by item: { { char, n, stepID }, ... } in the order it was made. The
  -- solver's pool doesn't track location; owned items are attributed to these
  -- leftovers first, the rest to the current character's inventory (always feasible).
  local spare = {}

  -- Returns the ids of the steps after which holder has the node's items.
  local function walk(node, holder, owner, planID, parent)
    local item = node.itemID
    if node.choice ~= "craft" then
      local step = add("buy:" .. owner .. ":" .. item, { kind = "buy", char = owner, itemID = item },
                       node.needed, nil, node.depth, PHASE_BUY, planID)
      if parent and parent.crafter == owner and parent.crafts > 0 then
        step.uses = step.uses or {}
        step.uses[parent.recipeID] = node.needed / parent.crafts
      end
      local mail = deliver(owner, holder, item, node.needed, node.depth, PHASE_IN, planID, { step.id })
      return { mail or step.id }
    end

    local ready = {}
    local need = node.owned or 0
    for _, entry in ipairs(spare[item] or {}) do
      if need <= 0 then break end
      local take = math.min(entry.n, need)
      if take > 0 then
        entry.n = entry.n - take
        need = need - take
        local id = deliver(entry.char, holder, item, take, node.depth, PHASE_IN, planID, { entry.stepID })
        union(ready, { id or entry.stepID })
      end
    end
    if need > 0 then
      local id = deliver(ctx.current, holder, item, need, node.depth, PHASE_IN, planID)
      if id then union(ready, { id }) end
    end

    if (node.crafts or 0) > 0 then
      local crafter = node.crafter
      local inputs = {}
      for _, c in ipairs(node.children or {}) do union(inputs, walk(c, crafter, owner, planID, node)) end
      local made
      if not guildies[crafter] then
        local craft = add("craft:" .. crafter .. ":" .. node.recipeID,
                          { kind = "craft", char = crafter, recipeID = node.recipeID, itemID = item,
                            perCraft = (node.toMake + (node.leftover or 0)) / node.crafts, inputs = {} },
                          node.toMake, node.crafts, node.depth, PHASE_CRAFT, planID, inputs)
        if not next(craft.inputs) then
          for _, c in ipairs(node.children or {}) do craft.inputs[c.itemID] = c.needed / node.crafts end
        end
        made = { craft.id }
      else
        made = inputs   -- a guildie crafts once the inputs reach them
      end
      local back = deliver(crafter, holder, item, node.toMake, node.depth, PHASE_BACK, planID, made)
      union(ready, back and { back } or made)
      if (node.leftover or 0) > 0 then
        spare[item] = spare[item] or {}
        table.insert(spare[item], { char = crafter, n = node.leftover, stepID = made[1] })
      end
    end
    return ready
  end

  for _, s in ipairs(planned.solved or {}) do
    local owner = s.plan.owner or ctx.current
    walk(s.result.actual, owner, owner, s.plan.id or s.plan.recipeID)
  end
  return Tasks.sort(list)
end

local function copyStep(s)
  local c = {}
  for k, v in pairs(s) do c[k] = v end
  c.plans = union({}, s.plans)
  c.after = union({}, s.after)
  for _, k in ipairs({ "uses", "inputs" }) do
    if s[k] then
      c[k] = {}
      for id, v in pairs(s[k]) do c[k][id] = v end
    end
  end
  return c
end

-- One list from every plan's frozen steps: steps with the same id are merged
-- (quantities and crafts added up).
function Tasks.merge(plans)
  local list, byId = {}, {}
  for _, plan in ipairs(plans) do
    for _, s in ipairs(plan.steps or {}) do
      local m = byId[s.id]
      if not m then
        m = copyStep(s)
        byId[s.id] = m
        list[#list + 1] = m
      else
        m.quantity = m.quantity + s.quantity
        if s.crafts then m.crafts = (m.crafts or 0) + s.crafts end
        if s.depth > m.depth then m.depth = s.depth end
        union(m.plans, s.plans)
        union(m.after, s.after)
        for k, v in pairs(s.uses or {}) do
          m.uses = m.uses or {}
          m.uses[k] = v
        end
      end
    end
  end
  return Tasks.sort(list)
end

local function get(t, ...)
  for i = 1, select("#", ...) do
    if type(t) ~= "table" then return 0 end
    t = t[select(i, ...)]
  end
  return t or 0
end

-- Returns have, done, target (all in items). Buy steps count the buyer's bags only:
-- items in the bank still have to be fetched.
function Tasks.progress(step, obs)
  obs = obs or {}
  local have, target, done = 0, step.quantity, nil
  if step.kind == "buy" then
    have = get(obs.counts, step.char, step.itemID)
    for _, byItem in pairs((obs.sent and obs.sent[step.char]) or {}) do
      have = have + (byItem[step.itemID] or 0)
    end
    for recipeID, perCraft in pairs(step.uses or {}) do
      have = have + get(obs.crafted, step.char, recipeID) * perCraft
    end
  elseif step.kind == "mail" then
    have = get(obs.sent, step.from, step.to, step.itemID)
  elseif step.kind == "craft" then
    local crafted = get(obs.crafted, step.char, step.recipeID)
    local per = step.perCraft or ((step.crafts or 0) > 0 and step.quantity / step.crafts) or 1
    have = crafted * per
    done = crafted >= (step.crafts or 0)
  elseif step.kind == "await" then
    have = get(obs.received, step.to, step.from, step.itemID)
  end
  have = math.floor(have)
  if done == nil then done = have >= (target or 0) end
  return have, done, target
end

-- How many of the step's item its character has in the bank (as last seen).
function Tasks.inBank(step, obs)
  if step.itemID == nil then return 0 end
  return get(obs and obs.bank, step.char, step.itemID)
end

-- What a buy step still has to buy: its quantity less what is in the bags (or
-- already passed on / used) and in the bank. Bank items only need fetching.
function Tasks.toBuy(step, obs)
  local have = Tasks.progress(step, obs)
  return math.max(0, step.quantity - have - Tasks.inBank(step, obs))
end

-- latched = { [stepID] = true }: steps met once stay ticked (crafting uses up their
-- items). A manual tick or untick (overrides) wins over both.
function Tasks.isDone(step, obs, overrides, latched)
  if overrides and overrides[step.id] ~= nil then return overrides[step.id] end
  if latched and latched[step.id] then return true end
  local _, done = Tasks.progress(step, obs)
  return done
end

-- Latches every step met now (not ticked by hand).
function Tasks.latch(steps, obs, overrides, latched)
  for _, s in ipairs(steps) do
    if not (overrides and overrides[s.id] ~= nil) and not latched[s.id] and select(2, Tasks.progress(s, obs)) then
      latched[s.id] = true
    end
  end
  return latched
end

-- The Task List columns for a step: required (its quantity), onHand (its character's
-- bags), bank (its character's bank), alts (every other character's bags + bank) and
-- altsBy = { { char, bags, bank }, ... } by name, characters holding some only.
function Tasks.columns(step, obs)
  obs = obs or {}
  local item, me = step.itemID, step.char
  local out = { required = step.quantity, onHand = get(obs.counts, me, item), bank = get(obs.bank, me, item),
                alts = 0, altsBy = {} }
  local chars = {}
  for _, t in ipairs({ obs.counts or {}, obs.bank or {} }) do
    for char in pairs(t) do if char ~= me then chars[char] = true end end
  end
  for char in pairs(chars) do
    local bags, bank = get(obs.counts, char, item), get(obs.bank, char, item)
    if bags + bank > 0 then
      out.altsBy[#out.altsBy + 1] = { char = char, bags = bags, bank = bank }
      out.alts = out.alts + bags + bank
    end
  end
  table.sort(out.altsBy, function(a, b) return a.char < b.char end)
  return out
end

-- Whether every step this one waits on is done. byId = { [id] = step }.
-- Returns ready, { step not done yet, ... }.
function Tasks.ready(step, byId, obs, overrides, latched)
  local waiting = {}
  for _, id in ipairs(step.after or {}) do
    local before = byId[id]
    if before and not Tasks.isDone(before, obs, overrides, latched) then waiting[#waiting + 1] = before end
  end
  return #waiting == 0, waiting
end

-- An open craft step's inputs against its crafter's bags:
-- { { itemID, remaining (crafts left), have, need }, ... } by itemID, whether all are
-- there, and the crafts left.
local function stockOf(s, obs)
  local remaining = math.max(0, (s.crafts or 0) - get(obs.crafted, s.char, s.recipeID))
  local items, rows, full = {}, {}, true
  for itemID in pairs(s.inputs) do items[#items + 1] = itemID end
  table.sort(items)
  for _, itemID in ipairs(items) do
    local need = math.ceil(remaining * s.inputs[itemID] - 1e-9)
    local have = get(obs.counts, s.char, itemID)
    if have < need then full = false end
    rows[#rows + 1] = { itemID = itemID, remaining = remaining, have = have, need = need }
  end
  return rows, full, remaining
end

-- For a work order's Craft button: rows, whether the bags hold everything, crafts left.
-- A step saved without inputs returns nil.
function Tasks.bagStock(step, obs)
  if step.kind ~= "craft" or step.inputs == nil then return nil end
  return stockOf(step, obs)
end

local function openCraft(s, obs, overrides, latched)
  return s.kind == "craft" and s.inputs ~= nil and not Tasks.isDone(s, obs, overrides, latched)
end

-- stocked = { [stepID] = true }: open crafts whose crafter's bags have held everything
-- their remaining crafts need at least once (a crafter's snapshot from before the mail
-- was taken, or materials still in the bank, are not a shortage).
function Tasks.stock(steps, obs, overrides, latched, stocked)
  for _, s in ipairs(steps) do
    if not stocked[s.id] and openCraft(s, obs, overrides, latched) and select(2, stockOf(s, obs)) then
      stocked[s.id] = true
    end
  end
  return stocked
end

-- Open, stocked crafts whose materials are no longer all in the crafter's bags. Steps
-- saved without inputs are skipped. Returns { { step, itemID, remaining, have, need }, ... }
-- in step order.
function Tasks.shortages(steps, byId, obs, overrides, latched, stocked)
  local out = {}
  for _, s in ipairs(steps) do
    if stocked and stocked[s.id] and openCraft(s, obs, overrides, latched)
      and Tasks.ready(s, byId, obs, overrides, latched) then
      for _, row in ipairs((stockOf(s, obs))) do
        if row.have < row.need then
          row.step = s
          out[#out + 1] = row
        end
      end
    end
  end
  return out
end

function Tasks.index(steps)
  local byId = {}
  for _, s in ipairs(steps) do byId[s.id] = s end
  return byId
end

function Tasks.pendingFor(steps, obs, overrides, char, latched)
  local n = 0
  for _, s in ipairs(steps) do
    if s.char == char and not Tasks.isDone(s, obs, overrides, latched) then n = n + 1 end
  end
  return n
end
