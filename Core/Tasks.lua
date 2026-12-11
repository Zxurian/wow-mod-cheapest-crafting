-- Task list: generation from solved plans, and progress. Pure Lua: no WoW API calls.
--
--   step = { id, kind ("buy"|"mail"|"craft"|"await"), char, itemID, recipeID, quantity, crafts,
--            from, to, depth, plans = { recipeID, ... }, uses = { [recipeID] = perCraft }|nil }
--   uses (buy steps): the buyer's own crafts that consume the item, so progress
--   counts consumed items and a buy step doesn't un-tick once its items are used.
--   ids (stable across regenerations so manual overrides survive):
--     "buy:<char>:<itemID>"  "mail:<from>><to>:<itemID>"  "craft:<char>:<recipeID>"
--     "await:<from>><to>:<itemID>"
--   step.char: who acts — buyer, sender (mail), crafter, receiver (await).
--
--   obs = { counts = {[char]={[itemID]=n}}, sent = {[from]={[to]={[itemID]=n}}},
--           received = {[char]={[from]={[itemID]=n}}}, crafted = {[char]={[recipeID]=n}} }
local _, ns = ...

local Tasks = {}
ns.Tasks = Tasks

-- Sort phases within one depth: mails into crafters, crafts, then mails/awaits back.
local PHASE_IN, PHASE_CRAFT, PHASE_BACK = 1, 2, 3

function Tasks.generate(planned, ctx)
  local list, byId, phase = {}, {}, {}
  local guildies = ctx.guildies or {}

  local function add(id, proto, qty, crafts, depth, ph, planID)
    local s = byId[id]
    if not s then
      s = proto
      s.id, s.quantity, s.depth, s.plans = id, 0, depth, {}
      byId[id] = s
      list[#list + 1] = s
      phase[s] = ph
    end
    s.quantity = s.quantity + qty
    if crafts then s.crafts = (s.crafts or 0) + crafts end
    if depth > s.depth then s.depth = depth end
    local seen = false
    for _, p in ipairs(s.plans) do if p == planID then seen = true end end
    if not seen then s.plans[#s.plans + 1] = planID end
    return s
  end

  -- Move qty of item from one character to another: mail from an owned character,
  -- "await" from a guildie.
  local function deliver(from, to, item, qty, depth, ph, planID)
    if from == to or qty <= 0 then return end
    if guildies[from] then
      add("await:" .. from .. ">" .. to .. ":" .. item,
          { kind = "await", char = to, from = from, to = to, itemID = item }, qty, nil, depth, ph, planID)
    else
      add("mail:" .. from .. ">" .. to .. ":" .. item,
          { kind = "mail", char = from, from = from, to = to, itemID = item }, qty, nil, depth, ph, planID)
    end
  end

  -- Craft surplus by item: { { char, n }, ... } in the order it was made. The
  -- solver's pool doesn't track location; owned items are attributed to these
  -- leftovers first, the rest to the current character's inventory (always feasible).
  local spare = {}

  local function walk(node, holder, owner, planID, parent)
    local item = node.itemID
    if node.choice ~= "craft" then
      local step = add("buy:" .. owner .. ":" .. item, { kind = "buy", char = owner, itemID = item },
                       node.needed, nil, node.depth, 0, planID)
      -- Bought items the buyer crafts with themselves disappear from their bags;
      -- remember how many each craft uses so the buy step stays ticked.
      if parent and parent.crafter == owner and parent.crafts > 0 then
        step.uses = step.uses or {}
        step.uses[parent.recipeID] = node.needed / parent.crafts
      end
      deliver(owner, holder, item, node.needed, node.depth, PHASE_IN, planID)
      return
    end

    local need = node.owned or 0
    for _, entry in ipairs(spare[item] or {}) do
      if need <= 0 then break end
      local take = math.min(entry.n, need)
      if take > 0 then
        entry.n = entry.n - take
        need = need - take
        deliver(entry.char, holder, item, take, node.depth, PHASE_IN, planID)
      end
    end
    if need > 0 then deliver(ctx.current, holder, item, need, node.depth, PHASE_IN, planID) end

    if (node.crafts or 0) > 0 then
      local crafter = node.crafter
      for _, c in ipairs(node.children or {}) do walk(c, crafter, owner, planID, node) end
      if not guildies[crafter] then
        add("craft:" .. crafter .. ":" .. node.recipeID,
            { kind = "craft", char = crafter, recipeID = node.recipeID, itemID = item },
            node.toMake, node.crafts, node.depth, PHASE_CRAFT, planID)
      end
      deliver(crafter, holder, item, node.toMake, node.depth, PHASE_BACK, planID)
      if (node.leftover or 0) > 0 then
        spare[item] = spare[item] or {}
        table.insert(spare[item], { char = crafter, n = node.leftover })
      end
    end
  end

  for _, s in ipairs(planned.solved or {}) do
    local owner = s.plan.owner or ctx.current
    walk(s.result.actual, owner, owner, s.plan.recipeID)
  end

  table.sort(list, function(a, b)
    local abuy, bbuy = a.kind == "buy", b.kind == "buy"
    if abuy ~= bbuy then return abuy end
    if abuy then
      if a.itemID ~= b.itemID then return a.itemID < b.itemID end
      return a.id < b.id
    end
    if a.depth ~= b.depth then return a.depth > b.depth end
    if phase[a] ~= phase[b] then return phase[a] < phase[b] end
    return a.id < b.id
  end)
  return list
end

local function get(t, ...)
  for i = 1, select("#", ...) do
    if type(t) ~= "table" then return 0 end
    t = t[select(i, ...)]
  end
  return t or 0
end

-- Returns have, done.
function Tasks.progress(step, obs)
  obs = obs or {}
  local have, target = 0, step.quantity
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
    have = get(obs.crafted, step.char, step.recipeID)
    target = step.crafts
  elseif step.kind == "await" then
    have = get(obs.received, step.to, step.from, step.itemID)
  end
  return have, have >= (target or 0)
end

function Tasks.isDone(step, obs, overrides)
  if overrides and overrides[step.id] ~= nil then return overrides[step.id] end
  local _, done = Tasks.progress(step, obs)
  return done
end

function Tasks.pendingFor(steps, obs, overrides, char)
  local n = 0
  for _, s in ipairs(steps) do
    if s.char == char and not Tasks.isDone(s, obs, overrides) then n = n + 1 end
  end
  return n
end
