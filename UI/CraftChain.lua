-- Craft Chain window: our own AceGUI frame anchored to the right of the profession
-- window, shown and hidden with it (observed via HookScript; Blizzard's frame is
-- never moved, hidden or changed).
local _, ns = ...
local App = ns.App
local AceGUI = LibStub("AceGUI-3.0")

local GREEN = "|cff20ff20"
local GREY = "|cff888888"
local ORANGE = "|cffff9933"

local MARKERS = {
  loop = "loop", depth = "depth limit", noprice = "no price — scrape at AH", guildie = "guildie can craft",
}

local CraftChain = { state = { choices = {}, crafterChoices = {}, expanded = {}, quantity = 1, tab = "chain",
                               scroll = {} } }
ns.CraftChain = CraftChain

local function copy(t)
  local out = {}
  for k, v in pairs(t or {}) do out[k] = v end
  return out
end

local function label(container, text, width, fontObject)
  local w = AceGUI:Create("Label")
  w:SetText(text)
  if width then w:SetWidth(width) else w:SetFullWidth(true) end
  if fontObject then w:SetFontObject(fontObject) end
  container:AddChild(w)
  return w
end

local function link(container, text, width, onClick)
  local w = AceGUI:Create("InteractiveLabel")
  w:SetText(text)
  w:SetWidth(width)
  w:SetHighlight("Interface\\QuestFrame\\UI-QuestTitleHighlight")
  w:SetCallback("OnClick", onClick)
  container:AddChild(w)
  return w
end

function ns.FormatAge(seconds)
  if seconds == nil then return nil end
  if seconds < 3600 then return math.floor(seconds / 60) .. "m" end
  if seconds < 86400 then return math.floor(seconds / 3600) .. "h" end
  return math.floor(seconds / 86400) .. "d"
end

local function nodeIndex(node, out)
  out[node.path] = node
  for _, c in ipairs(node.children or {}) do nodeIndex(c, out) end
  return out
end

local function parentPath(path)
  return path:match("^(.*)/[^/]+$")
end

-- Owned crafters then guildies, for the crafter label's click-to-cycle.
local function crafterCandidates(node, holder)
  local ctx = ns.Session.context(App.global, App.charKey)
  local out = ns.RecipeDB.ownedCrafters(App.global, node.recipeID, ctx, holder)
  for _, g in ipairs(node.guildies or {}) do out[#out + 1] = g end
  return out
end

local function costText(prefix, cost, isCheaper)
  local text = prefix .. ns.Money.format(cost)
  if isCheaper then return GREEN .. text .. "|r" end
  return text
end

function CraftChain:drawRow(scroll, row, byPath)
  local node, S = row.node, self.state
  local isRoot = parentPath(row.path) == nil
  local line = AceGUI:Create("SimpleGroup")
  line:SetFullWidth(true)
  line:SetLayout("Flow")

  if row.indent > 0 then label(line, "", row.indent * 12) end
  if row.expandable then
    link(line, row.expanded and "[-]" or "[+]", 24, function()
      S.expanded[row.path] = not row.expanded
      App:Later(function() self:render() end)
    end)
  else
    label(line, "", 24)
  end

  local have = ""
  if row.actual == nil then
    have = GREY .. " (covered)|r"
  elseif (row.actual.owned or 0) > 0 then
    have = GREY .. " (have " .. row.actual.owned .. ")|r"
  end
  label(line, row.name .. " ×" .. node.needed .. have, math.max(120, 240 - row.indent * 12))
  label(line, costText("Buy: ", node.buyCost, row.cheaper == "buy"), 110)
  if node.recipeID then
    label(line, costText("Craft: ", node.craftCost, row.cheaper == "craft"), 110)
  else
    label(line, "", 110)
  end

  local craftable = node.recipeID and node.crafter ~= nil and node.flag ~= "loop" and node.flag ~= "depth"
  if not isRoot and (craftable or S.choices[row.path] ~= nil) then
    local current = node.choice == "craft" and "Crafting" or "Buying"
    link(line, "[" .. current .. "]", 80, function()
      ns.ChainView.toggleChoice(S.choices, row)
      App:Later(function() self:render() end)
    end)
  end

  if not isRoot and node.recipeID and (node.choice == "craft" or #(node.guildies or {}) > 0) then
    local parent = byPath[parentPath(row.path)]
    local holder = parent and parent.crafter or App.charKey
    local who = node.crafter or "nobody"
    link(line, GREY .. "by|r " .. who, 130, function()
      local candidates = crafterCandidates(node, holder)
      S.crafterChoices[row.path] = ns.ChainView.nextCrafter(candidates, S.crafterChoices[row.path], node.crafter)
      App:Later(function() self:render() end)
    end)
  end

  if row.marker then label(line, ORANGE .. MARKERS[row.marker] .. "|r", 160) end
  scroll:AddChild(line)
end

function CraftChain:drawChain(container)
  local S = self.state
  local scroll = AceGUI:Create("ScrollFrame")
  scroll:SetLayout("List")
  scroll:SetStatusTable(S.scroll)
  container:AddChild(scroll)

  local recipeID = App.selectedRecipeID
  local recipe = recipeID and App.global.recipes[recipeID]
  if not recipe then
    label(scroll, recipeID and "This recipe has not been recorded yet (or makes no item)." or "Select a recipe",
          nil, GameFontNormalLarge)
    return
  end
  label(scroll, recipe.name or ("Recipe #" .. recipeID), nil, GameFontNormalLarge)

  local qty = AceGUI:Create("EditBox")
  qty:SetLabel("How many to make")
  qty:SetWidth(140)
  qty:SetText(tostring(S.quantity))
  qty:SetCallback("OnEnterPressed", function(_, _, value)
    local n = tonumber(value)
    S.quantity = (n and n >= 1) and math.floor(n) or 1
    App:Later(function() self:render() end)
  end)
  scroll:AddChild(qty)

  local chain = App:Chain(recipeID, S.quantity, S.choices, S.crafterChoices)
  local result, profit, sell = chain.result, chain.profit, chain.sell
  local byPath = nodeIndex(result.market, {})
  for _, row in ipairs(ns.ChainView.rows(result, S.expanded, function(id) return App:NameOf(id) end)) do
    self:drawRow(scroll, row, byPath)
  end

  local heading = AceGUI:Create("Heading")
  heading:SetText("Raw materials")
  heading:SetFullWidth(true)
  scroll:AddChild(heading)
  local raw = ns.ChainView.summary(result)
  if #raw == 0 then label(scroll, GREY .. "Nothing to buy — you have everything.|r") end
  for _, r in ipairs(raw) do
    label(scroll, r.quantity .. " × " .. (App:NameOf(r.itemID) or ("Item #" .. r.itemID)))
  end
  local leftovers = {}
  for itemID, n in pairs(result.leftovers or {}) do leftovers[#leftovers + 1] = { itemID = itemID, n = n } end
  table.sort(leftovers, function(a, b) return a.itemID < b.itemID end)
  for _, l in ipairs(leftovers) do
    label(scroll, GREY .. "Left over: " .. l.n .. " × " .. (App:NameOf(l.itemID) or ("Item #" .. l.itemID)) .. "|r")
  end

  local ph = AceGUI:Create("Heading")
  ph:SetText("Profit")
  ph:SetFullWidth(true)
  scroll:AddChild(ph)
  local M = ns.Money.format
  label(scroll, "Base crafting cost: " .. M(profit.baseCost))
  label(scroll, "Full chain cost: " .. M(profit.fullChainCost))
  label(scroll, "Saved by crafting: " .. M(profit.saved))
  local source = sell.source == "adapter" and ns.PriceSources.resolve(App.profile.priceSource, _G) or sell.source
  local meta = {}
  if source then meta[#meta + 1] = source end
  if sell.age then meta[#meta + 1] = ns.FormatAge(sell.age) end
  local metaText = #meta > 0 and (" (" .. table.concat(meta, ", ") .. ")") or ""
  label(scroll, "AH sell: " .. M(sell.unit) .. metaText .. " × " .. profit.quantityMade .. " = " .. M(profit.sellTotal))
  label(scroll, "Profit: " .. M(profit.profit), nil, GameFontNormalLarge)
  label(scroll, GREY .. "after 5% AH cut|r", nil, GameFontDisableSmall)

  local add = AceGUI:Create("Button")
  add:SetText("Add to Shopping List")
  add:SetWidth(200)
  add:SetCallback("OnClick", function()
    ns.Session.addPlan(App.global, recipeID, S.quantity, copy(S.choices), copy(S.crafterChoices), App.charKey, time())
    App:Say("Added " .. S.quantity .. " × " .. (recipe.name or recipeID) .. " to the shopping list")
    App:Later(function() App:SnapshotCounts() end)
  end)
  scroll:AddChild(add)
end

function CraftChain:drawTasks(container)
  ns.TaskListView.render(container)
end

function CraftChain:render()
  if not (self.tabs and self.frame and self.frame:IsShown()) then return end
  self.tabs:ReleaseChildren()
  if self.state.tab == "tasks" then self:drawTasks(self.tabs) else self:drawChain(self.tabs) end
end

function CraftChain:refresh()
  self:render()
end

function CraftChain:create()
  if self.widget then return end
  local f = AceGUI:Create("Frame")
  f:SetTitle("Cheapest Crafting")
  f:SetLayout("Fill")
  f:SetWidth(720)
  f:EnableResize(false)
  -- Our close button only hides our own frame; it comes back with the profession window.
  f:SetCallback("OnClose", function() end)
  f.frame:SetFrameStrata("HIGH")  -- AceGUI uses FULLSCREEN_DIALOG; stay below the game's popups
  local tabs = AceGUI:Create("TabGroup")
  tabs:SetLayout("Fill")
  tabs:SetTabs({ { text = "Chain", value = "chain" }, { text = "Task List", value = "tasks" } })
  tabs:SetCallback("OnGroupSelected", function(_, _, value)
    self.state.tab = value
    self:render()
  end)
  f:AddChild(tabs)
  self.widget, self.frame, self.tabs = f, f.frame, tabs
  tabs:SelectTab(self.state.tab)
end

function CraftChain:showWithProfessions()
  self:create()
  self.widget:Show()
  self.frame:ClearAllPoints()
  self.frame:SetPoint("TOPLEFT", ProfessionsFrame, "TOPRIGHT", 4, 0)
  self.widget:SetHeight(ProfessionsFrame:GetHeight())
  self:render()
end

function CraftChain:hide()
  if self.widget then self.widget:Hide() end
end

local hooked = false
local function hookProfessions()
  if hooked or not ProfessionsFrame then return end
  hooked = true
  ProfessionsFrame:HookScript("OnShow", function() CraftChain:showWithProfessions() end)
  ProfessionsFrame:HookScript("OnHide", function() CraftChain:hide() end)
  if ProfessionsFrame:IsShown() then CraftChain:showWithProfessions() end
end

App:OnEnableDo(function(app)
  local events = {}
  LibStub("AceEvent-3.0"):Embed(events)
  hookProfessions()
  if not hooked then
    app:SafeRegister(events, "ADDON_LOADED", function(_, name)
      if name == "Blizzard_Professions" then
        hookProfessions()
        events:UnregisterEvent("ADDON_LOADED")
      end
    end)
  end
  events:RegisterMessage("CC_RECIPE_SELECTED", function()
    local S = CraftChain.state
    S.choices, S.crafterChoices, S.expanded = {}, {}, {}
    CraftChain:render()
  end)
  app:RegisterWindow(CraftChain)
end)
