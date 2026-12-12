-- A small fake of the WoW client, enough to load and drive the real Main.lua, Game/
-- and UI/ files out of game: frames record their text/state, events and timers are
-- driven by the test. Strict on purpose: a method the fake doesn't know raises, so a
-- typo or an API the client lacks shows up here instead of in game.
local M = {}

local unpack = unpack or table.unpack

local function read(path)
  local f = assert(io.open(path, "rb"))
  local s = f:read("*a")
  f:close()
  return s
end

-- Files the TOC loads, in order, without embeds.xml (the fake provides the libraries).
function M.tocFiles()
  local out = {}
  for line in read("CheapestCrafting.toc"):gmatch("[^\r\n]+") do
    if not line:match("^#") and line:match("%.lua%s*$") then
      out[#out + 1] = (line:gsub("\\", "/"):match("^%s*(.-)%s*$"))
    end
  end
  return out
end

--------------------------------------------------------------------------------
-- Frames, textures and font strings
--------------------------------------------------------------------------------
local Obj = {}
local ObjMT = {
  __index = function(self, key)
    local m = Obj[key]
    if m ~= nil then return m end
    local fields = rawget(self, "__fields")
    return fields and fields[key]
  end,
}

local function newObj(world, kind, name, parent)
  local o = setmetatable({ __kind = kind, __name = name, __parent = parent, __shown = true, __children = {},
                           __regions = {}, __scripts = {}, __hooks = {}, __points = {}, __world = world,
                           __w = 0, __h = 0 }, ObjMT)
  if parent then
    local list = (kind == "Texture" or kind == "FontString") and parent.__regions or parent.__children
    list[#list + 1] = o
  end
  world.objects[#world.objects + 1] = o
  return o
end

local function noop() end
for _, name in ipairs({
  "SetAllPoints", "EnableMouse", "EnableMouseWheel", "SetMovable", "SetClampedToScreen", "StartMoving",
  "StopMovingOrSizing", "SetFrameStrata", "SetFrameLevel", "SetToplevel", "Raise", "SetAlpha", "RegisterForClicks",
  "RegisterForDrag", "SetHighlightTexture", "SetPushedTexture", "SetDisabledTexture", "SetFontObject",
  "SetJustifyH", "SetJustifyV", "SetTextColor", "SetWordWrap", "SetNonSpaceWrap", "SetMaxLines", "SetTexCoord",
  "SetVertexColor", "SetColorTexture", "SetRotation", "SetDesaturated", "SetBlendMode", "SetDrawLayer",
  "SetAutoFocus", "SetNumeric", "SetMaxLetters", "SetCursorPosition", "ClearFocus", "SetFocus", "HighlightText",
  "SetTextInsets", "SetHitRectInsets", "SetNormalFontObject", "SetHighlightFontObject", "SetDisabledFontObject",
  "SetMotionScriptsWhileDisabled", "UpdateScrollChildRect", "SetVerticalScroll", "SetHorizontalScroll",
  "SetClipsChildren", "SetResizable", "SetIgnoreParentAlpha", "SetSnapToPixelGrid", "SetTexelSnappingBias",
  "SetPortraitToAsset", "SetPortraitTextureRaw", "RegisterEvent", "UnregisterEvent", "SetScale",
}) do Obj[name] = noop end

function Obj:SetSize(w, h) self.__w, self.__h = w, h end
function Obj:SetWidth(w) self.__w = w end
function Obj:SetHeight(h) self.__h = h end
function Obj:GetWidth() return self.__w end
function Obj:GetHeight() return self.__h end
function Obj:GetSize() return self.__w, self.__h end
function Obj:SetPoint(...) self.__points[#self.__points + 1] = { ... } end
function Obj:ClearAllPoints() self.__points = {} end
function Obj:GetPoint(i) return unpack(self.__points[i or 1] or {}) end
function Obj:GetNumPoints() return #self.__points end
function Obj:GetCenter() return 100, 100 end
function Obj:GetRight() return self.__right end
function Obj:GetLeft() return 0 end
function Obj:GetEffectiveScale() return 1 end
function Obj:GetScale() return 1 end
function Obj:GetName() return self.__name end
function Obj:GetParent() return self.__parent end
function Obj:SetParent(p) self.__parent = p end
function Obj:GetObjectType() return self.__kind end
function Obj:IsObjectType(t) return self.__kind == t end
function Obj:GetChildren() return unpack(self.__children) end
function Obj:GetRegions() return unpack(self.__regions) end
function Obj:GetFrameLevel() return 1 end
function Obj:SetID(id) self.__id = id end
function Obj:GetID() return self.__id or 0 end
function Obj:IsMouseOver() return false end

function Obj:Show()
  local was = self.__shown
  self.__shown = true
  if not was then self:__run("OnShow") end
end
function Obj:Hide()
  local was = self.__shown
  self.__shown = false
  if was then self:__run("OnHide") end
end
function Obj:SetShown(v) if v then self:Show() else self:Hide() end end
function Obj:IsShown() return self.__shown end
function Obj:IsVisible()
  local o = self
  while o do
    if not o.__shown then return false end
    o = o.__parent
  end
  return true
end

function Obj:SetText(t) self.__text = t ~= nil and tostring(t) or nil end
function Obj:SetFormattedText(fmt, ...) self.__text = string.format(fmt, ...) end
function Obj:GetText() return self.__text end
function Obj:GetStringWidth() return #(self.__text or "") * 6 end
function Obj:GetStringHeight() return 12 end
function Obj:GetNumber() return tonumber(self.__text) or 0 end
function Obj:SetNumber(n) self.__text = tostring(n) end
function Obj:HasFocus() return false end

function Obj:SetTexture(t) self.__texture = t end
function Obj:GetTexture() return self.__texture end
function Obj:SetAtlas(a) self.__atlas = a; return true end
function Obj:GetAtlas() return self.__atlas end
function Obj:CreateTexture(name) return newObj(self.__world, "Texture", name, self) end
function Obj:CreateFontString(name) return newObj(self.__world, "FontString", name, self) end
function Obj:SetNormalTexture(t)
  self.__normal = self.__normal or newObj(self.__world, "Texture", nil, self)
  if type(t) == "string" or type(t) == "number" then self.__normal:SetTexture(t) end
end
function Obj:GetNormalTexture()
  self.__normal = self.__normal or newObj(self.__world, "Texture", nil, self)
  return self.__normal
end
function Obj:GetHighlightTexture()
  self.__highlight = self.__highlight or newObj(self.__world, "Texture", nil, self)
  return self.__highlight
end
function Obj:GetPushedTexture()
  self.__pushed = self.__pushed or newObj(self.__world, "Texture", nil, self)
  return self.__pushed
end
function Obj:GetDisabledTexture()
  self.__disabled = self.__disabled or newObj(self.__world, "Texture", nil, self)
  return self.__disabled
end
function Obj:GetFontString()
  self.__fs = self.__fs or newObj(self.__world, "FontString", nil, self)
  return self.__fs
end
function Obj:SetFontString(fs) self.__fs = fs end

function Obj:SetChecked(v) self.__checked = v and true or false end
function Obj:GetChecked() return self.__checked or false end
function Obj:Enable() self.__disabledState = false end
function Obj:Disable() self.__disabledState = true end
function Obj:SetEnabled(v) self.__disabledState = not v end
function Obj:IsEnabled() return not self.__disabledState end

function Obj:SetScrollChild(c)
  self.__scrollChild = c
  if c.__parent ~= self then
    c.__parent = self
    table.insert(self.__children, c)
  end
end
function Obj:GetScrollChild() return self.__scrollChild end
function Obj:GetVerticalScroll() return 0 end
function Obj:GetVerticalScrollRange() return 0 end

function Obj:SetScript(name, fn) self.__scripts[name] = fn; self.__hooks[name] = nil end
function Obj:GetScript(name) return self.__scripts[name] end
function Obj:HookScript(name, fn)
  self.__hooks[name] = self.__hooks[name] or {}
  table.insert(self.__hooks[name], fn)
end
function Obj:HasScript() return true end
function Obj:__run(name, ...)
  local fn = self.__scripts[name]
  if fn then fn(self, ...) end
  for _, h in ipairs(self.__hooks[name] or {}) do h(self, ...) end
end
-- A click is a hardware event while its handlers run (restricted calls need one).
function Obj:Click(button)
  if self.__kind == "CheckButton" then self.__checked = not self.__checked end
  local w = self.__world
  local was = w.hardware
  w.hardware = true
  self:__run("OnClick", button or "LeftButton", false)
  w.hardware = was
end

-- Template children the addon relies on (as in the Mainline client).
local function applyTemplate(world, o, template)
  if not template then return end
  for t in template:gmatch("[^,%s]+") do
    if t == "ButtonFrameTemplate" or t == "PortraitFrameTemplate" then
      o.__fields = o.__fields or {}
      o.__fields.Inset = newObj(world, "Frame", nil, o)
      o.__fields.CloseButton = newObj(world, "Button", nil, o)
      o.__fields.CloseButton:SetScript("OnClick", function() o:Hide() end)
      local tc = newObj(world, "Frame", nil, o)
      tc.__fields = { TitleText = newObj(world, "FontString", nil, tc) }
      o.__fields.TitleContainer = tc
      o.__fields.SetTitle = function(self, text) tc.__fields.TitleText:SetText(text) end
    elseif t == "ScrollFrameTemplate" or t == "UIPanelScrollFrameTemplate" then
      o.__fields = o.__fields or {}
      o.__fields.ScrollBar = newObj(world, "Frame", nil, o)
    elseif t == "UICheckButtonTemplate" then
      o.__fields = o.__fields or {}
      o.__fields.Text = newObj(world, "FontString", nil, o)
    elseif t == "UIPanelButtonTemplate" or t == "PanelTabButtonTemplate" or t == "InputBoxTemplate"
        or t == "BackdropTemplate" or t == "InsetFrameTemplate" or t == "UIPanelCloseButton" then
      -- no children the addon reads
    else
      error("wowmock: unknown template " .. t, 3)
    end
  end
end

--------------------------------------------------------------------------------
-- Fake Ace3 (only what the addon uses)
--------------------------------------------------------------------------------
local function makeLibs(world)
  local libs = {}

  local function registerEvent(self, event, handler)
    world.events[event] = world.events[event] or {}
    world.events[event][self] = handler
  end
  local function unregisterEvent(self, event)
    if world.events[event] then world.events[event][self] = nil end
  end
  local function registerMessage(self, msg, handler)
    world.messages[msg] = world.messages[msg] or {}
    world.messages[msg][self] = handler
  end
  local function sendMessage(_, msg, ...)
    for obj, h in pairs(world.messages[msg] or {}) do
      if type(h) == "string" then obj[h](obj, msg, ...) else h(msg, ...) end
    end
  end
  local function embedEvents(obj)
    obj.RegisterEvent, obj.UnregisterEvent = registerEvent, unregisterEvent
    obj.RegisterMessage, obj.SendMessage = registerMessage, sendMessage
    return obj
  end

  libs["AceEvent-3.0"] = { Embed = function(_, obj) return embedEvents(obj) end }
  libs["AceAddon-3.0"] = {
    NewAddon = function(_, name)
      local a = embedEvents({ name = name })
      a.RegisterChatCommand = function(self, cmd, method)
        world.slash[cmd] = function(input) self[method](self, input) end
      end
      a.Print = function(_, ...) world.chat[#world.chat + 1] = table.concat({ ... }, " ") end
      world.addon = a
      return a
    end,
  }
  libs["AceDB-3.0"] = {
    New = function(_, svName, defaults)
      local sv = world.env[svName] or {}
      world.env[svName] = sv
      sv.global = sv.global or {}
      local function deep(t)
        local o = {}
        for k, v in pairs(t) do o[k] = type(v) == "table" and deep(v) or v end
        return o
      end
      sv.profile = sv.profile or deep(defaults.profile or {})
      return { global = sv.global, profile = sv.profile }
    end,
  }
  libs["AceConfig-3.0"] = {
    RegisterOptionsTable = function(_, name, fn) world.options[name] = fn end,
  }
  libs["AceConfigDialog-3.0"] = {
    AddToBlizOptions = function(_, name, title)
      world.blizOptions[name] = title
      return newObj(world, "Frame", nil, nil), title
    end,
    Open = function(_, name) world.opened[#world.opened + 1] = "dialog:" .. name end,
  }
  return libs
end

--------------------------------------------------------------------------------
-- The world
--------------------------------------------------------------------------------
local World = {}
World.__index = World

-- data = { items = { [id] = { name, bindType } }, bags = { [id] = n }, professions = {...}, ... }
function M.new(data)
  data = data or {}
  local w = setmetatable({ objects = {}, events = {}, messages = {}, timers = {}, slash = {}, chat = {},
                           options = {}, blizOptions = {}, opened = {}, registry = {}, hooks = {},
                           now = 1000, items = data.items or {}, bags = data.bags or {}, bank = data.bank or {},
                           shift = false, atlases = data.atlases or {}, trade = nil, merchant = nil,
                           mail = { send = {}, inbox = {} }, requested = {} }, World)
  local libs = makeLibs(w)
  local env = setmetatable({}, { __index = _G })
  w.env = env
  env._G = env

  env.LibStub = setmetatable({}, { __call = function(_, name)
    return assert(libs[name], "wowmock: no library " .. tostring(name))
  end })

  -- Lua helpers WoW adds
  env.strtrim = function(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end
  env.wipe = function(t) for k in pairs(t) do t[k] = nil end return t end
  env.tinsert, env.tremove, env.format = table.insert, table.remove, string.format
  env.print = function(...)
    local parts = {}
    for i = 1, select("#", ...) do parts[i] = tostring((select(i, ...))) end
    w.chat[#w.chat + 1] = table.concat(parts, " ")
  end
  env.time = function() return w.now end
  env.GetTime = function() return w.now end
  env.unpack = unpack

  -- Frames
  env.CreateFrame = function(kind, name, parent, template)
    local o = newObj(w, kind, name, parent)
    applyTemplate(w, o, template)
    if name then env[name] = o end
    return o
  end
  env.UIParent = newObj(w, "Frame", "UIParent", nil)
  env.Minimap = newObj(w, "Frame", "Minimap", env.UIParent)
  env.Minimap:SetSize(198, 198)
  env.GameTooltip = newObj(w, "GameTooltip", "GameTooltip", env.UIParent)
  for _, m in ipairs({ "SetOwner", "AddLine", "AddDoubleLine", "SetItemByID", "ClearLines" }) do
    env.GameTooltip.__fields = env.GameTooltip.__fields or {}
    env.GameTooltip.__fields[m] = noop
  end
  env.UISpecialFrames = {}
  env.ButtonFrameTemplate_HidePortrait = noop
  env.PanelTemplates_SetNumTabs = function(frame, n) frame.numTabs = n end
  env.PanelTemplates_SetTab = function(frame, id) frame.selectedTab = id end
  env.PanelTemplates_TabResize = noop
  env.PanelTemplates_UpdateTabs = noop
  for _, f in ipairs({ "GameFontNormal", "GameFontNormalLarge", "GameFontHighlight", "GameFontHighlightSmall",
                       "GameFontNormalSmall", "GameFontDisable", "GameFontDisableSmall", "GameFontHighlightLarge",
                       "GameFontGreen", "GameFontRed", "GameFontNormalHuge", "GameFontHighlightRight",
                       "NumberFontNormal" }) do
    env[f] = f
  end
  env.C_Texture = { GetAtlasInfo = function(name) return w.atlases[name] and {} or nil end }
  env.GetCursorPosition = function() return 0, 0 end
  env.PlaySound = noop
  env.SOUNDKIT = { IG_MAINMENU_OPTION_CHECKBOX_ON = 1, IG_MAINMENU_OPTION_CHECKBOX_OFF = 2,
                   U_CHAT_SCROLL_BUTTON = 3, IG_CHARACTER_INFO_TAB = 4 }
  env.IsShiftKeyDown = function() return w.shift end
  env.GetCoinTextureString = function(c) return tostring(c) .. "c" end
  env.Settings = { OpenToCategory = function(id) w.opened[#w.opened + 1] = "settings:" .. tostring(id) end }
  env.hooksecurefunc = function(a, b, c)
    local tbl, name, fn = env, a, b
    if type(a) == "table" then tbl, name, fn = a, b, c end
    local orig = assert(tbl[name], "wowmock: hooksecurefunc on missing " .. tostring(name))
    tbl[name] = function(...)
      local r = { orig(...) }
      fn(...)
      return unpack(r)
    end
  end
  env.EventRegistry = {
    RegisterCallback = function(_, event, fn, owner)
      w.registry[event] = w.registry[event] or {}
      table.insert(w.registry[event], { fn = fn, owner = owner })
    end,
  }
  env.C_Timer = { After = function(d, fn) table.insert(w.timers, { at = w.now + d, fn = fn }) end }
  env.C_AddOns = { GetAddOnMetadata = function(_, key) if key == "Version" then return w.version or read("CheapestCrafting.toc"):match("## Version:%s*([^\r\n]+)") end end }

  -- Character
  -- Like WoW: Forever by default: regionally unique "First Last" names, realms are
  -- only rulesets. data.regional = false gives a realm-keyed client instead.
  local regional = data.regional ~= false
  env.RegionalUniqueNamesEnabled = function() return regional end
  env.UnitName = function(unit)
    if unit == "player" then return "Main" end
    if unit == "npc" then return w.merchant and w.merchant.name end
  end
  env.UnitNameUnmodified = function(unit)
    if unit == "player" then
      if regional then return "Main", (data.surname == nil and "Smith" or data.surname) end
      return "Main"
    end
    return env.UnitName(unit)
  end
  env.UnitFactionGroup = function(unit)
    if unit == "player" then return "Alliance" end
    return w.merchant and w.merchant.faction
  end
  env.GetNormalizedRealmName = function() if data.realm ~= nil then return data.realm end return "R" end
  env.GetRealmName = function() if data.displayRealm ~= nil then return data.displayRealm end return "R" end
  env.GetZoneText = function() return "Stormwind City" end

  -- Items
  env.C_Item = {
    GetItemInfo = function(id)
      local it = w.items[id]
      if not it then return nil end
      return it.name, "|Hitem:" .. id .. "|h", 1, 1, 1, "", "", it.stack or 20, "", 134400, 0, 0, 0, it.bindType or 0
    end,
    GetItemIconByID = function(id) return 134400 + id end,
    GetItemCount = function(id, includeBank)
      return (w.bags[id] or 0) + (includeBank and (w.bank[id] or 0) or 0)
    end,
    RequestLoadItemDataByID = function(id) w.requested[id] = true end,
  }

  -- Professions
  env.GetProfessions = function() return unpack(data.professionIndices or { 1 }) end
  env.GetProfessionInfo = function(i)
    local p = (data.professionList or { { "Tailoring", 100 } })[i]
    if p then return p[1], 0, p[2] end
  end
  env.C_TradeSkillUI = {
    IsTradeSkillReady = function() return w.trade ~= nil end,
    GetBaseProfessionInfo = function() return w.trade and { professionName = w.trade.name } end,
    GetAllRecipeIDs = function()
      local ids = {}
      for id in pairs(w.trade and w.trade.recipes or {}) do ids[#ids + 1] = id end
      table.sort(ids)
      return ids
    end,
    GetRecipeInfo = function(id)
      local r = w.trade and w.trade.recipes[id]
      return r and { recipeID = id, name = r.name, learned = r.learned }
    end,
    GetRecipeSchematic = function(id)
      local r = w.trade and w.trade.recipes[id]
      return r and r.schematic
    end,
    IsTradeSkillLinked = function() return w.trade and w.trade.linked or false end,
    IsTradeSkillGuild = function() return false end,
    IsNPCCrafting = function() return false end,
    -- Crafting needs a click (hardware event), as in game.
    CraftRecipe = function(recipeID, numCasts)
      if not w.hardware then
        w.blocked = w.blocked or {}
        table.insert(w.blocked, "CraftRecipe")
        w:fire("ADDON_ACTION_BLOCKED", "CheapestCrafting", "C_TradeSkillUI.CraftRecipe()")
        return
      end
      w.craftCalls = w.craftCalls or {}
      table.insert(w.craftCalls, { recipeID, numCasts })
    end,
  }

  -- Merchant
  env.GetMerchantNumItems = function() return w.merchant and #w.merchant.items or 0 end
  env.GetMerchantItemID = function(i) return w.merchant.items[i].itemID end
  env.C_MerchantFrame = { GetItemInfo = function(i) return w.merchant.items[i].info end }
  env.GetMerchantItemMaxStack = function() return 20 end
  w.bought = {}
  env.BuyMerchantItem = function(i, n)
    table.insert(w.bought, { itemID = w.merchant.items[i].itemID, count = n })
  end

  -- Mail
  env.ATTACHMENTS_MAX_SEND, env.ATTACHMENTS_MAX_RECEIVE = 12, 16
  -- Bags: bag 0 holds one stack per item in w.bags (sorted by item ID), max 20 a stack.
  local function stacks()
    local ids = {}
    for id, n in pairs(w.bags) do if n > 0 then ids[#ids + 1] = id end end
    table.sort(ids)
    local out = {}
    for _, id in ipairs(ids) do
      local n = w.bags[id]
      while n > 0 do
        out[#out + 1] = { itemID = id, stackCount = math.min(20, n) }
        n = n - math.min(20, n)
      end
    end
    return out
  end
  env.C_Container = {
    GetContainerNumSlots = function(bag) return bag == 0 and #stacks() or 0 end,
    GetContainerItemInfo = function(bag, slot) return bag == 0 and stacks()[slot] or nil end,
    PickupContainerItem = function(_, slot)
      local st = stacks()[slot]
      w.cursor = { itemID = st.itemID, count = st.stackCount }
    end,
    SplitContainerItem = function(_, slot, n) w.cursor = { itemID = stacks()[slot].itemID, count = n } end,
  }
  env.ClearCursor = function() w.cursor = nil end
  env.ClearSendMail = function() w.mail.send = {} end
  env.ClickSendMailItemButton = function(i)
    assert(w.cursor, "wowmock: nothing on the cursor")
    w.mail.send[i] = w.cursor
    w.cursor = nil
  end
  env.MailFrameTab_OnClick = function(_, tab) w.mail.tab = tab end
  env.SendMail = function(to, subject)
    w.mail.sentTo, w.mail.subject = to, subject
  end
  env.TakeInboxItem = function() end
  env.AutoLootMailItem = function() end
  env.GetSendMailItem = function(i)
    local s = w.mail.send[i]
    if s then return "x", s.itemID, 0, s.count end
  end
  env.GetSendMailItemLink = function() return nil end
  env.GetInboxHeaderInfo = function(i)
    local m = w.mail.inbox[i]
    if m then return nil, nil, m.sender end
  end
  env.GetInboxItem = function(i, a)
    local m = w.mail.inbox[i]
    local it = m and m.items[a]
    if it then return "x", it.itemID, 0, it.count end
  end
  env.GetInboxItemLink = function() return nil end

  -- Auction House (Mainline C_AuctionHouse). Searches answer on the next timer run;
  -- w.ah.silent[id] never answers, w.ah.notCommodity[id] is not a commodity.
  w.ah = { listings = data.ahListings or {}, notCommodity = {}, silent = {}, throttled = false, markup = 100,
           confirmNeedsHardware = false, queries = {}, starts = {}, confirms = {}, cancels = 0 }
  w.money = 10000000
  w.blocked = {}
  w.hardware = false
  local function later(fn) table.insert(w.timers, { at = w.now, fn = fn }) end
  local function sortedListings(id)
    local out = {}
    for i, l in ipairs(w.ah.listings[id] or {}) do out[i] = l end
    table.sort(out, function(a, b) return a.unitPrice < b.unitPrice end)
    return out
  end
  local function listed(id)
    local n = 0
    for _, l in ipairs(w.ah.listings[id] or {}) do n = n + l.quantity end
    return n
  end
  local function costOf(id, qty)
    local total = 0
    for _, l in ipairs(sortedListings(id)) do
      if qty <= 0 then break end
      local take = math.min(qty, l.quantity)
      total, qty = total + take * l.unitPrice, qty - take
    end
    return total
  end
  -- A hardware-restricted call outside a click is blocked, as in game.
  local function restricted(name, fn, always)
    return function(...)
      if (always or w.ah.confirmNeedsHardware) and not w.hardware then
        table.insert(w.blocked, name)
        w:fire("ADDON_ACTION_BLOCKED", "CheapestCrafting", name .. "()")
        return
      end
      return fn(...)
    end
  end
  env.Enum = { ItemCommodityStatus = { Unknown = 0, Item = 1, Commodity = 2 } }
  env.GetMoney = function() return w.money end
  env.C_AuctionHouse = {
    MakeItemKey = function(id) return { itemID = id, itemLevel = 0, itemSuffix = 0, battlePetSpeciesID = 0 } end,
    SendSearchQuery = function(key, sorts, separateOwnerItems)
      assert(type(key) == "table" and type(sorts) == "table" and separateOwnerItems == true, "wowmock: bad search")
      local id = key.itemID
      table.insert(w.ah.queries, id)
      if w.ah.silent[id] then return end
      later(function()
        if w.ah.notCommodity[id] then w:fire("ITEM_SEARCH_RESULTS_UPDATED", key) return end
        w:fire("COMMODITY_SEARCH_RESULTS_UPDATED", id)
      end)
    end,
    -- As on WoW: Forever: takes an item location, not an item ID.
    GetItemCommodityStatus = function(item)
      if type(item) ~= "table" then
        error("bad argument #1 to 'GetItemCommodityStatus' (Usage: local isCommodity = C_AuctionHouse.GetItemCommodityStatus(item))", 2)
      end
      return 2
    end,
    GetNumCommoditySearchResults = function(id) return #(w.ah.listings[id] or {}) end,
    GetCommoditySearchResultInfo = function(id, i)
      local l = sortedListings(id)[i]
      return l and { itemID = id, unitPrice = l.unitPrice, quantity = l.quantity, auctionID = i,
                     containsOwnerItem = l.own or false, numOwnerItems = l.own and l.quantity or 0 }
    end,
    HasFullCommoditySearchResults = function() return true end,
    RequestMoreCommoditySearchResults = function() return false end,
    IsThrottledMessageSystemReady = function() return not w.ah.throttled end,
    GetQuoteDurationRemaining = function() return w.ah.quoteLeft or 30 end,
    -- The server keeps one pending quote; w.ah.dropStart loses the answer.
    StartCommoditiesPurchase = restricted("StartCommoditiesPurchase", function(id, qty)
      table.insert(w.ah.starts, { itemID = id, quantity = qty })
      w.ah.pending = { itemID = id, quantity = qty }
      if w.ah.dropStart then return end
      later(function()
        if qty > listed(id) then w:fire("COMMODITY_PRICE_UNAVAILABLE") return end
        local total = math.floor(costOf(id, qty) * w.ah.markup / 100)
        w:fire("COMMODITY_PRICE_UPDATED", math.floor(total / qty), total)
      end)
    end, true),
    ConfirmCommoditiesPurchase = restricted("ConfirmCommoditiesPurchase", function(id, qty)
      table.insert(w.ah.confirms, { itemID = id, quantity = qty })
      local p = w.ah.pending
      w.ah.pending = nil
      later(function()
        -- Confirm must match the pending quote (same item and quantity), as in game.
        if w.ah.failNext or not p or p.itemID ~= id or p.quantity ~= qty or (w.ah.quoteLeft or 30) <= 0 then
          w.ah.failNext = nil
          w:fire("COMMODITY_PURCHASE_FAILED")
          return
        end
        local total = math.floor(costOf(id, qty) * w.ah.markup / 100)
        local left = qty
        for _, l in ipairs(sortedListings(id)) do
          local take = math.min(left, l.quantity)
          l.quantity, left = l.quantity - take, left - take
        end
        w.money = w.money - total
        w.bags[id] = (w.bags[id] or 0) + qty
        w:fire("COMMODITY_PURCHASE_SUCCEEDED")
        w:fire("BAG_UPDATE_DELAYED")
      end)
    end),
    CancelCommoditiesPurchase = function() w.ah.cancels = w.ah.cancels + 1; w.ah.pending = nil end,
  }

  if data.tsm then
    env.TSM_API = { GetCustomPriceValue = function(_, s)
      local id = tonumber(s:match("i:(%d+)"))
      return data.tsm[id]
    end }
  end
  return w
end

-- Loads every Lua file the TOC lists into this world.
function World:load()
  self.ns = {}
  for _, path in ipairs(M.tocFiles()) do
    local chunk = assert(loadfile(path))
    setfenv(chunk, self.env)
    chunk("CheapestCrafting", self.ns)
  end
  return self
end

function World:login()
  self:load()
  local a = self.addon
  a:OnInitialize()
  a:OnEnable()
  self:fire("PLAYER_ENTERING_WORLD")
  self:runTimers()
  return self
end

function World:fire(event, ...)
  for _, h in pairs(self.events[event] or {}) do h(event, ...) end
end

function World:trigger(event, ...)
  for _, cb in ipairs(self.registry[event] or {}) do cb.fn(cb.owner, ...) end
end

-- Runs due timers (and timers they schedule); advance moves the clock first.
function World:runTimers(advance)
  self.now = self.now + (advance or 10)
  for _ = 1, 1000 do
    local due
    for i, t in ipairs(self.timers) do
      if t.at <= self.now then due = i break end
    end
    if not due then return end
    local t = table.remove(self.timers, due)
    t.fn()
  end
  error("wowmock: timers never settle")
end

function World:slashCmd(cmd, input)
  self.slash[cmd](input or "")
  self:runTimers()
end

-- The Blizzard profession window (load-on-demand) opening on a trade skill.
function World:openProfession(trade)
  local env = self.env
  if not env.ProfessionsFrame then
    local pf = newObj(self, "Frame", "ProfessionsFrame", env.UIParent)
    pf:SetSize(940, 600)
    pf.__shown = false
    local form = newObj(self, "Frame", nil, pf)
    form.__fields = { GetRecipeInfo = function() return self.selected and { recipeID = self.selected } end }
    pf.__fields = { CraftingPage = { SchematicForm = form } }
    env.ProfessionsFrame = pf
    self:fire("ADDON_LOADED", "Blizzard_Professions")
  end
  self.trade = trade
  env.ProfessionsFrame:Show()
  self:fire("TRADE_SKILL_SHOW")
  self:fire("TRADE_SKILL_LIST_UPDATE")
  self:runTimers()
end

function World:closeProfession()
  self.trade = nil
  self.env.ProfessionsFrame:Hide()
  self:fire("TRADE_SKILL_CLOSE")
  self:runTimers()
end

function World:selectRecipe(recipeID)
  self.selected = recipeID
  self:trigger("ProfessionsRecipeListMixin.Event.OnRecipeSelected", { recipeID = recipeID })
  self:runTimers()
end

-- The Blizzard Auction House (load-on-demand) opening and closing.
function World:openAH()
  local env = self.env
  if not env.AuctionHouseFrame then
    local f = newObj(self, "Frame", "AuctionHouseFrame", env.UIParent)
    f:SetSize(800, 540)
    f.__shown = false
    env.AuctionHouseFrame = f
    self:fire("ADDON_LOADED", "Blizzard_AuctionHouseUI")
  end
  env.AuctionHouseFrame:Show()
  self:fire("AUCTION_HOUSE_SHOW")
  self:runTimers()
end

function World:closeAH()
  self.env.AuctionHouseFrame:Hide()
  self:fire("AUCTION_HOUSE_CLOSED")
  self:runTimers()
end

-- Every shown text under frame (only through shown frames), in creation order.
function M.texts(frame)
  local out = {}
  local function walk(o)
    if not o.__shown then return end
    if o.__text and o.__text ~= "" then out[#out + 1] = o.__text end
    if o.__fs and o.__fs.__text then out[#out + 1] = o.__fs.__text end
    for _, r in ipairs(o.__regions) do walk(r) end
    for _, c in ipairs(o.__children) do walk(c) end
  end
  walk(frame)
  return out
end

function M.joined(frame)
  return table.concat(M.texts(frame), "\n")
end

-- The first shown, enabled button under frame whose text contains label.
function M.findButton(frame, label)
  local found
  local function walk(o)
    if found or not o.__shown then return end
    local text = o.__text or (o.__fs and o.__fs.__text)
    if (o.__kind == "Button" or o.__kind == "CheckButton") and text and text:find(label, 1, true) then
      found = o
      return
    end
    for _, c in ipairs(o.__children) do walk(c) end
  end
  walk(frame)
  return found
end

-- Every shown object under frame that matches pred.
function M.findAll(frame, pred)
  local out = {}
  local function walk(o)
    if not o.__shown then return end
    if pred(o) then out[#out + 1] = o end
    for _, r in ipairs(o.__regions) do walk(r) end
    for _, c in ipairs(o.__children) do walk(c) end
  end
  walk(frame)
  return out
end

return M
