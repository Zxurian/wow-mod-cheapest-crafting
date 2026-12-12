-- Saved data shape, character keys and name normalization. Pure Lua: no WoW API calls.
--
-- global (account-wide, AceDB db.global):
--   { schema = 1, lastSeenVersion,
--     recipes, known, items,                     -- RecipeDB shapes
--     chars = { [charKey] = { professions = { [name] = { skill } }, faction, counts = { [itemID] = n } (bags),
--                          bank = { [itemID] = n }, countsAt } },
--     vendors = { [itemID] = { [vendorName] = vendorRecord } },
--     scrapes, store = Plans.newStore(), obs = Obs.new(), overrides, latched = { [stepID] = true } (met once),
--     stocked = { [stepID] = true } (craft whose bags once held all it needs),
--     includedProfessions, seenCharProfs = { [charKey] = { [prof] = true } },
--     guildies = { [charKey] = { [prof] = true } } }
local _, ns = ...

local DB = {}
ns.DB = DB

DB.SCHEMA = 1

DB.PROFILE_DEFAULTS = {
  priceSource = "auto", priceGuardPct = 5, confirmNeedsClick = false, showChangelog = true,
  minimap = { angle = 225, hide = false },
  -- attached: beside the profession window; otherwise { point, relPoint, x, y } on UIParent.
  window = { attached = true },
}

local function hasText(s) return s ~= nil and s ~= "" end

-- The realm part of character keys: the normalized realm name, else the display name
-- without spaces or dashes (what normalizing does), else nil.
function DB.realmName(normalized, display)
  if hasText(normalized) then return normalized end
  if hasText(display) then
    local r = display:gsub("[%s%-]", "")
    if r ~= "" then return r end
  end
  return nil
end

-- "Name-Realm"; just "Name" when the realm is unknown (never "Name-").
function DB.charKey(name, realm)
  if not hasText(realm) then return name end
  return name .. "-" .. realm
end

-- The current character's key. p = { name, surname, realm, regional }.
-- regional: the client uses regionally unique "First Last" names (WoW: Forever,
-- RegionalUniqueNamesEnabled) and realms are only rulesets, so the key is the full
-- name, as AceDB does. Otherwise "Name-Realm".
function DB.playerKey(p)
  if p.regional then
    if hasText(p.surname) then return p.name .. " " .. p.surname end
    return p.name
  end
  return DB.charKey(p.name, p.realm)
end

-- A typed or reported character name as a key; nil/"" -> nil.
-- regional: whitespace tidied, no realm added. Otherwise "Bob" -> "Bob-Realm",
-- "Bob-Other" stays, a dangling "-" is dropped.
function DB.normalizeName(name, realm, regional)
  if name == nil then return nil end
  name = tostring(name):match("^%s*(.-)%s*$"):gsub("%s+", " ")
  if regional then
    name = name:gsub("%-+$", "")
    if name == "" then return nil end
    return name
  end
  name = name:gsub("%-+$", "")
  if name == "" then return nil end
  if name:find("-", 1, true) then return name end
  return DB.charKey(name, realm)
end

local TABLES = { "recipes", "known", "items", "chars", "vendors", "scrapes", "overrides", "latched", "stocked",
                 "includedProfessions", "seenCharProfs", "guildies" }

-- Fills every missing field; never overwrites an existing value.
function DB.ensure(global)
  for _, k in ipairs(TABLES) do
    if global[k] == nil then global[k] = {} end
  end
  if global.store == nil then global.store = ns.Plans.newStore() end
  ns.Plans.migrate(global.store)
  if global.obs == nil then global.obs = ns.Obs.new() end
  global.schema = DB.SCHEMA
  return global
end

function DB.ensureChar(global, charKey)
  local c = global.chars[charKey]
  if c == nil then
    c = { professions = {}, counts = {} }
    global.chars[charKey] = c
  end
  return c
end

-- normalizeName, then the matching key of an owned character or guildie when one
-- matches ignoring case (players type "alt" for "Alt"). With regional names a bare
-- first name also matches when exactly one known character has it. Otherwise the
-- normalized name.
function DB.canonicalName(global, name, realm, regional)
  local key = DB.normalizeName(name, realm, regional)
  if key == nil then return nil end
  local lower = key:lower()
  local sources = { global.chars or {}, global.guildies or {} }
  for _, t in ipairs(sources) do
    for k in pairs(t) do
      if k:lower() == lower then return k end
    end
  end
  if regional and not key:find(" ", 1, true) then
    local found, count = nil, 0
    for _, t in ipairs(sources) do
      for k in pairs(t) do
        if (k:match("^(%S+)") or ""):lower() == lower and k ~= found then
          found, count = k, count + 1
        end
      end
    end
    if count == 1 then return found end
  end
  return key
end

-- Moves keys in t from `from` to `to` (one level). A value already under `to` wins
-- unless merge(old, new) combines them.
local function moveKey(t, from, to, merge)
  if type(t) ~= "table" or t[from] == nil then return end
  if t[to] == nil then
    t[to] = t[from]
  elseif merge then
    t[to] = merge(t[from], t[to])
  end
  t[from] = nil
end

local function mergeTables(old, new)
  for k, v in pairs(old) do
    if new[k] == nil then new[k] = v end
  end
  return new
end

local function mergeCounts(old, new)
  for k, v in pairs(old) do
    if type(v) == "table" and type(new[k]) == "table" then
      mergeCounts(v, new[k])
    elseif type(v) == "number" then
      new[k] = (new[k] or 0) + v
    elseif new[k] == nil then
      new[k] = v
    end
  end
  return new
end

local function escapePattern(s)
  return (s:gsub("[%^%$%(%)%%%.%[%]%*%+%-%?]", "%%%0"))
end

-- Renames a character key everywhere it is stored.
function DB.renameChar(global, from, to)
  -- Step and override ids name characters between ":" / ">" separators.
  local pat = "([:>])" .. escapePattern(from) .. "([:>])"
  local repl = "%1" .. to:gsub("%%", "%%%%") .. "%2"
  local function renameId(id) return (id:gsub(pat, repl)) end
  moveKey(global.chars, from, to)
  moveKey(global.seenCharProfs, from, to, mergeTables)
  for _, chars in pairs(global.known or {}) do moveKey(chars, from, to) end
  for _, plan in pairs((global.store and global.store.plans) or {}) do
    if plan.owner == from then plan.owner = to end
    for path, who in pairs(plan.crafterChoices or {}) do
      if who == from then plan.crafterChoices[path] = to end
    end
    for _, step in ipairs(plan.steps or {}) do
      for _, field in ipairs({ "char", "from", "to" }) do
        if step[field] == from then step[field] = to end
      end
      step.id = renameId(step.id)
      for i, id in ipairs(step.after or {}) do step.after[i] = renameId(id) end
    end
    if plan.rootStep then plan.rootStep = renameId(plan.rootStep) end
  end
  local obs = global.obs or {}
  for _, field in ipairs({ "sent", "received" }) do
    local t = obs[field] or {}
    moveKey(t, from, to, mergeCounts)
    for _, inner in pairs(t) do moveKey(inner, from, to, mergeCounts) end
  end
  moveKey(obs.crafted or {}, from, to, mergeCounts)
  local renamed = {}
  for id, v in pairs(global.overrides or {}) do renamed[renameId(id)] = v end
  global.overrides = renamed
end

-- Earlier versions saved characters as "Name-" (no realm) or, on regional-name
-- clients, as "Name-Realm" / "Name". Moves that data to the correct key. On realm
-- clients only "Name-" is repaired (other "Name-Realm" keys are other characters).
-- Returns whether anything was repaired.
function DB.repairCharKey(global, name, key, regional)
  local stale = {}
  for k in pairs(global.chars) do
    if k ~= key then
      local old = k == name .. "-"
        or (regional and (k == name or k:sub(1, #name + 1) == name .. "-"))
      if old then stale[#stale + 1] = k end
    end
  end
  table.sort(stale)
  for _, k in ipairs(stale) do DB.renameChar(global, k, key) end
  return #stale > 0
end
