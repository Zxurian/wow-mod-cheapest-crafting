-- Shopping List window (view-only, rebuilt every time it opens) and our own
-- "Shopping List" buttons under the profession window and the Auction House.
local _, ns = ...
local App = ns.App
local AceGUI = LibStub("AceGUI-3.0")

local GREY = "|cff888888"
local ORANGE = "|cffff9933"
local STALE_SECONDS = 3600

local ShoppingWindow = { scroll = {} }
ns.ShoppingWindow = ShoppingWindow

local function label(container, text, fontObject)
  local w = AceGUI:Create("Label")
  w:SetText(text)
  w:SetFullWidth(true)
  if fontObject then w:SetFontObject(fontObject) end
  container:AddChild(w)
end

local function heading(container, text)
  local h = AceGUI:Create("Heading")
  h:SetText(text)
  h:SetFullWidth(true)
  container:AddChild(h)
end

local function nameOf(itemID)
  return App:NameOf(itemID) or ("Item #" .. itemID)
end

local function quantityText(row)
  if row.have > 0 then
    return " ×" .. row.toBuy .. GREY .. " (need " .. row.need .. ", have " .. row.have .. ")|r"
  end
  return " ×" .. row.toBuy
end

local function ahRowText(row)
  local M = ns.Money.format
  local text = nameOf(row.itemID) .. quantityText(row)
  if row.cost == nil then
    return text .. "  " .. ORANGE .. "no price — scrape at AH|r"
  end
  text = text .. "  @ " .. M(row.unitPrice) .. " = " .. M(row.cost)
  if row.short then text = text .. ORANGE .. " (short)|r" end
  if row.ageSeconds and row.ageSeconds > STALE_SECONDS then text = text .. GREY .. " stale|r" end
  return text
end

local function vendorRowText(row)
  local M = ns.Money.format
  local text = nameOf(row.itemID) .. quantityText(row) .. "  @ " .. M(row.unitPrice) .. " = " .. M(row.cost)
  if row.lot and row.lot > 1 then text = text .. GREY .. " (sold in " .. row.lot .. ")|r" end
  return text .. "\n    " .. GREY .. (row.vendor or "?") .. ", " .. (row.zone or "?") .. "|r"
end

function ShoppingWindow:render()
  if not (self.widget and self.widget:IsShown()) then return end
  self.widget:ReleaseChildren()
  local scroll = AceGUI:Create("ScrollFrame")
  scroll:SetLayout("List")
  scroll:SetStatusTable(self.scroll)
  self.widget:AddChild(scroll)

  local list = App:Compute().list
  label(scroll, list.label, GameFontNormalLarge)
  if #list.ah + #list.vendor + #list.done == 0 then
    label(scroll, "Nothing to buy. Add a recipe from the Craft Chain window.")
    return
  end

  heading(scroll, "Auction House")
  if #list.ah == 0 then label(scroll, GREY .. "Nothing|r") end
  for _, row in ipairs(list.ah) do label(scroll, ahRowText(row)) end

  heading(scroll, "Vendor")
  if #list.vendor == 0 then label(scroll, GREY .. "Nothing|r") end
  for _, row in ipairs(list.vendor) do label(scroll, vendorRowText(row)) end

  heading(scroll, "Done")
  if #list.done == 0 then label(scroll, GREY .. "Nothing yet|r") end
  for _, row in ipairs(list.done) do
    label(scroll, GREY .. nameOf(row.itemID) .. " ×" .. row.need .. " (have " .. row.have .. ")|r")
  end

  heading(scroll, "")
  label(scroll, "Vendor subtotal: " .. ns.Money.format(list.vendorSubtotal))
  local ah = "AH total: " .. ns.Money.format(list.ahTotal)
  if list.ahUnpriced > 0 then ah = ah .. ORANGE .. " + " .. list.ahUnpriced .. " unpriced|r" end
  label(scroll, ah)
end

function ShoppingWindow:refresh()
  self:render()
end

function ShoppingWindow:Show()
  if not self.widget then
    local f = AceGUI:Create("Frame")
    f:SetTitle("Shopping List")
    f:SetLayout("Fill")
    f:SetWidth(460)
    f:SetHeight(520)
    f:SetCallback("OnClose", function() end)
    f.frame:SetFrameStrata("HIGH")  -- AceGUI uses FULLSCREEN_DIALOG; stay below the game's popups
    self.widget = f
  end
  self.widget:Show()
  App:Invalidate()  -- refreshes each time it opens
  self:render()
end

function ShoppingWindow:Toggle()
  if self.widget and self.widget:IsShown() then
    self.widget:Hide()
  else
    self:Show()
  end
end

-- Our own button under a Blizzard window; it only opens the list.
local function makeButton(parent)
  local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
  b:SetText("Shopping List")
  b:SetSize(120, 22)
  b:SetPoint("TOPRIGHT", parent, "BOTTOMRIGHT", 0, -2)
  b:SetScript("OnClick", function() ShoppingWindow:Show() end)
  return b
end

local buttons = {}
local function ensureButtons()
  if not buttons.professions and ProfessionsFrame then buttons.professions = makeButton(ProfessionsFrame) end
  if not buttons.auction and AuctionHouseFrame then buttons.auction = makeButton(AuctionHouseFrame) end
end

App:OnEnableDo(function(app)
  local events = {}
  LibStub("AceEvent-3.0"):Embed(events)
  ensureButtons()
  app:SafeRegister(events, "ADDON_LOADED", function(_, name)
    if name == "Blizzard_Professions" or name == "Blizzard_AuctionHouseUI" then ensureButtons() end
  end)
  app:SafeRegister(events, "AUCTION_HOUSE_SHOW", ensureButtons)
  app:SafeRegister(events, "TRADE_SKILL_SHOW", ensureButtons)
  app.commands.list = function() ShoppingWindow:Toggle() end
  app:RegisterWindow(ShoppingWindow)
end)
