-- The Options panel as an AceConfig options table. Pure Lua: no WoW API calls;
-- api = { env, realm, showChangelog = fn, onChange = fn|nil }.
local _, ns = ...

local OptionsTable = {}
ns.OptionsTable = OptionsTable

local GREY = "|cff888888"

local SOURCE_LABELS = { TSM = "TradeSkillMaster", Auctionator = "Auctionator", Auctioneer = "Auctioneer",
                        Builtin = "Built-in (scrapes and your own AH searches)" }

local function sortedKeys(t)
  local out = {}
  for k in pairs(t) do out[#out + 1] = k end
  table.sort(out)
  return out
end

local function charsWith(global, prof)
  local out = {}
  for charKey, c in pairs(global.chars or {}) do
    if c.professions and c.professions[prof] then out[#out + 1] = charKey end
  end
  table.sort(out)
  return out
end

function OptionsTable.build(global, profile, api)
  local function changed()
    if api.onChange then api.onChange() end
  end

  local professions = {}
  for i, prof in ipairs(sortedKeys(ns.Capture.CRAFTING)) do
    local chars = charsWith(global, prof)
    local list = table.concat(chars, ", ")
    professions[prof] = {
      type = "toggle", order = i, width = "full",
      name = #chars > 0 and (prof .. "  " .. GREY .. list .. "|r") or prof,
      desc = #chars > 0 and ("Characters: " .. list) or "No characters yet",
      get = function() return global.includedProfessions[prof] == true end,
      set = function(_, v) global.includedProfessions[prof] = v; changed() end,
    }
  end

  local profValues = {}
  for prof in pairs(ns.Capture.CRAFTING) do profValues[prof] = prof end

  local guildies = {
    add = {
      type = "input", order = 1, width = "double",
      name = api.regional and "Add crafter (First Last)" or "Add crafter (Name-Realm)",
      get = function() return "" end,
      set = function(_, value)
        local key = ns.DB.normalizeName(value, api.realm, api.regional)
        if key == nil then return end
        global.guildies[key] = global.guildies[key] or {}
        changed()
      end,
    },
  }
  for i, key in ipairs(sortedKeys(global.guildies)) do
    guildies[key] = {
      type = "group", inline = true, order = 10 + i, name = key,
      args = {
        profs = {
          type = "multiselect", order = 1, name = "Professions", values = profValues,
          get = function(_, prof) return global.guildies[key] and global.guildies[key][prof] == true or false end,
          set = function(_, prof, v)
            if global.guildies[key] then global.guildies[key][prof] = v or nil; changed() end
          end,
        },
        remove = {
          type = "execute", order = 2, name = "Remove",
          func = function() global.guildies[key] = nil; changed() end,
        },
      },
    }
  end

  local sourceValues = {}
  local detected = ns.PriceSources.detect(api.env)
  sourceValues.auto = "Automatic (" .. (SOURCE_LABELS[detected[1]] or detected[1]) .. ")"
  for _, name in ipairs(detected) do sourceValues[name] = SOURCE_LABELS[name] or name end

  return {
    type = "group", name = "Cheapest Crafting",
    args = {
      professions = {
        type = "group", inline = true, order = 1, name = "Professions to Include",
        args = professions,
      },
      guildies = {
        type = "group", inline = true, order = 2, name = "Non-owned crafters (used only when chosen per line)",
        args = guildies,
      },
      priceSource = {
        type = "select", order = 3, name = "Price source", values = sourceValues,
        get = function() return profile.priceSource end,
        set = function(_, v) profile.priceSource = v; changed() end,
      },
      priceGuardPct = {
        type = "range", order = 4, name = "Price guard %", min = 0, max = 100, step = 1,
        desc = "Stop and ask before buying when the live price is more than this % above the scraped (or known vendor) price.",
        get = function() return profile.priceGuardPct end,
        set = function(_, v) profile.priceGuardPct = v; changed() end,
      },
      minimapHide = {
        type = "toggle", order = 5, name = "Hide minimap button",
        get = function() return profile.minimap.hide == true end,
        set = function(_, v) profile.minimap.hide = v; changed() end,
      },
      showChangelog = {
        type = "toggle", order = 6, name = "Show changelog on update",
        get = function() return profile.showChangelog end,
        set = function(_, v) profile.showChangelog = v; changed() end,
      },
      changelog = {
        type = "execute", order = 7, name = "Changelog",
        func = function() api.showChangelog() end,
      },
      resetWindow = {
        type = "execute", order = 8, name = "Reset window position",
        desc = "Put the Cheapest Crafting window back beside the profession window.",
        func = function()
          profile.window = { attached = true }
          if api.resetWindow then api.resetWindow() end
        end,
      },
    },
  }
end
