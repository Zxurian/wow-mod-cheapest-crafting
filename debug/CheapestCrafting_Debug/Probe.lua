--[[
CheapestCrafting Debug Probe — THROWAWAY, NEVER PACKAGED (.pkgmeta ignores debug/).

It only reads game APIs and records what they return. It never changes any
Blizzard UI and never buys, sends or crafts anything by itself.

HOW TO RUN IT (WoW: Forever)
 1. Copy the folder `debug/CheapestCrafting_Debug` into
    `World of Warcraft/<flavour>/Interface/AddOns/` so you have
    `Interface/AddOns/CheapestCrafting_Debug/CheapestCrafting_Debug.toc`.
 2. Start the game. At character select, open AddOns, make sure
    "CheapestCrafting Debug Probe" is enabled. If it says "out of date",
    tick "Load out of date AddOns" at the top of that list.
 3. Log in, then type:            /ccdebug all
 4. Open each of your professions in turn (e.g. Tailoring), and with the
    profession window open type:  /ccdebug prof
 5. Talk to any vendor so its buy window is open, then type:
                                  /ccdebug merchant
 6. Open the Auction House, then type:
                                  /ccdebug ah 2589
    Wait for the chat line "[ccdebug] recorded ah ..." (up to ~10 s).
 7. Anywhere, type:               /ccdebug bags
 8. Send one mail (anything, e.g. 1 copper to an alt) and craft one item.
 9. Type /reload (this writes the data to disk).
10. Send back this file:
    `WTF/Account/<ACCOUNT>/SavedVariables/CheapestCrafting_Debug.lua`

/ccdebug with no argument lists the commands. /ccdebug reset clears the
recorded data.

Note: AuctionHouseFrame / ProfessionsFrame are load-on-demand, so /ccdebug all at
login may report them as "nil"; /ccdebug prof and /ccdebug ah re-check them.
]]

local ADDON = ...
local loaded = false

local function db()
  CheapestCraftingDebugDB = CheapestCraftingDebugDB or {}
  CheapestCraftingDebugDB.runs = CheapestCraftingDebugDB.runs or {}
  return CheapestCraftingDebugDB
end

local function say(msg)
  print("|cff33ff99[ccdebug]|r " .. tostring(msg))
end

local function pack(...)
  return { n = select("#", ...), ... }
end

-- exists("C_AuctionHouse.SendSearchQuery") -> "function" / "table" / "nil"
local function exists(path)
  local cur = _G
  for part in string.gmatch(path, "[^%.]+") do
    if type(cur) ~= "table" then return "nil" end
    cur = cur[part]
  end
  return type(cur)
end

local function resolve(path)
  local cur = _G
  for part in string.gmatch(path, "[^%.]+") do
    if type(cur) ~= "table" then return nil end
    cur = cur[part]
  end
  return cur
end

-- Plain copy of a value: tables copied to maxDepth levels, every leaf tostring'd.
local function dump(value, maxDepth, depth)
  maxDepth = maxDepth or 4
  depth = depth or 1
  if type(value) ~= "table" then
    return tostring(value)
  end
  if depth > maxDepth then
    return "<table: depth limit>"
  end
  local out = {}
  local count = 0
  for k, v in pairs(value) do
    count = count + 1
    if count > 200 then
      out["<truncated>"] = "more than 200 keys"
      break
    end
    local key = (type(k) == "number" or type(k) == "string") and k or tostring(k)
    out[key] = dump(v, maxDepth, depth + 1)
  end
  return out
end

-- Call a global function by path, safely; returns a dumped pack of all returns.
local function try(path, ...)
  local f = resolve(path)
  if type(f) ~= "function" then
    return { error = "missing: " .. path }
  end
  local r = pack(pcall(f, ...))
  if not r[1] then
    return { error = tostring(r[2]) }
  end
  local rets = { n = r.n - 1 }
  for i = 2, r.n do rets[i - 1] = r[i] end
  return dump(rets, 6)
end

local function record(label, data)
  local d = db()
  d.runs[label] = { at = time(), data = data }
  local keys = 0
  if type(data) == "table" then for _ in pairs(data) do keys = keys + 1 end end
  say("recorded " .. label .. " (" .. keys .. " fields) — /reload to save")
end

------------------------------------------------------------------------------
-- /ccdebug all
------------------------------------------------------------------------------

local PATHS = {
  -- Mainline AH
  "C_AuctionHouse", "C_AuctionHouse.SendSearchQuery", "C_AuctionHouse.SendBrowseQuery",
  "C_AuctionHouse.GetNumCommoditySearchResults", "C_AuctionHouse.GetCommoditySearchResultInfo",
  "C_AuctionHouse.GetNumItemSearchResults", "C_AuctionHouse.GetItemSearchResultInfo",
  "C_AuctionHouse.StartCommoditiesPurchase", "C_AuctionHouse.ConfirmCommoditiesPurchase",
  "C_AuctionHouse.PlaceBid", "C_AuctionHouse.ReplicateItems", "C_AuctionHouse.MakeItemKey",
  -- Classic AH
  "QueryAuctionItems", "GetNumAuctionItems", "GetAuctionItemInfo", "PlaceAuctionBid",
  "CanSendAuctionQuery",
  "AuctionHouseFrame", "AuctionFrame",
  -- Professions
  "C_TradeSkillUI", "C_TradeSkillUI.GetAllRecipeIDs", "C_TradeSkillUI.GetRecipeInfo",
  "C_TradeSkillUI.GetRecipeSchematic", "C_TradeSkillUI.GetBaseProfessionInfo",
  "C_TradeSkillUI.GetChildProfessionInfo", "C_TradeSkillUI.IsTradeSkillReady",
  "C_TradeSkillUI.GetTradeSkillLine", "GetProfessions", "GetProfessionInfo",
  "GetNumTradeSkills", "GetTradeSkillInfo", "GetTradeSkillReagentInfo", "GetNumCrafts",
  "ProfessionsFrame", "TradeSkillFrame",
  -- Merchant
  "GetMerchantNumItems", "GetMerchantItemInfo", "GetMerchantItemID", "C_MerchantFrame",
  "C_MerchantFrame.GetItemInfo", "BuyMerchantItem",
  -- Mail
  "SendMail", "C_Mail", "GetInboxItem", "GetInboxHeaderInfo", "TakeInboxItem",
  -- Bags / items
  "C_Container.GetContainerNumSlots", "C_Container.GetContainerItemInfo",
  "C_Item.GetItemCount", "C_Bank", "C_Item.GetItemInfo", "GetItemInfo",
  "C_Item.GetItemInfoInstant",
  -- Third-party price addons
  "TSM_API", "TSM_API.GetCustomPriceValue", "Auctionator",
  "Auctionator.API.v1.GetAuctionPriceByItemID", "AucAdvanced",
  "AucAdvanced.API.GetMarketValue",
}

local function probeAll()
  local existence = {}
  for _, p in ipairs(PATHS) do existence[p] = exists(p) end
  local itemInfo = try("C_Item.GetItemInfo", 2589)
  if type(itemInfo) == "table" and itemInfo.n == "0" then
    say("item 2589 not cached yet — run /ccdebug all again in a few seconds")
  end
  record("env", {
    buildInfo = try("GetBuildInfo"),
    existence = existence,
    itemInfo2589 = itemInfo,
    legacyItemInfo2589 = try("GetItemInfo", 2589),
    itemCount2589 = try("C_Item.GetItemCount", 2589),
    itemCount2589WithBank = try("C_Item.GetItemCount", 2589, true),
    professions = try("GetProfessions"),
  })
end

------------------------------------------------------------------------------
-- Event logger
------------------------------------------------------------------------------

local EVENTS = {
  "TRADE_SKILL_SHOW", "TRADE_SKILL_LIST_UPDATE", "TRADE_SKILL_DATA_SOURCE_CHANGED",
  "AUCTION_HOUSE_SHOW", "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED",
  "COMMODITY_SEARCH_RESULTS_UPDATED", "ITEM_SEARCH_RESULTS_UPDATED",
  "AUCTION_ITEM_LIST_UPDATE", "MERCHANT_SHOW", "MAIL_SHOW", "MAIL_SEND_SUCCESS",
  "BANKFRAME_OPENED", "BAG_UPDATE_DELAYED", "UNIT_SPELLCAST_SUCCEEDED",
  "TRADE_SKILL_CRAFT_RESULT",
}

local registered = {}
local eventFrame = CreateFrame("Frame")
eventFrame:RegisterEvent("ADDON_LOADED")
for _, ev in ipairs(EVENTS) do
  local ok, err = pcall(eventFrame.RegisterEvent, eventFrame, ev)
  registered[#registered + 1] = { event = ev, registered = ok, error = (not ok) and tostring(err) or nil }
end

local function logEvent(event, ...)
  local d = db()
  d.runs.events = d.runs.events or { at = time(), data = { registered = registered, fired = {} } }
  local data = d.runs.events.data
  data.registered = registered
  data.fired = data.fired or {}
  local slot = data.fired[event] or { count = 0, first = {} }
  data.fired[event] = slot
  slot.count = slot.count + 1
  if #slot.first < 3 then
    slot.first[#slot.first + 1] = dump(pack(...), 4)
  end
end

------------------------------------------------------------------------------
-- /ccdebug prof
------------------------------------------------------------------------------

local function probeProf()
  local data = {
    baseProfessionInfo = try("C_TradeSkillUI.GetBaseProfessionInfo"),
    childProfessionInfo = try("C_TradeSkillUI.GetChildProfessionInfo"),
    tradeSkillLine = try("C_TradeSkillUI.GetTradeSkillLine"),
    isReady = try("C_TradeSkillUI.IsTradeSkillReady"),
    frames = { ProfessionsFrame = exists("ProfessionsFrame"), TradeSkillFrame = exists("TradeSkillFrame") },
  }
  local name = "unknown"
  local base = resolve("C_TradeSkillUI.GetBaseProfessionInfo")
  if type(base) == "function" then
    local ok, info = pcall(base)
    if ok and type(info) == "table" and info.professionName then name = info.professionName end
  end
  if name == "unknown" and type(resolve("C_TradeSkillUI.GetTradeSkillLine")) == "function" then
    local ok, _, lineName = pcall(C_TradeSkillUI.GetTradeSkillLine)
    if ok and lineName then name = tostring(lineName) end
  end

  local getAll = resolve("C_TradeSkillUI.GetAllRecipeIDs")
  local getInfo = resolve("C_TradeSkillUI.GetRecipeInfo")
  local getSchem = resolve("C_TradeSkillUI.GetRecipeSchematic")
  if type(getAll) == "function" and type(getInfo) == "function" then
    local ok, ids = pcall(getAll)
    if ok and type(ids) == "table" then
      data.recipeCount = #ids
      local learnedTrue, learnedFalse, learnedOther = 0, 0, 0
      local learned, unlearned = {}, {}
      for _, id in ipairs(ids) do
        local iok, info = pcall(getInfo, id)
        if iok and type(info) == "table" then
          if info.learned == true then
            learnedTrue = learnedTrue + 1
            if #learned < 3 then learned[#learned + 1] = id end
          elseif info.learned == false then
            learnedFalse = learnedFalse + 1
            if #unlearned < 3 then unlearned[#unlearned + 1] = id end
          else
            learnedOther = learnedOther + 1
          end
        end
      end
      data.learnedTrue, data.learnedFalse, data.learnedOther = learnedTrue, learnedFalse, learnedOther
      local function detail(id)
        local entry = { recipeID = id }
        entry.info = dump(select(2, pcall(getInfo, id)), 6)
        if type(getSchem) == "function" then
          local sok, schem = pcall(getSchem, id, false)
          entry.schematic = sok and dump(schem, 7) or { error = tostring(schem) }
        end
        return entry
      end
      data.learnedSamples, data.unlearnedSamples = {}, {}
      for _, id in ipairs(learned) do data.learnedSamples[#data.learnedSamples + 1] = detail(id) end
      for _, id in ipairs(unlearned) do data.unlearnedSamples[#data.unlearnedSamples + 1] = detail(id) end
    else
      data.recipeIDsError = tostring(ids)
    end
  end

  -- Classic-style trade skill API, if present.
  if type(resolve("GetNumTradeSkills")) == "function" then
    data.classic = { numTradeSkills = try("GetNumTradeSkills"), samples = {} }
    for i = 1, 3 do
      data.classic.samples[i] = {
        info = try("GetTradeSkillInfo", i),
        reagent1 = try("GetTradeSkillReagentInfo", i, 1),
        itemLink = try("GetTradeSkillItemLink", i),
        reagentLink1 = try("GetTradeSkillReagentItemLink", i, 1),
      }
    end
  end

  if name == "unknown" then
    say("no profession detected — open a profession window first")
  end
  record("prof:" .. name, data)
end

------------------------------------------------------------------------------
-- /ccdebug merchant
------------------------------------------------------------------------------

local function probeMerchant()
  local data = {
    npcName = try("UnitName", "npc"),
    npcFaction = try("UnitFactionGroup", "npc"),
    zone = try("GetZoneText"),
    subZone = try("GetSubZoneText"),
    numItems = try("GetMerchantNumItems"),
    items = {},
  }
  for i = 1, 3 do
    data.items[i] = {
      merchantItemInfo = try("GetMerchantItemInfo", i),
      cMerchantFrameInfo = try("C_MerchantFrame.GetItemInfo", i),
      itemID = try("GetMerchantItemID", i),
      itemLink = try("GetMerchantItemLink", i),
    }
  end
  record("merchant", data)
end

------------------------------------------------------------------------------
-- /ccdebug ah <itemID>
------------------------------------------------------------------------------

local ahPending -- { itemID, itemKey, mode, startedAt }
local ahFrame = CreateFrame("Frame")
for _, ev in ipairs({ "COMMODITY_SEARCH_RESULTS_UPDATED", "ITEM_SEARCH_RESULTS_UPDATED",
                      "AUCTION_ITEM_LIST_UPDATE" }) do
  pcall(ahFrame.RegisterEvent, ahFrame, ev)
end

local function finishAh(event, ...)
  local p = ahPending
  ahPending = nil
  local data = { itemID = p.itemID, mode = p.mode, event = event,
                 frames = { AuctionHouseFrame = exists("AuctionHouseFrame"), AuctionFrame = exists("AuctionFrame") },
                 eventArgs = dump(pack(...), 4), results = {} }
  if event == "COMMODITY_SEARCH_RESULTS_UPDATED" then
    data.numResults = try("C_AuctionHouse.GetNumCommoditySearchResults", p.itemID)
    for i = 1, 5 do
      data.results[i] = try("C_AuctionHouse.GetCommoditySearchResultInfo", p.itemID, i)
    end
  elseif event == "ITEM_SEARCH_RESULTS_UPDATED" then
    data.numResults = try("C_AuctionHouse.GetNumItemSearchResults", p.itemKey)
    for i = 1, 5 do
      data.results[i] = try("C_AuctionHouse.GetItemSearchResultInfo", p.itemKey, i)
    end
  elseif event == "AUCTION_ITEM_LIST_UPDATE" then
    data.numResults = try("GetNumAuctionItems", "list")
    for i = 1, 5 do
      data.results[i] = try("GetAuctionItemInfo", "list", i)
    end
  else
    data.timedOut = true
  end
  record("ah", data)
end

ahFrame:SetScript("OnEvent", function(_, event, ...)
  if not ahPending then return end
  if event == "COMMODITY_SEARCH_RESULTS_UPDATED" and ahPending.mode == "mainline" then
    finishAh(event, ...)
  elseif event == "ITEM_SEARCH_RESULTS_UPDATED" and ahPending.mode == "mainline" then
    finishAh(event, ...)
  elseif event == "AUCTION_ITEM_LIST_UPDATE" and ahPending.mode == "classic" then
    finishAh(event, ...)
  end
end)

local function probeAh(itemID)
  itemID = tonumber(itemID) or 2589
  if exists("C_AuctionHouse.SendSearchQuery") == "function"
      and exists("C_AuctionHouse.MakeItemKey") == "function" then
    local kok, itemKey = pcall(C_AuctionHouse.MakeItemKey, itemID)
    if not kok then
      record("ah", { itemID = itemID, mode = "mainline", makeItemKeyError = tostring(itemKey) })
      return
    end
    ahPending = { itemID = itemID, itemKey = itemKey, mode = "mainline" }
    local ok, err = pcall(C_AuctionHouse.SendSearchQuery, itemKey, {}, true)
    if not ok then
      ahPending = nil
      record("ah", { itemID = itemID, mode = "mainline", sendError = tostring(err) })
      return
    end
  elseif exists("QueryAuctionItems") == "function" then
    local name = GetItemInfo and GetItemInfo(itemID) or nil
    if not name then
      say("item " .. itemID .. " not cached yet — try again in a few seconds")
      return
    end
    ahPending = { itemID = itemID, mode = "classic", name = name }
    local ok, err = pcall(QueryAuctionItems, name, nil, nil, 0, false, nil, false, true)
    if not ok then
      ahPending = nil
      record("ah", { itemID = itemID, mode = "classic", sendError = tostring(err),
                     canSend = try("CanSendAuctionQuery") })
      return
    end
  else
    record("ah", { itemID = itemID, error = "no AH search API found" })
    return
  end
  say("AH search sent for " .. itemID .. ", waiting for results...")
  local mine = ahPending
  if C_Timer and C_Timer.After then
    C_Timer.After(10, function()
      if ahPending == mine then
        say("no AH results event within 10 s (is the Auction House open?)")
        finishAh("timeout")
      end
    end)
  end
end

------------------------------------------------------------------------------
-- /ccdebug bags
------------------------------------------------------------------------------

local function probeBags()
  record("bags", {
    count2589 = try("C_Item.GetItemCount", 2589),
    count2589WithBank = try("C_Item.GetItemCount", 2589, true),
    legacyCount2589WithBank = try("GetItemCount", 2589, true),
    containerSlots0 = try("C_Container.GetContainerNumSlots", 0),
    containerItem0_1 = try("C_Container.GetContainerItemInfo", 0, 1),
  })
end

------------------------------------------------------------------------------
-- Wiring
------------------------------------------------------------------------------

eventFrame:SetScript("OnEvent", function(_, event, ...)
  if event == "ADDON_LOADED" then
    if ... == ADDON then
      loaded = true
      db()
    end
    return
  end
  if loaded then
    local ok, err = pcall(logEvent, event, ...)
    if not ok then
      local d = db()
      d.runs.eventErrors = d.runs.eventErrors or {}
      if #d.runs.eventErrors < 20 then
        d.runs.eventErrors[#d.runs.eventErrors + 1] = event .. ": " .. tostring(err)
      end
    end
  end
end)

SLASH_CCDEBUG1 = "/ccdebug"
SlashCmdList.CCDEBUG = function(msg)
  local cmd, arg = string.match(msg or "", "^%s*(%S*)%s*(.-)%s*$")
  cmd = string.lower(cmd or "")
  if cmd == "all" then probeAll()
  elseif cmd == "prof" then probeProf()
  elseif cmd == "merchant" then probeMerchant()
  elseif cmd == "ah" then probeAh(arg)
  elseif cmd == "bags" then probeBags()
  elseif cmd == "reset" then
    CheapestCraftingDebugDB = { runs = {} }
    say("cleared")
  else
    say("commands: all | prof | merchant | ah <itemID> | bags | reset")
  end
end
