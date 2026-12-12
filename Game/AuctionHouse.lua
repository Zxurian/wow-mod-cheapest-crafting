-- The Auction House: "Scrape Shopping List" (one search at a time, each sent when the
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
App.ah = { open = false, run = nil, skip = {}, quote = nil, prompt = nil, note = nil }

local function has(name) return C_AuctionHouse ~= nil and C_AuctionHouse[name] ~= nil end

local function isCommodity(itemID)
  if not (has("GetItemCommodityStatus") and Enum and Enum.ItemCommodityStatus) then return true end
  return C_AuctionHouse.GetItemCommodityStatus(itemID) ~= Enum.ItemCommodityStatus.Item
end

local function readResults(itemID)
  local out = {}
  local n = has("GetNumCommoditySearchResults") and C_AuctionHouse.GetNumCommoditySearchResults(itemID) or 0
  for i = 1, n do
    local r = C_AuctionHouse.GetCommoditySearchResultInfo(itemID, i)
    if r then out[#out + 1] = r end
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
  for _, ch in ipairs(report.changed) do
    local byWay = { buy = {}, craft = {} }
    for _, sw in ipairs(ch.switched) do table.insert(byWay[sw.to], nameOf(sw.itemID)) end
    local parts = {}
    for _, way in ipairs({ "buy", "craft" }) do
      local names = byWay[way]
      if #names > 0 then
        parts[#parts + 1] = table.concat(names, ", ") .. (#names > 1 and " are" or " is") .. " now cheaper to " .. way
      end
    end
    local saves = ""
    if ch.saves and ch.saves > 0 then saves = " (saves " .. ns.Money.format(ch.saves) .. ")" end
    lines[#lines + 1] = "Prices changed: " .. table.concat(parts, "; ") .. saves .. ". Task List updated."
  end
  for _, plan in ipairs(report.elsewhere) do
    local r = self.global.recipes[plan.recipeID]
    lines[#lines + 1] = ((r and r.name) or ("Recipe #" .. plan.recipeID))
      .. " was not re-priced: some of its items are with other characters."
  end
  for _, owner in ipairs(report.others) do
    lines[#lines + 1] = owner .. "'s plans were not re-priced — scrape on " .. owner .. "."
  end
  for _, line in ipairs(lines) do self:Say(line) end
  self.ah.note = #lines > 0 and lines or nil
  self:Refresh()
  return report
end

-- "Scrape Shopping List": every item of this character's plans, then re-solve.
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

App:OnEnableDo(function(app)
  app:SafeRegister(AuctionHouse, "AUCTION_HOUSE_SHOW", function()
    app.ah.open = true
    app.ah.skip = {}
    app:Refresh()
  end)
  app:SafeRegister(AuctionHouse, "AUCTION_HOUSE_CLOSED", function()
    app.ah.open = false
    app.ah.run = nil
    if app.ah.quote and has("CancelCommoditiesPurchase") then C_AuctionHouse.CancelCommoditiesPurchase() end
    app.ah.quote, app.ah.prompt = nil, nil
    app:Refresh()
  end)
  app:SafeRegister(AuctionHouse, "AUCTION_HOUSE_THROTTLED_SYSTEM_READY", function()
    if app.ah.run and app.ah.run.waiting then sendNext() end
  end)
  app:SafeRegister(AuctionHouse, "COMMODITY_SEARCH_RESULTS_UPDATED", onResults)
  app:SafeRegister(AuctionHouse, "COMMODITY_SEARCH_RESULTS_ADDED", onResults)
end)
