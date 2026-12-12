-- Snapshots this character's bag and bank counts (bank as last seen) of every item the
-- active plans can use, so task ticking works for every character. Tasks only count
-- the bags: items in the bank still have to be fetched.
local _, ns = ...
local App = ns.App

local Inventory = {}
LibStub("AceEvent-3.0"):Embed(Inventory)

-- Takes the snapshot now and refreshes the windows.
function App:SnapshotCounts()
  local counts, bank = {}, {}
  for itemID in pairs(ns.RecipeDB.reachableItems(self.global, ns.Plans.recipeIDs(self.global.store), 12)) do
    local bags = C_Item.GetItemCount(itemID, false) or 0
    local all = C_Item.GetItemCount(itemID, true) or 0
    if bags > 0 then counts[itemID] = bags end
    if all > bags then bank[itemID] = all - bags end
  end
  local char = ns.DB.ensureChar(self.global, self.charKey)
  char.counts = counts
  char.bank = bank
  char.countsAt = time()
  self:Refresh()
  -- Tick (latch) steps met now, window open or not: crafting uses the items up later.
  if next(self.global.store.plans) then self:Compute() end
end

App:OnEnableDo(function(app)
  local function later() app:Throttle("inventory", 0.5, function() app:SnapshotCounts() end) end
  for _, event in ipairs({ "PLAYER_ENTERING_WORLD", "BAG_UPDATE_DELAYED", "BANKFRAME_OPENED",
                           "PLAYERBANKSLOTS_CHANGED" }) do
    app:SafeRegister(Inventory, event, later)
  end
  later()
end)
