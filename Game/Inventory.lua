-- Snapshots this character's bag + bank counts (bank as last seen) of every item the
-- active plans can use, so task ticking works for every character.
local _, ns = ...
local App = ns.App

local Inventory = {}
LibStub("AceEvent-3.0"):Embed(Inventory)

-- Takes the snapshot now and refreshes the windows.
function App:SnapshotCounts()
  local ids = {}
  for recipeID in pairs(self.global.store.plans) do ids[#ids + 1] = recipeID end
  local counts = {}
  for itemID in pairs(ns.RecipeDB.reachableItems(self.global, ids, 12)) do
    local n = C_Item.GetItemCount(itemID, true)
    if n and n > 0 then counts[itemID] = n end
  end
  local char = ns.DB.ensureChar(self.global, self.charKey)
  char.counts = counts
  char.countsAt = time()
  self:Refresh()
end

App:OnEnableDo(function(app)
  local function later() app:Throttle("inventory", 0.5, function() app:SnapshotCounts() end) end
  for _, event in ipairs({ "PLAYER_ENTERING_WORLD", "BAG_UPDATE_DELAYED", "BANKFRAME_OPENED",
                           "PLAYERBANKSLOTS_CHANGED" }) do
    app:SafeRegister(Inventory, event, later)
  end
  later()
end)
