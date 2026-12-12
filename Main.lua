-- The AceAddon: saved data, the current character, prices, the cached session
-- view-model, the window refresh fan-out and the /cc slash command.
-- Game/ and UI/ files add themselves with App:OnEnableDo(fn) and run at enable.
local ADDON, ns = ...

local App = LibStub("AceAddon-3.0"):NewAddon("CheapestCrafting", "AceEvent-3.0", "AceConsole-3.0")
ns.App = App

App.commands = {}       -- [name] = fn, filled by the windows (tasks, list, options, changelog)
App.windows = {}        -- objects with :refresh(), filled by App:RegisterWindow
App.enablers = {}       -- functions run once at OnEnable, in file order
App.selectedRecipeID = nil

local MAX_DEPTH = 12
local CHAT_PREFIX = "|cff33ff99Cheapest Crafting:|r "

function App:OnEnableDo(fn)
  self.enablers[#self.enablers + 1] = fn
end

function App:Say(text)
  print(CHAT_PREFIX .. text)
end

function App:OnInitialize()
  self.db = LibStub("AceDB-3.0"):New("CheapestCraftingDB", { profile = ns.DB.PROFILE_DEFAULTS }, true)
  self.global = ns.DB.ensure(self.db.global)
  self.profile = self.db.profile
end

function App:OnEnable()
  -- WoW: Forever uses regionally unique "First Last" names and its realms are only
  -- rulesets, so characters are keyed by full name there (as AceDB does). Realm
  -- clients key "Name-Realm"; GetNormalizedRealmName can be empty, so the display
  -- realm is the fallback.
  self.regional = RegionalUniqueNamesEnabled and RegionalUniqueNamesEnabled() or false
  local name, surname
  if UnitNameUnmodified then name, surname = UnitNameUnmodified("player") end
  name = name or UnitName("player")
  if not self.regional then self.realm = ns.DB.realmName(GetNormalizedRealmName(), GetRealmName()) end
  self.charKey = ns.DB.playerKey{ name = name, surname = surname, realm = self.realm, regional = self.regional }
  ns.DB.repairCharKey(self.global, name, self.charKey, self.regional)
  self.faction = UnitFactionGroup("player")
  local char = ns.DB.ensureChar(self.global, self.charKey)
  char.faction = self.faction
  self:RegisterChatCommand("cc", "OnSlash")
  for _, fn in ipairs(self.enablers) do fn(self) end
end

function App:OnSlash(input)
  local cmd = strtrim((input or ""):lower())
  if cmd == "" then cmd = "tasks" end
  local fn = self.commands[cmd]
  if fn then
    fn()
  else
    self:Say("/cc — task list; /cc list — shopping list; /cc chain; /cc options; /cc changelog; "
             .. "/cc clearah — (debug) clear all saved Auction House data")
  end
end

-- Price adapter for the source chosen in Options (nil for Built-in).
function App:Adapter()
  return ns.PriceSources.adapter(ns.PriceSources.resolve(self.profile.priceSource, _G), _G)
end

-- Every item that matters to the active plans and the Craft Chain's recipe.
function App:ReachableItems()
  local ids = ns.Plans.recipeIDs(self.global.store)
  if self.selectedRecipeID and self.global.recipes[self.selectedRecipeID] then
    ids[#ids + 1] = self.selectedRecipeID
  end
  return ns.RecipeDB.reachableItems(self.global, ids, MAX_DEPTH)
end

-- Current character's bags + bank (bank as last seen) for those items.
function App:Inventory()
  local inv = {}
  for itemID in pairs(self:ReachableItems()) do
    local n = C_Item.GetItemCount(itemID, true)
    if n and n > 0 then inv[itemID] = n end
  end
  return inv
end

-- Item name, or nil while the client hasn't loaded the item (asks it to; the windows
-- redraw when one of these arrives).
local awaitingNames = {}
function App:NameOf(itemID)
  local name = C_Item.GetItemInfo(itemID)
  if name == nil then
    awaitingNames[itemID] = true
    if C_Item.RequestLoadItemDataByID then C_Item.RequestLoadItemDataByID(itemID) end
  end
  return name
end

-- What Session.freeze needs to work out a plan's tasks from this character.
function App:FreezeArgs()
  return { charKey = self.charKey, faction = self.faction, inventory = self:Inventory(),
           adapter = self:Adapter(), now = time }
end

local function plainName(app, recipeID)
  local r = app.global.recipes[recipeID]
  return (r and r.name) or ("Recipe #" .. recipeID)
end

function App:Compute()
  if not self.cache then
    -- Plans whose final craft is done leave the task list, with all their steps.
    for _, plan in ipairs(ns.Session.finishPlans(self.global)) do
      self:Say("Finished " .. plan.quantity .. " " .. plainName(self, plan.recipeID) .. " — removed from the Task List")
    end
    local a = self:FreezeArgs()
    a.global = self.global
    self.cache = ns.Session.compute(a)
  end
  return self.cache
end

-- Adds a plan for this character and works out its tasks now.
function App:AddPlan(recipeID, quantity, choices, crafterChoices)
  local plan = ns.Session.addPlan(self.global, recipeID, quantity, choices, crafterChoices, self.charKey,
                                  time(), self:FreezeArgs())
  self:Invalidate()
  self:Say("Added " .. quantity .. " " .. plainName(self, recipeID) .. " to the Task List")
  return plan
end

function App:RemovePlan(id)
  ns.Session.removePlan(self.global, id)
  self:Invalidate()
end

-- The Craft Chain for one recipe (not cached: it depends on the window's choices).
function App:Chain(recipeID, quantity, choices, crafterChoices)
  return ns.Session.chain{ global = self.global, charKey = self.charKey, faction = self.faction,
                           inventory = self:Inventory(), adapter = self:Adapter(), now = time,
                           recipeID = recipeID, quantity = quantity, choices = choices,
                           crafterChoices = crafterChoices }
end

function App:Invalidate()
  self.cache = nil
end

function App:RegisterWindow(win)
  self.windows[#self.windows + 1] = win
end

function App:Refresh()
  self:Invalidate()
  for _, win in ipairs(self.windows) do win:refresh() end
end

-- Runs fn after delay seconds; calls in the meantime are folded into that one.
local pendingTimers = {}
function App:Throttle(key, delay, fn)
  if pendingTimers[key] then return end
  pendingTimers[key] = true
  C_Timer.After(delay, function()
    pendingTimers[key] = nil
    fn()
  end)
end

-- Runs fn on the next frame: widget callbacks use it so a redraw never releases
-- the widget whose handler is still running.
function App:Later(fn)
  C_Timer.After(0, fn)
end

function App:SelectRecipe(recipeID)
  if recipeID == nil or recipeID == self.selectedRecipeID then return end
  self.selectedRecipeID = recipeID
  self:SendMessage("CC_RECIPE_SELECTED", recipeID)
end

-- Registers an event on an AceEvent object, ignoring events this client doesn't have.
function App:SafeRegister(obj, event, handler)
  local ok = pcall(obj.RegisterEvent, obj, event, handler)
  return ok
end

-- Item names load asynchronously: redraw once one a window asked for arrives (not on
-- every item the game loads).
App:OnEnableDo(function(app)
  local watcher = {}
  LibStub("AceEvent-3.0"):Embed(watcher)
  app:SafeRegister(watcher, "GET_ITEM_INFO_RECEIVED", function(_, itemID)
    if itemID == nil or not awaitingNames[itemID] then return end
    awaitingNames[itemID] = nil
    app:Throttle("itemInfo", 0.5, function() app:Refresh() end)
  end)
end)
