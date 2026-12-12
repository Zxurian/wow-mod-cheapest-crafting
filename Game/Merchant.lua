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
      capture()
      if sellsNeeded() and app.ShowMain then app:ShowMain(ns.Window.TAB_SHOPPING) end
    end)
  end)
  app:SafeRegister(Merchant, "MERCHANT_UPDATE", later)
  app:SafeRegister(Merchant, "MERCHANT_CLOSED", function()
    app.merchantItems = nil
    app:Refresh()
  end)
end)
