-- Shopping List tab of the Cheapest Crafting window: what the Task List's buy steps
-- still need (items in the bank count as had). Also our own "Shopping List" buttons
-- under the profession window and the Auction House.
local _, ns = ...
local App = ns.App
local Kit = ns.Kit

local CONTENT_WIDTH = ns.Window.CONTENT_WIDTH
local STALE_SECONDS = 3600
local ROW = 34
local Window = ns.Window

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
  c:Text(270, y + 2, 50, (grey and Kit.GREY or "") .. qty .. (grey and "|r" or ""), { justify = "RIGHT" })
  if not grey then
    c:Text(CONTENT_WIDTH - 100, y + 2, 96, Kit.Money(row.cost), { justify = "RIGHT", font = GameFontHighlight })
  end
  -- At a merchant who sells it: buy what is missing in one click.
  if not grey and row.toBuy > 0 and App.merchantItems and App.merchantItems[row.itemID]
      and not App.merchantSkip[row.itemID] then
    local b = c:Button(CONTENT_WIDTH - 210, y + 4, 96, 22, "Buy " .. row.toBuy, function()
      App:GuardedMerchantBuy(row.itemID, row.toBuy)
    end)
    b.ccBuyItem = row.itemID
  end
  if note and note ~= "" then c:Text(40, y + 17, CONTENT_WIDTH - 44, note) end
  c.y = c.y + ROW
end

local function ahNote(row)
  local parts = {}
  if row.cost == nil then
    parts[#parts + 1] = Kit.ORANGE .. "no price — scrape at AH|r"
  else
    parts[#parts + 1] = Kit.Money(row.unitPrice, Kit.GREY) .. Kit.GREY .. " each|r"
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

-- At the Auction House: Scrape (and, Task 6, Buy next) on a row at the top, then
-- what the last scrape changed.
local function auctionBar(c)
  local ah = App.ah
  if not (ah and ah.open) then return end
  c.y = c.y + 6
  local run = ah.run
  local label = run and ("Scraping " .. run.done .. "/" .. #run.items .. "…") or "Scrape Shopping List"
  local b = c:Button(8, c.y, 170, 22, label, function() App:ScrapeList() end)
  if run then b:Disable() end

  -- Buy next: what one click does now.
  local q, row, s = ah.quote, nil, nil
  local buyLabel, enabled
  if q and q.state == "confirm" then
    buyLabel, enabled = "Confirm " .. q.qty .. " " .. Kit.ItemName(q.itemID) .. " — " .. ns.Money.format(q.total), true
  elseif q and (q.state == "buying" or q.state == "waitConfirm") then
    buyLabel = "Buying…"
  elseif q then
    buyLabel = "Getting price…"
  elseif ah.checking then
    buyLabel = "Checking " .. Kit.ItemName(ah.checking) .. "…"
  else
    row, s = App:NextToBuy()
    if row then
      local n = s.fresh and s.qty > 0 and s.qty or row.toBuy
      buyLabel, enabled = "Buy next: " .. n .. " " .. Kit.ItemName(row.itemID), not run and not ah.prompt
    else
      buyLabel = "Nothing left to buy here"
    end
  end
  local buy = c:Button(186, c.y, CONTENT_WIDTH - 194, 22, buyLabel, function() App:BuyNext() end)
  if not enabled then buy:Disable() end
  c.y = c.y + 28

  local byHand = {}
  for itemID in pairs(ah.byHand or {}) do byHand[#byHand + 1] = Kit.ItemName(itemID) end
  if #byHand > 0 then
    table.sort(byHand)
    c:Text(8, c.y, CONTENT_WIDTH - 16, Kit.GREY .. "Buy by hand: " .. table.concat(byHand, ", ") .. "|r")
    c.y = c.y + 16
  end

  local p = ah.prompt
  if p then
    c:Text(8, c.y, CONTENT_WIDTH - 16, Kit.ORANGE .. Kit.ItemName(p.itemID) .. ": " .. ns.Money.format(p.total)
      .. " is " .. (p.overPct or 0) .. "% above the scraped " .. ns.Money.format(p.baseline) .. "|r",
      { font = GameFontHighlight })
    c.y = c.y + 18
    c:Button(8, c.y, 110, 22, "Buy anyway", function() App:GuardAnswer("buy") end)
    c:Button(122, c.y, 80, 22, "Skip", function() App:GuardAnswer("skip") end)
    c:Button(206, c.y, 90, 22, "Rescrape", function() App:GuardAnswer("rescrape") end)
    c.y = c.y + 28
  end
  for _, line in ipairs(ah.note or {}) do
    c:Text(8, c.y, CONTENT_WIDTH - 16, Kit.ORANGE .. line .. "|r", { wrap = true })
    c.y = c.y + 16
  end
end

-- At a merchant who sells list items: "Buy all from this vendor" (one item a click)
-- and the price guard's prompt.
local function merchantBar(c)
  if not App.merchantItems then return end
  local rows = App:MerchantRows()
  local p = App.merchantPrompt
  if #rows == 0 and not p and next(App.merchantSkip) == nil then return end
  c.y = c.y + 6
  local label = #rows > 0 and ("Buy all from this vendor (" .. #rows .. ")") or "Bought everything here"
  local b = c:Button(8, c.y, 220, 22, label, function() App:BuyAllNext() end)
  if #rows == 0 or p then b:Disable() end
  c.y = c.y + 28
  if p then
    c:Text(8, c.y, CONTENT_WIDTH - 16, Kit.ORANGE .. Kit.ItemName(p.itemID) .. " costs " .. ns.Money.format(p.price)
      .. " here now, " .. (p.overPct or 0) .. "% above the " .. ns.Money.format(p.known) .. " seen before|r",
      { font = GameFontHighlight })
    c.y = c.y + 18
    c:Button(8, c.y, 110, 22, "Buy anyway", function() App:MerchantAnswer("buy") end)
    c:Button(122, c.y, 80, 22, "Skip", function() App:MerchantAnswer("skip") end)
    c.y = c.y + 28
  end
end

function ShoppingWindow:render(c, win)
  local list = App:Compute().list
  local empty = #list.ah + #list.vendor + #list.done == 0
  win:SetHeader(nil, "Shopping List" .. (empty and "" or (Kit.GREY .. "  (" .. list.label .. ")|r")))
  auctionBar(c)
  merchantBar(c)

  if empty then
    c.y = c.y + 8
    c:Text(8, c.y, CONTENT_WIDTH - 16, "Nothing to buy. Add a recipe to the Task List from the Chain tab.",
           { font = GameFontHighlight })
    c.y = c.y + 20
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

  local ah = Kit.Money(list.ahTotal)
  if list.ahUnpriced > 0 then ah = ah .. Kit.ORANGE .. " + " .. list.ahUnpriced .. " unpriced|r" end
  win:SetFooter("Vendor subtotal: " .. Kit.Money(list.vendorSubtotal) .. "      AH total: " .. ah, nil)
end

Window.views[Window.TAB_SHOPPING] = ShoppingWindow

-- Our own button under a Blizzard window; it only opens the list.
local function makeButton(parent)
  local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
  b:SetText("Shopping List")
  b:SetSize(120, 22)
  b:SetPoint("TOPRIGHT", parent, "BOTTOMRIGHT", 0, -2)
  b:SetScript("OnClick", function() App:ShowMain(Window.TAB_SHOPPING) end)
  return b
end

local buttons = {}
local function ensureButtons()
  if not buttons.professions and ProfessionsFrame then buttons.professions = makeButton(ProfessionsFrame) end
  if not buttons.auction and AuctionHouseFrame then
    buttons.auction = makeButton(AuctionHouseFrame)
    -- Our own second button, beside the first one (not on Blizzard's frame itself).
    local scrape = CreateFrame("Button", nil, AuctionHouseFrame, "UIPanelButtonTemplate")
    scrape:SetText("Scrape Shopping List")
    scrape:SetSize(150, 22)
    scrape:SetPoint("TOPRIGHT", buttons.auction, "TOPLEFT", -4, 0)
    scrape:SetScript("OnClick", function() App:ScrapeList() end)
    buttons.scrape = scrape
  end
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
  app.ShowShoppingList = function() app:ShowMain(Window.TAB_SHOPPING) end
end)
