-- Learns what merchants sell: lot price, lot size, vendor, zone, faction, limited stock.
local _, ns = ...
local App = ns.App

local Merchant = {}
LibStub("AceEvent-3.0"):Embed(Merchant)

local function capture()
  local vendor = UnitName("npc")
  if not vendor or not GetMerchantNumItems then return end
  local zone = GetZoneText()
  local faction = UnitFactionGroup("npc") or "Neutral"
  local now = time()
  local vendors = App.global.vendors
  for i = 1, GetMerchantNumItems() do
    local info = C_MerchantFrame.GetItemInfo(i)
    local itemID = GetMerchantItemID(i)
    local rec = ns.Capture.merchantRecord(info, itemID, vendor, zone, faction, now)
    if rec then ns.VendorDB.record(vendors, itemID, rec) end
  end
  App:Refresh()
end

App:OnEnableDo(function(app)
  local function later() app:Throttle("merchant", 0.5, capture) end
  app:SafeRegister(Merchant, "MERCHANT_SHOW", later)
  app:SafeRegister(Merchant, "MERCHANT_UPDATE", later)
end)
