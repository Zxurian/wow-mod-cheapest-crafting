-- The Auction House: "Scrape Auction House" (one search at a time, each sent when the
-- last one's results arrive or the search throttle is ready again), passive capture of
-- the commodity searches you run yourself, and re-solving the plans after a scrape.
-- Nothing runs on a schedule: only events, clicks and a one-off timeout per search.
local _, ns = ...
local App = ns.App

local AuctionHouse = {}
LibStub("AceEvent-3.0"):Embed(AuctionHouse)

local MAX_DEPTH = 12
local SEARCH_TIMEOUT = 5

-- open: the AH is open; run: the scrape in progress; skip: items Buy next passes over
-- this visit; quote / prompt: Buy next (Game/AuctionHouse buy part); note: what the
-- last scrape changed, shown on the Shopping List.
-- byHand: items Buy next can't buy (not commodities).
App.ah = { open = false, run = nil, skip = {}, byHand = {}, quote = nil, prompt = nil, note = nil }

local function has(name) return C_AuctionHouse ~= nil and C_AuctionHouse[name] ~= nil end

-- Items a search answered as a single item, not a commodity (gear): bought by hand.
App.notCommodity = {}

-- Whether an item trades as a commodity. GetItemCommodityStatus takes an item in the
-- bags, not an item ID, so: an item that doesn't stack is not one; an item a search
-- answered with ITEM_SEARCH_RESULTS_UPDATED is not one; otherwise assume it is.
local function isCommodity(itemID)
  if App.notCommodity[itemID] then return false end
  local stack = select(8, C_Item.GetItemInfo(itemID))
  return stack == nil or stack > 1
end

local function readResults(itemID)
  local out = {}
  local n = has("GetNumCommoditySearchResults") and C_AuctionHouse.GetNumCommoditySearchResults(itemID) or 0
  for i = 1, n do
    local r = C_AuctionHouse.GetCommoditySearchResultInfo(itemID, i)
    -- Your own auctions come back as rows of their own (separateOwnerItems): they
    -- can't be bought, so they are neither supply nor a price to compare with.
    if r and not r.containsOwnerItem then out[#out + 1] = r end
  end
  return out
end

local function nameOf(itemID) return App:NameOf(itemID) or ("Item #" .. itemID) end

local searchToken = 0
local sendNext

local function finish(run)
  App.ah.run = nil
  if run.onDone then run.onDone(run) end
  App:Refresh()
end

-- Sends the run's next search, unless one is in flight or the throttle isn't ready
-- (AUCTION_HOUSE_THROTTLED_SYSTEM_READY sends it then).
function sendNext()
  local run = App.ah.run
  if not run or run.current or not App.ah.open then return end
  if has("IsThrottledMessageSystemReady") and not C_AuctionHouse.IsThrottledMessageSystemReady() then
    run.waiting = true
    App:Refresh()
    return
  end
  run.waiting = false
  while run.index < #run.items do
    run.index = run.index + 1
    local itemID = run.items[run.index]
    if isCommodity(itemID) then
      run.current, run.askedMore = itemID, false
      searchToken = searchToken + 1
      local token = searchToken
      C_AuctionHouse.SendSearchQuery(C_AuctionHouse.MakeItemKey(itemID), {}, true)
      C_Timer.After(SEARCH_TIMEOUT, function()
        if App.ah.run == run and run.current == itemID and searchToken == token then
          run.current = nil   -- no answer: move on
          sendNext()
        end
      end)
      App:Refresh()
      return
    end
  end
  finish(run)
end

-- Searches these items one at a time, storing every listing. onDone(run) runs when the
-- last one is in. Returns false when a scrape is already running or the AH is closed.
function App:ScrapeItems(itemIDs, onDone)
  if self.ah.run or not self.ah.open then return false end
  self.ah.run = { items = itemIDs, index = 0, done = 0, onDone = onDone }
  sendNext()
  return true
end

-- Re-solves this character's plans with the new prices and says what changed.
function App:Replan()
  local report = ns.Session.replan(self.global, self:FreezeArgs())
  local lines = {}
  -- One line for every plan together: the same item switching in several plans (the
  -- same recipe added twice) is said once, with the savings added up.
  local to, order, saves = {}, {}, 0
  for _, ch in ipairs(report.changed) do
    for _, sw in ipairs(ch.switched) do
      if to[sw.itemID] == nil then order[#order + 1] = sw.itemID end
      to[sw.itemID] = sw.to
    end
    saves = saves + math.max(0, ch.saves or 0)
  end
  if #order > 0 then
    table.sort(order)
    local byWay = { buy = {}, craft = {} }
    for _, itemID in ipairs(order) do table.insert(byWay[to[itemID]], nameOf(itemID)) end
    local parts = {}
    for _, way in ipairs({ "buy", "craft" }) do
      local names = byWay[way]
      if #names > 0 then
        parts[#parts + 1] = table.concat(names, ", ") .. (#names > 1 and " are" or " is") .. " now cheaper to " .. way
      end
    end
    local note = saves > 0 and (" (saves " .. ns.Money.format(saves) .. ")") or ""
    lines[#lines + 1] = "Prices changed: " .. table.concat(parts, "; ") .. note .. ". Task List updated."
  end
  local said = {}
  for _, plan in ipairs(report.elsewhere) do
    local r = self.global.recipes[plan.recipeID]
    local line = ((r and r.name) or ("Recipe #" .. plan.recipeID))
      .. " was not re-priced: some of its items are with other characters."
    if not said[line] then said[line] = true; lines[#lines + 1] = line end
  end
  for _, owner in ipairs(report.others) do
    lines[#lines + 1] = owner .. "'s plans were not re-priced — scrape on " .. owner .. "."
  end
  for _, line in ipairs(lines) do self:Say(line) end
  self.ah.note = #lines > 0 and lines or nil
  self:Refresh()
  return report
end

-- "Scrape Auction House": every item of this character's plans, then re-solve.
function App:ScrapeList()
  if self.ShowMain then self:ShowMain(ns.Window.TAB_SHOPPING) end
  local items = ns.Scrape.itemsFor(self.global, self.charKey, MAX_DEPTH)
  if #items == 0 then
    self:Say("Nothing to scrape: add a recipe to the Task List first.")
    return
  end
  self.ah.note = nil
  self:ScrapeItems(items, function(run)
    self:Say("Scraped " .. run.done .. " items.")
    self:Replan()
  end)
end

local function onResults(_, itemID)
  if itemID == nil then return end
  local run = App.ah.run
  if run and run.current == itemID then
    ns.Scrape.record(App.global.scrapes, itemID, readResults(itemID), time())
    local full = not has("HasFullCommoditySearchResults") or C_AuctionHouse.HasFullCommoditySearchResults(itemID)
    if not full and not run.askedMore and has("RequestMoreCommoditySearchResults") then
      run.askedMore = true   -- once: what came back is stored already
      C_AuctionHouse.RequestMoreCommoditySearchResults(itemID)
      return
    end
    run.current = nil
    run.done = run.done + 1
    sendNext()
  elseif App.ah.open and ns.Scrape.isRecipeItem(App.global.recipes, itemID) then
    -- A search you ran yourself: keep its prices (only for items recipes use).
    ns.Scrape.record(App.global.scrapes, itemID, readResults(itemID), time())
    App:Refresh()
  end
end

--------------------------------------------------------------------------------
-- Buy next: one click asks the server for the price of the next item's missing count
-- (StartCommoditiesPurchase needs that click); when the price comes back within the
-- guard, the purchase is confirmed at once. If the client won't confirm outside a
-- click, that is remembered and the button asks for a second click instead.
--   quote = { itemID, qty, baseline, total, foreign, token,
--             state = "quoting"|"confirm"|"prompt"|"waitConfirm"|"buying" }
--------------------------------------------------------------------------------
local FRESH = ns.PriceService.FRESH
local ANSWER_TIMEOUT = 15

local function cancelQuote()
  if App.ah.quote and has("CancelCommoditiesPurchase") then C_AuctionHouse.CancelCommoditiesPurchase() end
  App.ah.quote, App.ah.prompt = nil, nil
end

local function what(q) return q.qty .. " " .. nameOf(q.itemID) end

local function throttleReady()
  return not has("IsThrottledMessageSystemReady") or C_AuctionHouse.IsThrottledMessageSystemReady()
end

local function expired()
  return has("GetQuoteDurationRemaining") and (C_AuctionHouse.GetQuoteDurationRemaining() or 0) <= 0
end

-- The server's answer (a price, or the purchase result) may never come: after a while
-- the quote is dropped so the button works again. One-off, checked by token.
local quoteToken = 0
local function expectAnswer(q)
  quoteToken = quoteToken + 1
  local token = quoteToken
  q.token = token
  C_Timer.After(ANSWER_TIMEOUT, function()
    if App.ah.quote == q and q.token == token and (q.state == "quoting" or q.state == "buying") then
      App:Say("No answer from the Auction House for " .. what(q) .. ".")
      cancelQuote()
      App:Refresh()
    end
  end)
end

-- Confirms the quoted purchase; waits for the AH throttle first (the READY event
-- confirms then).
local function confirm(q)
  if not throttleReady() then
    q.state = "waitConfirm"
    App:Refresh()
    return
  end
  q.state = "buying"
  expectAnswer(q)
  C_AuctionHouse.ConfirmCommoditiesPurchase(q.itemID, q.qty)
  App:Refresh()
end

-- The quote is too old to confirm: drop it; the next click asks again.
local function dropExpired(q)
  App:Say("The price for " .. what(q) .. " expired: click Buy next to ask again.")
  cancelQuote()
  App:Refresh()
end

-- The row Buy next would buy, with how many (capped at what the scrape shows listed).
-- Items that aren't commodities are left to buy by hand (ah.byHand).
function App:NextToBuy()
  local list = self:Compute().list
  while true do
    local row = ns.Buying.nextAH(list, self.ah.skip)
    if not row then return nil end
    if isCommodity(row.itemID) then
      return row, ns.Buying.scraped(self.global.scrapes[row.itemID], row.toBuy, time(), FRESH)
    end
    self.ah.skip[row.itemID] = true
    self.ah.byHand[row.itemID] = true
  end
end

function App:BuyNext()
  local ah = self.ah
  if not ah.open or ah.prompt or ah.run then return end
  local q = ah.quote
  if q and q.state == "confirm" then
    if expired() then return dropExpired(q) end
    return confirm(q)
  elseif q then
    return   -- waiting for the server
  end
  if not has("StartCommoditiesPurchase") then
    self:Say("This client doesn't let addons buy from the Auction House.")
    return
  end
  local row, s = self:NextToBuy()
  if not row then return end
  if not s.fresh then
    -- No recent scrape to compare with: search it first; the next click buys.
    local itemID = row.itemID
    ah.checking = itemID
    self:ScrapeItems({ itemID }, function()
      ah.checking = nil
      local again = ns.Buying.scraped(self.global.scrapes[itemID], 1, time(), FRESH)
      if not again.fresh then
        ah.skip[itemID] = true
        self:Say("No answer for " .. nameOf(itemID) .. ": skipped.")
      end
    end)
    return
  end
  if not throttleReady() then
    -- Asking for a price needs this click; the throttle would drop it.
    self:Say("The Auction House is busy: click again in a moment.")
    return
  end
  if s.listed == 0 then
    ah.skip[row.itemID] = true
    self:Say("No " .. nameOf(row.itemID) .. " listed.")
    self:Refresh()
    return
  end
  local q2 = { itemID = row.itemID, qty = s.qty, baseline = s.cost, state = "quoting" }
  ah.quote = q2
  expectAnswer(q2)
  ah.starting = true
  C_AuctionHouse.StartCommoditiesPurchase(row.itemID, s.qty)
  ah.starting = false
  self:Refresh()
end

-- The price guard's prompt: "buy" (anyway), "skip" (this visit) or "rescrape".
function App:GuardAnswer(kind)
  local ah = self.ah
  local p, q = ah.prompt, ah.quote
  if not (p and q) then return end
  if kind == "buy" then
    if expired() then return dropExpired(q) end
    ah.prompt = nil
    confirm(q)
    return
  end
  cancelQuote()
  if kind == "skip" then
    ah.skip[p.itemID] = true
  elseif kind == "rescrape" then
    self:ScrapeItems({ p.itemID }, function() self:Replan() end)
  end
  self:Refresh()
end

local function onPrice(_, _, total)
  local ah = App.ah
  local q = ah.quote
  if not (q and q.state == "quoting") or total == nil then return end   -- not a price we asked for
  if q.foreign then
    -- Another purchase was started after ours: this price may be for it, and the
    -- server now holds that quote, not ours. Never confirm on it.
    App:Say("Another purchase was started: click Buy next to ask for " .. what(q) .. " again.")
    ah.quote = nil
    App:Refresh()
    return
  end
  q.total = total
  if GetMoney and GetMoney() < total then
    App:Say("Not enough gold for " .. what(q) .. " (" .. ns.Money.format(total) .. ").")
    cancelQuote()
    App:Refresh()
    return
  end
  local ok, over = ns.Buying.within(total, q.baseline, App.profile.priceGuardPct or 5)
  if not ok then
    q.state = "prompt"
    ah.prompt = { itemID = q.itemID, qty = q.qty, total = total, baseline = q.baseline, overPct = over }
    App:Refresh()
  elseif App.profile.confirmNeedsClick then
    q.state = "confirm"
    App:Refresh()
  else
    confirm(q)
  end
end

App:OnEnableDo(function(app)
  -- Notice purchases started by anything else (Blizzard's buy panel, another addon):
  -- a hook on the API function, not on any frame.
  if has("StartCommoditiesPurchase") then
    hooksecurefunc(C_AuctionHouse, "StartCommoditiesPurchase", function()
      local q = app.ah.quote
      if q and not app.ah.starting then q.foreign = true end
    end)
  end
  app:SafeRegister(AuctionHouse, "COMMODITY_PRICE_UPDATED", onPrice)
  app:SafeRegister(AuctionHouse, "COMMODITY_PRICE_UNAVAILABLE", function()
    local q = app.ah.quote
    if not q then return end
    app:Say("No price for " .. what(q) .. " right now.")
    cancelQuote()
    app:Refresh()
  end)
  app:SafeRegister(AuctionHouse, "COMMODITY_PURCHASE_SUCCEEDED", function()
    local q = app.ah.quote
    if not (q and q.state == "buying") then return end
    app:Say("Bought " .. what(q) .. " for " .. ns.Money.format(q.total) .. ".")
    app.ah.skip[q.itemID] = true   -- bag counts arrive a moment later: don't buy it twice
    app.ah.quote = nil
    app:Refresh()
  end)
  app:SafeRegister(AuctionHouse, "COMMODITY_PURCHASE_FAILED", function()
    local q = app.ah.quote
    if not q then return end
    app:Say("Buying " .. what(q) .. " failed.")
    app.ah.quote = nil
    app:Refresh()
  end)
  -- The client refused to confirm outside a click: confirm with a click from now on.
  app:SafeRegister(AuctionHouse, "ADDON_ACTION_BLOCKED", function(_, addon, fn)
    if addon ~= "CheapestCrafting" or not tostring(fn):find("ConfirmCommoditiesPurchase", 1, true) then return end
    app.profile.confirmNeedsClick = true
    local q = app.ah.quote
    if q and q.state == "buying" then q.state = "confirm" end
    app:Refresh()
  end)
end)

-- Debug: "/cc clearah" forgets every saved Auction House price (scrapes and your own
-- searches), which items aren't commodities, and whether confirming needs a click.
function App:ClearAuctionData()
  local n = 0
  for _ in pairs(self.global.scrapes) do n = n + 1 end
  self.ah.run, self.ah.checking, self.ah.note = nil, nil, nil
  cancelQuote()
  self.global.scrapes = {}
  self.notCommodity = {}
  self.ah.skip, self.ah.byHand = {}, {}
  self.profile.confirmNeedsClick = false
  self:Say("Cleared all saved Auction House data (" .. n .. " items).")
  self:Refresh()
end

App:OnEnableDo(function(app)
  app.commands.clearah = function() app:ClearAuctionData() end
  app:SafeRegister(AuctionHouse, "AUCTION_HOUSE_SHOW", function()
    app.ah.open = true
    app.ah.skip, app.ah.byHand = {}, {}
    app:Refresh()
    -- Our buttons live in our window, not on the AH's: open it when there is AH shopping.
    if #app:Compute().list.ah > 0 and app.ShowMain then app:ShowMain(ns.Window.TAB_SHOPPING) end
  end)
  app:SafeRegister(AuctionHouse, "AUCTION_HOUSE_CLOSED", function()
    app.ah.open = false
    app.ah.run, app.ah.checking = nil, nil
    cancelQuote()
    app:Refresh()
  end)
  app:SafeRegister(AuctionHouse, "AUCTION_HOUSE_THROTTLED_SYSTEM_READY", function()
    if app.ah.run and app.ah.run.waiting then sendNext() end
    local q = app.ah.quote
    if q and q.state == "waitConfirm" then
      if expired() then dropExpired(q) else confirm(q) end
    end
  end)
  -- A search answered as single items: not a commodity. Move on.
  app:SafeRegister(AuctionHouse, "ITEM_SEARCH_RESULTS_UPDATED", function(_, itemKey)
    local itemID = type(itemKey) == "table" and itemKey.itemID or nil
    local run = app.ah.run
    if itemID and run and run.current == itemID then
      app.notCommodity[itemID] = true
      run.current = nil
      sendNext()
    end
  end)
  app:SafeRegister(AuctionHouse, "COMMODITY_SEARCH_RESULTS_UPDATED", onResults)
  app:SafeRegister(AuctionHouse, "COMMODITY_SEARCH_RESULTS_ADDED", onResults)
end)
