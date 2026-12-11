-- Saved data shape, character keys and name normalization. Pure Lua: no WoW API calls.
--
-- global (account-wide, AceDB db.global):
--   { schema = 1, lastSeenVersion,
--     recipes, known, items,                     -- RecipeDB shapes
--     chars = { [charKey] = { professions = { [name] = { skill } }, faction, counts = { [itemID] = n }, countsAt } },
--     vendors = { [itemID] = { [vendorName] = vendorRecord } },
--     scrapes, store = Plans.newStore(), obs = Obs.new(), overrides,
--     includedProfessions, seenCharProfs = { [charKey] = { [prof] = true } },
--     guildies = { [charKey] = { [prof] = true } } }
local _, ns = ...

local DB = {}
ns.DB = DB

DB.SCHEMA = 1

DB.PROFILE_DEFAULTS = {
  priceSource = "auto", priceGuardPct = 20, showChangelog = true,
  minimap = { angle = 225, hide = false },
}

function DB.charKey(name, realm)
  return name .. "-" .. realm
end

-- "Bob" -> "Bob-Realm"; "Bob-Other" stays; spaces trimmed; nil/"" -> nil.
function DB.normalizeName(name, realm)
  if name == nil then return nil end
  name = tostring(name):match("^%s*(.-)%s*$")
  if name == "" then return nil end
  if name:find("-", 1, true) then return name end
  return name .. "-" .. realm
end

local TABLES = { "recipes", "known", "items", "chars", "vendors", "scrapes", "overrides",
                 "includedProfessions", "seenCharProfs", "guildies" }

-- Fills every missing field; never overwrites an existing value.
function DB.ensure(global)
  for _, k in ipairs(TABLES) do
    if global[k] == nil then global[k] = {} end
  end
  if global.store == nil then global.store = ns.Plans.newStore() end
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
-- matches ignoring case (players type "alt" for "Alt"); otherwise the normalized name.
function DB.canonicalName(global, name, realm)
  local key = DB.normalizeName(name, realm)
  if key == nil then return nil end
  local lower = key:lower()
  for _, t in ipairs({ global.chars or {}, global.guildies or {} }) do
    for k in pairs(t) do
      if k:lower() == lower then return k end
    end
  end
  return key
end
