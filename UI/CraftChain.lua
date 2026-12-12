-- Craft Chain window: our own game-style window anchored to the right of the profession
-- window and shown/hidden with it (observed via HookScript; Blizzard's frame is never
-- moved, hidden or changed). Tabs: Chain and Task List.
local _, ns = ...
local App = ns.App
local Kit = ns.Kit

local WIDTH = 700
local CONTENT_WIDTH = WIDTH - 50
local ROW = 20
local INDENT = 14

-- Table columns (x from the content's left edge, widths).
local COL = {
  name = { x = 4, w = 250 }, need = { x = 256, w = 74 }, buy = { x = 334, w = 88 },
  craft = { x = 426, w = 88 }, use = { x = 522, w = 54 }, crafter = { x = 582, w = 68 },
}

local MARKERS = {
  loop = "loop", depth = "depth limit", noprice = "no price — scrape at AH", guildie = "guildie can craft",
}

local CraftChain = { state = { choices = {}, crafterChoices = {}, expanded = {}, quantity = 1, tab = 1 } }
ns.CraftChain = CraftChain

local function copy(t)
  local out = {}
  for k, v in pairs(t or {}) do out[k] = v end
  return out
end

local function nodeIndex(node, out)
  out[node.path] = node
  for _, c in ipairs(node.children or {}) do nodeIndex(c, out) end
  return out
end

local function parentPath(path)
  return path:match("^(.*)/[^/]+$")
end

local function crafterCandidates(node, holder)
  local ctx = ns.Session.context(App.global, App.charKey)
  local out = ns.RecipeDB.ownedCrafters(App.global, node.recipeID, ctx, holder)
  for _, g in ipairs(node.guildies or {}) do out[#out + 1] = g end
  return out
end

local function later(fn) App:Later(fn) end

function CraftChain:redraw()
  later(function() self:render() end)
end

-- One table row of the reagent tree.
function CraftChain:drawRow(c, row, byPath, index)
  local node, S = row.node, self.state
  local isRoot = parentPath(row.path) == nil
  local y = c.y
  if index % 2 == 0 then c:Stripe(y, ROW) end

  local x = COL.name.x + row.indent * INDENT
  if row.expandable then
    local a = c:Arrow(x, y + 3, row.expanded, function()
      S.expanded[row.path] = not row.expanded
      self:redraw()
    end)
    a.ccPath = row.path
  end
  x = x + 16
  c:Icon(x, y + 1, 18, node.itemID)
  x = x + 22
  local covered = row.actual == nil
  local name = covered and (Kit.GREY .. row.name .. "|r") or row.name
  c:Text(x, y + 2, COL.name.x + COL.name.w - x, name)

  local need = tostring(node.needed)
  if covered then
    need = Kit.GREY .. need .. " (have)|r"
  elseif (row.actual.owned or 0) > 0 then
    need = need .. Kit.GREY .. " (have " .. row.actual.owned .. ")|r"
  end
  c:Text(COL.need.x, y + 2, COL.need.w, need, { justify = "RIGHT" })

  local craftable = node.recipeID ~= nil and node.crafter ~= nil and node.flag ~= "loop" and node.flag ~= "depth"
  local cheaper = row.cheaper
  if not craftable and cheaper == "craft" then cheaper = node.buyCost ~= nil and "buy" or nil end
  local buy = Kit.Money(node.buyCost)
  if cheaper == "buy" and node.buyCost ~= nil then buy = Kit.GREEN .. Kit.Money(node.buyCost) .. "|r" end
  c:Text(COL.buy.x, y + 2, COL.buy.w, buy, { justify = "RIGHT" })
  if node.recipeID then
    local craft = Kit.Money(node.craftCost)
    if not craftable then
      craft = Kit.GREY .. Kit.Money(node.craftCost) .. "|r"
    elseif cheaper == "craft" and node.craftCost ~= nil then
      craft = Kit.GREEN .. Kit.Money(node.craftCost) .. "|r"
    end
    c:Text(COL.craft.x, y + 2, COL.craft.w, craft, { justify = "RIGHT" })
  end

  if not isRoot and (craftable or S.choices[row.path] ~= nil) then
    local using = node.choice == "craft" and "Craft" or "Buy"
    local b = c:Button(COL.use.x, y + 1, COL.use.w, ROW - 2, using, function()
      ns.ChainView.toggleChoice(S.choices, row)
      self:redraw()
    end)
    b.ccChoicePath = row.path
  elseif isRoot then
    c:Text(COL.use.x, y + 2, COL.use.w, "Craft", { justify = "CENTER" })
  end

  local showCrafter = not isRoot and node.recipeID and node.choice == "craft" and node.crafter
  if showCrafter or (not isRoot and row.marker == "guildie") then
    local parent = byPath[parentPath(row.path)]
    local holder = parent and parent.crafter or App.charKey
    local label = node.crafter or (Kit.ORANGE .. MARKERS.guildie .. "|r")
    c:Link(COL.crafter.x, y + 2, COL.crafter.w, label, function()
      local candidates = crafterCandidates(node, holder)
      S.crafterChoices[row.path] = ns.ChainView.nextCrafter(candidates, S.crafterChoices[row.path], node.crafter)
      self:redraw()
    end, "Click to choose who crafts this")
  elseif row.marker then
    c:Text(COL.crafter.x, y + 2, COL.crafter.w + 40, Kit.ORANGE .. MARKERS[row.marker] .. "|r")
  elseif isRoot then
    c:Text(COL.crafter.x, y + 2, COL.crafter.w, App.charKey)
  end
  c.y = c.y + ROW
end

-- Label left, value right (the profit panel).
local function pair(c, label, value, opts)
  opts = opts or {}
  local font = opts.font or GameFontHighlight
  local h = opts.height or 18
  c:Text(24, c.y, 300, label, { font = font, height = h })
  c:Text(c.width - 330, c.y, 300, value, { font = font, justify = "RIGHT", height = h })
  c.y = c.y + h + 2
end

function CraftChain:drawChain(c)
  local S = self.state
  local recipeID = App.selectedRecipeID
  local recipe = recipeID and App.global.recipes[recipeID]
  self.add:SetShown(recipe ~= nil)
  if not recipe then
    self.recipeIcon:Hide()
    self.recipeName:SetText(recipeID and "This recipe has not been recorded yet (or makes no item)."
                            or "Select a recipe")
    c.y = 8
    return
  end
  self.recipeIcon:Show()
  self.recipeIcon:SetTexture(Kit.ItemIcon(recipe.output.itemID))
  self.recipeName:SetText(recipe.name or ("Recipe #" .. recipeID))

  local chain = App:Chain(recipeID, S.quantity, S.choices, S.crafterChoices)
  local result, profit, sell = chain.result, chain.profit, chain.sell

  -- Column headings
  c.y = 2
  local hdr = { font = GameFontNormalSmall }
  c:Text(COL.name.x, c.y, COL.name.w, "Item", hdr)
  c:Text(COL.need.x, c.y, COL.need.w, "Need", { font = GameFontNormalSmall, justify = "RIGHT" })
  c:Text(COL.buy.x, c.y, COL.buy.w, "Buy", { font = GameFontNormalSmall, justify = "RIGHT" })
  c:Text(COL.craft.x, c.y, COL.craft.w, "Craft", { font = GameFontNormalSmall, justify = "RIGHT" })
  c:Text(COL.use.x, c.y, COL.use.w, "Use", { font = GameFontNormalSmall, justify = "CENTER" })
  c:Text(COL.crafter.x, c.y, COL.crafter.w, "Crafter", hdr)
  c.y = c.y + 16
  c:Divider(c.y)
  c.y = c.y + 3

  local byPath = nodeIndex(result.market, {})
  local rows = ns.ChainView.rows(result, S.expanded, function(id) return App:NameOf(id) end)
  for i, row in ipairs(rows) do self:drawRow(c, row, byPath, i) end

  -- Raw materials, two columns of icon + "N × name"
  c:Header("Raw materials")
  local raw = ns.ChainView.summary(result)
  if #raw == 0 then
    c:Text(8, c.y, c.width - 16, Kit.GREY .. "Nothing to buy — you have everything.|r")
    c.y = c.y + 18
  end
  local half = math.floor(c.width / 2)
  for i, r in ipairs(raw) do
    local x = (i % 2 == 1) and 8 or half
    c:Icon(x, c.y, 18, r.itemID)
    c:Text(x + 24, c.y + 1, half - 32, r.quantity .. " × " .. Kit.ItemName(r.itemID))
    if i % 2 == 0 or i == #raw then c.y = c.y + 22 end
  end
  local leftovers = {}
  for itemID, n in pairs(result.leftovers or {}) do leftovers[#leftovers + 1] = { itemID = itemID, n = n } end
  table.sort(leftovers, function(a, b) return a.itemID < b.itemID end)
  for _, l in ipairs(leftovers) do
    c:Icon(8, c.y, 18, l.itemID)
    c:Text(32, c.y + 1, c.width - 40, Kit.GREY .. "Left over: " .. l.n .. " × " .. Kit.ItemName(l.itemID) .. "|r")
    c.y = c.y + 22
  end

  -- Profit panel
  c:Header("Profit")
  pair(c, "Base crafting cost", Kit.Money(profit.baseCost))
  pair(c, "Full chain cost", Kit.Money(profit.fullChainCost))
  local saved = Kit.Money(profit.saved)
  if profit.saved and profit.saved > 0 then saved = Kit.GREEN .. "+|r" .. saved end
  pair(c, "Saved by crafting", saved)
  local source = sell.source == "adapter" and ns.PriceSources.resolve(App.profile.priceSource, _G) or sell.source
  local meta = {}
  if source then meta[#meta + 1] = source end
  if sell.age then meta[#meta + 1] = Kit.Age(sell.age) .. " old" end
  local metaText = #meta > 0 and (Kit.GREY .. " (" .. table.concat(meta, ", ") .. ")|r") or ""
  pair(c, "AH sell price" .. metaText, Kit.Money(sell.unit) .. Kit.GREY .. " each|r")
  pair(c, "AH sell total (× " .. profit.quantityMade .. ")", Kit.Money(profit.sellTotal))
  c.y = c.y + 2
  c:Divider(c.y)
  c.y = c.y + 4
  local value = Kit.Money(profit.profit)
  if profit.profit ~= nil then
    value = (profit.profit >= 0 and Kit.GREEN or Kit.RED) .. Kit.Money(profit.profit) .. "|r"
  end
  pair(c, "Profit", value, { font = GameFontNormalLarge, height = 22 })
  c:Text(c.width - 330, c.y - 2, 300, Kit.GREY .. "after 5% AH cut|r", { font = GameFontDisableSmall, justify = "RIGHT" })
  c.y = c.y + 18
end

function CraftChain:render()
  if not (self.frame and self.frame:IsShown()) then return end
  local c = self.canvas
  c:Reset()
  local chainTab = self.state.tab == 1
  self.quantityLabel:SetShown(chainTab)
  self.quantity:SetShown(chainTab)
  self.quantityUp:SetShown(chainTab)
  self.quantityDown:SetShown(chainTab)
  if chainTab then
    self:drawChain(c)
  else
    self.add:Hide()
    self.recipeIcon:Hide()
    self.recipeName:SetText("Task List")
    ns.TaskListView.render(c)
  end
  c:Finish()
end

function CraftChain:refresh()
  self:render()
end

function CraftChain:create()
  if self.frame then return end
  local f = Kit.Window("CheapestCraftingChain", "Cheapest Crafting", WIDTH, 600)
  self.frame = f

  self.recipeIcon = f:CreateTexture(nil, "ARTWORK")
  self.recipeIcon:SetSize(28, 28)
  self.recipeIcon:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -28)
  self.recipeName = f:CreateFontString(nil, "OVERLAY")
  self.recipeName:SetFontObject(GameFontNormalLarge)
  self.recipeName:SetJustifyH("LEFT")
  self.recipeName:SetPoint("LEFT", self.recipeIcon, "RIGHT", 8, 0)
  self.recipeName:SetWidth(WIDTH - 280)

  self.quantity = Kit.Spinner(f, "CheapestCraftingChainQuantity", self.state.quantity, function(n)
    self.state.quantity = n
    self:render()
  end)
  self.quantity:SetPoint("TOPRIGHT", f, "TOPRIGHT", -36, -32)
  self.quantityUp = _G.CheapestCraftingChainQuantityUp
  self.quantityDown = _G.CheapestCraftingChainQuantityDown
  self.quantityLabel = f:CreateFontString(nil, "OVERLAY")
  self.quantityLabel:SetFontObject(GameFontNormal)
  self.quantityLabel:SetPoint("RIGHT", self.quantity, "LEFT", -10, 0)
  self.quantityLabel:SetText("How many to make")

  local inset = Kit.PlaceInset(f, 64, 28)
  local _, content = Kit.Scroll(inset, CONTENT_WIDTH)
  self.canvas = Kit.Canvas(content, CONTENT_WIDTH)

  self.add = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
  self.add:SetSize(170, 22)
  self.add:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -8, 4)
  self.add:SetText("Add to Shopping List")
  self.add:SetScript("OnClick", function()
    local S = self.state
    local recipeID = App.selectedRecipeID
    local recipe = recipeID and App.global.recipes[recipeID]
    if not recipe then return end
    ns.Session.addPlan(App.global, recipeID, S.quantity, copy(S.choices), copy(S.crafterChoices), App.charKey, time())
    App:Say("Added " .. S.quantity .. " × " .. (recipe.name or recipeID) .. " to the shopping list")
    later(function() App:SnapshotCounts() end)
  end)

  Kit.Tabs(f, { "Chain", "Task List" }, function(id)
    self.state.tab = id
    self:render()
  end)
  f:SetScript("OnShow", function() self:render() end)
end

function CraftChain:showWithProfessions()
  self:create()
  local f = self.frame
  f:ClearAllPoints()
  f:SetPoint("TOPLEFT", ProfessionsFrame, "TOPRIGHT", 2, 0)
  f:SetHeight(math.max(400, ProfessionsFrame:GetHeight() or 600))
  f:Show()
  self:render()
end

function CraftChain:hide()
  if self.frame then self.frame:Hide() end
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
