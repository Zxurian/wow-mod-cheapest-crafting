-- Shopping List window (view-only, rebuilt every time it opens) and our own
-- "Shopping List" buttons under the profession window and the Auction House.
local _, ns = ...
local App = ns.App
local Kit = ns.Kit

local WIDTH, HEIGHT = 500, 540
local CONTENT_WIDTH = WIDTH - 50
local STALE_SECONDS = 3600
local ROW = 34

local ShoppingWindow = {}
ns.ShoppingWindow = ShoppingWindow

-- One item: icon, name and quantity, unit price and cost; a note line under it.
local function itemRow(c, row, note, index, grey)
  if index % 2 == 0 then c:Stripe(c.y, ROW) end
  local y = c.y
  c:Icon(6, y + 3, 26, row.itemID)
  local name = Kit.ItemName(row.itemID)
  local qty = grey and row.need or row.toBuy
  local title = grey and (Kit.GREY .. name .. "|r") or name
  c:Text(40, y + 2, 230, title, { font = GameFontHighlight })
  c:Text(270, y + 2, 50, (grey and Kit.GREY or "") .. "×" .. qty .. (grey and "|r" or ""), { justify = "RIGHT" })
  if not grey then
    c:Text(CONTENT_WIDTH - 100, y + 2, 96, Kit.Money(row.cost), { justify = "RIGHT", font = GameFontHighlight })
  end
  if note and note ~= "" then c:Text(40, y + 17, CONTENT_WIDTH - 44, note) end
  c.y = c.y + ROW
end

local function ahNote(row)
  local parts = {}
  if row.cost == nil then
    parts[#parts + 1] = Kit.ORANGE .. "no price — scrape at AH|r"
  else
    parts[#parts + 1] = Kit.GREY .. Kit.Money(row.unitPrice) .. " each|r"
  end
  if row.have > 0 then parts[#parts + 1] = Kit.GREY .. "need " .. row.need .. ", have " .. row.have .. "|r" end
  if row.short then parts[#parts + 1] = Kit.ORANGE .. "short: not enough listed|r" end
  if row.ageSeconds and row.ageSeconds > STALE_SECONDS then
    parts[#parts + 1] = Kit.GREY .. "stale (" .. Kit.Age(row.ageSeconds) .. ")|r"
  end
  return table.concat(parts, "   ")
end

local function vendorNote(row)
  local parts = { Kit.GREY .. (row.vendor or "?") .. ", " .. (row.zone or "?") .. "|r" }
  if row.lot and row.lot > 1 then parts[#parts + 1] = Kit.GREY .. "sold in " .. row.lot .. "|r" end
  if row.have > 0 then parts[#parts + 1] = Kit.GREY .. "need " .. row.need .. ", have " .. row.have .. "|r" end
  return table.concat(parts, "   ")
end

function ShoppingWindow:render()
  if not (self.frame and self.frame:IsShown()) then return end
  local c = self.canvas
  c:Reset()
  local list = App:Compute().list
  self.label:SetText(list.label)

  if #list.ah + #list.vendor + #list.done == 0 then
    c.y = 8
    c:Text(8, c.y, CONTENT_WIDTH - 16, "Nothing to buy. Add a recipe from the Craft Chain window.", { font = GameFontHighlight })
    c.y = c.y + 20
    self.footer:SetText("")
    c:Finish()
    return
  end

  c:Header("Auction House")
  if #list.ah == 0 then c:Text(8, c.y, 200, Kit.GREY .. "Nothing|r"); c.y = c.y + 18 end
  for i, row in ipairs(list.ah) do itemRow(c, row, ahNote(row), i) end

  c:Header("Vendor")
  if #list.vendor == 0 then c:Text(8, c.y, 200, Kit.GREY .. "Nothing|r"); c.y = c.y + 18 end
  for i, row in ipairs(list.vendor) do itemRow(c, row, vendorNote(row), i) end

  if #list.done > 0 then
    c:Header("Done")
    for i, row in ipairs(list.done) do itemRow(c, row, Kit.GREY .. "have " .. row.have .. "|r", i, true) end
  end
  c:Finish()

  local ah = Kit.Money(list.ahTotal)
  if list.ahUnpriced > 0 then ah = ah .. Kit.ORANGE .. " + " .. list.ahUnpriced .. " unpriced|r" end
  self.footer:SetText("Vendor subtotal: " .. Kit.Money(list.vendorSubtotal) .. "      AH total: " .. ah)
end

function ShoppingWindow:refresh()
  self:render()
end

function ShoppingWindow:create()
  if self.frame then return end
  local f = Kit.Window("CheapestCraftingShoppingList", "Shopping List", WIDTH, HEIGHT, { movable = true, escape = true })
  self.frame = f
  self.label = f:CreateFontString(nil, "OVERLAY")
  self.label:SetFontObject(GameFontNormalLarge)
  self.label:SetPoint("TOPLEFT", f, "TOPLEFT", 16, -34)
  local inset = Kit.PlaceInset(f, 60, 28)
  local _, content = Kit.Scroll(inset, CONTENT_WIDTH)
  self.canvas = Kit.Canvas(content, CONTENT_WIDTH)
  self.footer = f:CreateFontString(nil, "OVERLAY")
  self.footer:SetFontObject(GameFontHighlight)
  self.footer:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -14, 9)
  self.footer:SetJustifyH("RIGHT")
  f:SetScript("OnShow", function()
    App:Invalidate()  -- refreshes each time it opens
    self:render()
  end)
end

function ShoppingWindow:Show()
  self:create()
  if self.frame:IsShown() then
    App:Invalidate()
    self:render()
  else
    self.frame:Show()
  end
end

function ShoppingWindow:Toggle()
  if self.frame and self.frame:IsShown() then self.frame:Hide() else self:Show() end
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
  app.ShowShoppingList = function() ShoppingWindow:Show() end
  app:RegisterWindow(ShoppingWindow)
end)
