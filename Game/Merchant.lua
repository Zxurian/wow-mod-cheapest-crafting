-- Learns what merchants sell: lot price, lot size, vendor, zone, faction, limited stock.
-- While a merchant is open, App.merchantItems maps the items they sell to their merchant
-- index, so the Shopping List can offer "Buy" (App:BuyFromMerchant). Opening a merchant
-- who sells something the list still needs opens the Shopping List tab.
local _, ns = ...
local App = ns.App

local Merchant = {}
LibStub("AceEvent-3.0"):Embed(Merchant)

App.merchantItems = nil

local function capture()
  local vendor = UnitName("npc")
  if not vendor or not GetMerchantNumItems then return end
  local zone = GetZoneText()
  local faction = UnitFactionGroup("npc") or "Neutral"
  local now = time()
  local vendors = App.global.vendors
  local items = {}
  for i = 1, GetMerchantNumItems() do
    local info = C_MerchantFrame.GetItemInfo(i)
    local itemID = GetMerchantItemID(i)
    local rec = ns.Capture.merchantRecord(info, itemID, vendor, zone, faction, now)
    if rec then
      ns.VendorDB.record(vendors, itemID, rec)
      items[itemID] = i
    end
  end
  App.merchantItems = items
  App:Refresh()
end

-- Whether the open merchant sells anything the Shopping List still needs.
local function sellsNeeded()
  local list = App:Compute().list
  for _, section in ipairs({ list.vendor, list.ah }) do
    for _, row in ipairs(section) do
      if row.toBuy > 0 and App.merchantItems and App.merchantItems[row.itemID] then return true end
    end
  end
  return false
end

-- What this vendor charged before this visit ({ [itemID] = lot price }), taken before the
-- visit is recorded, so the price guard can tell when a price went up.
local function snapshotKnown()
  local vendor = UnitName("npc")
  local known = {}
  for itemID, byVendor in pairs(App.global.vendors) do
    local rec = vendor and byVendor[vendor]
    if rec and rec.price ~= nil then known[itemID] = rec.price end
  end
  App.merchantKnown = known
end

App.merchantSkip = {}

-- Buys n of an item at the open merchant behind the price guard: a lot price more than
-- priceGuardPct above what this vendor charged before stops and asks. Items bought are
-- skipped for the rest of the visit (bag counts arrive a moment later).
function App:GuardedMerchantBuy(itemID, n)
  local index = self.merchantItems and self.merchantItems[itemID]
  if not index or n <= 0 or self.merchantPrompt or self.merchantSkip[itemID] then return end
  local info = C_MerchantFrame.GetItemInfo(index)
  local price = info and info.price
  local known = self.merchantKnown and self.merchantKnown[itemID]
  local ok, over = true, nil
  if price ~= nil then ok, over = ns.Buying.within(price, known, self.profile.priceGuardPct or 5) end
  if ok then
    self:BuyFromMerchant(itemID, n)
    self.merchantSkip[itemID] = true
  else
    self.merchantPrompt = { itemID = itemID, n = n, price = price, known = known, overPct = over }
  end
  self:Refresh()
end

-- The guard's prompt at a merchant: "buy" (anyway) or "skip".
function App:MerchantAnswer(kind)
  local p = self.merchantPrompt
  if not p then return end
  self.merchantPrompt = nil
  if kind == "buy" then self:BuyFromMerchant(p.itemID, p.n) end
  self.merchantSkip[p.itemID] = true
  self:Refresh()
end

-- The list rows this merchant sells that are still to buy this visit.
function App:MerchantRows()
  local rows = {}
  local list = self:Compute().list
  local skip = {}
  for k, v in pairs(self.merchantSkip) do skip[k] = v end
  while true do
    local row = ns.Buying.nextVendor(list, self.merchantItems, skip)
    if not row then return rows end
    rows[#rows + 1] = row
    skip[row.itemID] = true
  end
end

-- "Buy all from this vendor": each click buys the next item.
function App:BuyAllNext()
  local row = self:MerchantRows()[1]
  if row then self:GuardedMerchantBuy(row.itemID, row.toBuy) end
end

-- Buys n of an item from the open merchant: whole lots (an item sold 5 at a time is
-- bought in fives), in as few purchases as the merchant allows.
function App:BuyFromMerchant(itemID, n)
  local index = self.merchantItems and self.merchantItems[itemID]
  if not index or n <= 0 then return end
  local info = C_MerchantFrame.GetItemInfo(index)
  local lot = math.max(1, (info and info.stackCount) or 1)
  local qty = math.ceil(n / lot) * lot
  local most = (GetMerchantItemMaxStack and GetMerchantItemMaxStack(index)) or qty
  if not most or most < 1 then most = qty end
  while qty > 0 do
    local k = math.min(qty, most)
    BuyMerchantItem(index, k)
    qty = qty - k
  end
end

App:OnEnableDo(function(app)
  local function later() app:Throttle("merchant", 0.5, capture) end
  app:SafeRegister(Merchant, "MERCHANT_SHOW", function()
    app:Throttle("merchant", 0.5, function()
      if app.merchantKnown == nil then snapshotKnown() end
      capture()
      if sellsNeeded() and app.ShowMain then app:ShowMain(ns.Window.TAB_SHOPPING) end
    end)
  end)
  app:SafeRegister(Merchant, "MERCHANT_UPDATE", later)
  app:SafeRegister(Merchant, "MERCHANT_CLOSED", function()
    app.merchantItems, app.merchantKnown, app.merchantPrompt = nil, nil, nil
    app.merchantSkip = {}
    app:Refresh()
  end)
end)
