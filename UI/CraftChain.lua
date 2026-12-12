-- Chain tab of the Cheapest Crafting window: the reagent tree for the recipe selected
-- in the profession window, the Cheapest Build List, the profit panel and "Add to
-- Task List". Click a Buy or Craft cost to choose it for that line (the chosen one
-- has a gold box; the cheaper one is green).
local _, ns = ...
local App = ns.App
local Kit = ns.Kit
local Window = ns.Window

local ROW = 20
local INDENT = 14

-- Reagent tree columns (x from the content's left edge, widths).
local COL = {
  name = { x = 4, w = 280 }, need = { x = 288, w = 70 }, buy = { x = 366, w = 96 },
  craft = { x = 470, w = 96 }, crafter = { x = 578, w = 92 },
}
-- Cheapest Build List columns.
local BUILD = {
  item = { x = 4, w = 250 }, need = { x = 258, w = 50 }, have = { x = 312, w = 50 }, toBuy = { x = 366, w = 60 },
  source = { x = 432, w = 66 }, each = { x = 502, w = 78 }, total = { x = 584, w = 84 },
}

local MARKERS = {
  loop = "loop", depth = "depth limit", noprice = "no price — scrape at AH", guildie = "guildie can craft",
}
local SELECTED = { 1, 0.82, 0, 0.18 }

local CraftChain = { state = { choices = {}, crafterChoices = {}, expanded = {}, quantity = 1 } }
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

local function heading(c, col, text, justify)
  c:Text(col.x, c.y, col.w, text, { font = GameFontNormalSmall, justify = justify or "RIGHT" })
end

-- One Buy or Craft cost cell. kind: "buy"|"craft".
function CraftChain:costCell(c, y, row, kind, cost, opts)
  local col = COL[kind]
  local numColor
  if opts.cheaper then
    numColor = Kit.GREEN
  elseif not opts.selected then
    numColor = Kit.GREY
  end
  local text = Kit.Money(cost, numColor)
  if opts.approx then text = "~" .. text end   -- an AH estimate, not a recent scrape
  if opts.selected then c:Box(col.x + 4, y, col.w - 2, ROW - 1, unpack(SELECTED)) end
  if opts.choosable then
    local tip = kind == "buy" and "Click to buy this" or "Click to craft this"
    local b = c:Link(col.x, y + 2, col.w, text, function()
      self.state.choices[row.path] = kind
      Window:redraw()
    end, tip, "RIGHT")
    b.ccChoicePath, b.ccChoice = row.path, kind
    b.ccSelected, b.ccCheaper = opts.selected and true or false, opts.cheaper and true or false
  else
    c:Text(col.x, y + 2, col.w, text, { justify = "RIGHT" })
  end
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
      Window:redraw()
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
  local haveAll = false   -- everything this line needs is already owned
  if row.unneeded or covered then
    need = Kit.GREY .. "not needed|r"   -- a line above is bought, or covered by owned items
  else
    -- Owned items: craft lines take them in the solver; bought lines take them here,
    -- in row order, from what is left of the inventory.
    local owned = row.actual.owned or 0
    if not isRoot and node.choice ~= "craft" then
      owned = math.min(self.unclaimed[node.itemID] or 0, node.needed)
      self.unclaimed[node.itemID] = (self.unclaimed[node.itemID] or 0) - owned
    end
    if owned > 0 then need = need .. Kit.GREY .. " (have " .. owned .. ")|r" end
    haveAll = not isRoot and owned >= node.needed
  end
  c:Text(COL.need.x, y + 2, COL.need.w, need, { justify = "RIGHT" })

  local craftable = node.recipeID ~= nil and node.crafter ~= nil and node.flag ~= "loop" and node.flag ~= "depth"
  local cheaper = row.cheaper
  if not craftable and cheaper == "craft" then cheaper = node.buyCost ~= nil and "buy" or nil end
  -- The product line too: buying it outright wins when that is cheaper.
  local choosable = craftable or (isRoot and node.buyCost ~= nil)
  local choice = node.choice
  -- Lines you aren't buying or crafting (owned in full, or under such a line or a bought
  -- one): no gold box and no green, the costs are only for reference.
  local idle = row.unneeded or covered or haveAll
  if idle then choice, cheaper = nil, nil end
  self:costCell(c, y, row, "buy", node.buyCost, {
    cheaper = cheaper == "buy" and node.buyCost ~= nil, selected = choice == "buy", choosable = choosable,
    approx = self.approx and self.approx(node.itemID, node.needed) })
  if node.recipeID then
    self:costCell(c, y, row, "craft", node.craftCost, {
      cheaper = craftable and cheaper == "craft" and node.craftCost ~= nil,
      selected = choice == "craft" and craftable, choosable = choosable })
  end

  local showCrafter = not isRoot and node.recipeID and node.choice == "craft" and node.crafter
  if showCrafter or (not isRoot and row.marker == "guildie") then
    local parent = byPath[parentPath(row.path)]
    local holder = parent and parent.crafter or App.charKey
    local label = node.crafter or (Kit.ORANGE .. MARKERS.guildie .. "|r")
    c:Link(COL.crafter.x, y + 2, COL.crafter.w, label, function()
      local candidates = crafterCandidates(node, holder)
      S.crafterChoices[row.path] = ns.ChainView.nextCrafter(candidates, S.crafterChoices[row.path], node.crafter)
      Window:redraw()
    end, "Click to choose who crafts this")
  elseif row.marker then
    c:Text(COL.crafter.x, y + 2, COL.crafter.w + 40, Kit.ORANGE .. MARKERS[row.marker] .. "|r")
  elseif isRoot then
    c:Text(COL.crafter.x, y + 2, COL.crafter.w, App.charKey)
  end
  c.y = c.y + ROW
end

-- The Cheapest Build List: what to buy for this chain, as a table.
local function drawBuildList(c, build, leftovers)
  c:Header("Cheapest Build List")
  if #build.rows == 0 then
    c:Text(8, c.y, c.width - 16, Kit.GREY .. "Nothing to buy — everything is crafted from what you have.|r")
    c.y = c.y + 18
  else
    heading(c, BUILD.item, "Item", "LEFT")
    heading(c, BUILD.need, "Need"); heading(c, BUILD.have, "Have"); heading(c, BUILD.toBuy, "To buy")
    heading(c, BUILD.source, "From"); heading(c, BUILD.each, "Each"); heading(c, BUILD.total, "Total")
    c.y = c.y + 16
    for i, r in ipairs(build.rows) do
      local y = c.y
      if i % 2 == 0 then c:Stripe(y, ROW) end
      c:Icon(BUILD.item.x, y + 1, 18, r.itemID)
      c:Text(BUILD.item.x + 24, y + 2, BUILD.item.w - 24, Kit.ItemName(r.itemID))
      c:Text(BUILD.need.x, y + 2, BUILD.need.w, tostring(r.quantity), { justify = "RIGHT" })
      c:Text(BUILD.have.x, y + 2, BUILD.have.w, r.have > 0 and tostring(r.have) or (Kit.GREY .. "0|r"),
             { justify = "RIGHT" })
      c:Text(BUILD.toBuy.x, y + 2, BUILD.toBuy.w, tostring(r.toBuy), { justify = "RIGHT" })
      local from = r.source == "vendor" and "Vendor" or (r.source == "ah" and "AH" or (Kit.ORANGE .. "?|r"))
      c:Text(BUILD.source.x, y + 2, BUILD.source.w, from, { justify = "RIGHT" })
      local approx = r.approx and "~" or ""
      c:Text(BUILD.each.x, y + 2, BUILD.each.w, approx .. Kit.Money(r.unit), { justify = "RIGHT" })
      c:Text(BUILD.total.x, y + 2, BUILD.total.w, r.toBuy > 0 and (approx .. Kit.Money(r.cost)) or (Kit.GREY .. "—|r"),
             { justify = "RIGHT" })
      c.y = c.y + ROW
    end
    c:Divider(c.y + 1)
    c.y = c.y + 4
    local total = (build.approx and "~" or "") .. Kit.Money(build.total)
    if build.unpriced > 0 then total = total .. Kit.ORANGE .. " + " .. build.unpriced .. " unpriced|r" end
    c:Text(BUILD.source.x - 100, c.y, 166, "Total to buy", { font = GameFontNormal, justify = "RIGHT" })
    c:Text(BUILD.each.x, c.y, BUILD.each.w + BUILD.total.w + 4, total, { font = GameFontHighlight, justify = "RIGHT" })
    c.y = c.y + 20
  end
  local list = {}
  for itemID, n in pairs(leftovers or {}) do list[#list + 1] = { itemID = itemID, n = n } end
  table.sort(list, function(a, b) return a.itemID < b.itemID end)
  for _, l in ipairs(list) do
    c:Icon(8, c.y, 18, l.itemID)
    c:Text(32, c.y + 1, c.width - 40, Kit.GREY .. "Left over: " .. l.n .. " " .. Kit.ItemName(l.itemID) .. "|r")
    c.y = c.y + 22
  end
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

local function drawProfit(c, profit, sell)
  c:Header("Profit")
  pair(c, "Base crafting cost", Kit.Money(profit.baseCost))
  pair(c, "Full chain cost", Kit.Money(profit.fullChainCost))
  local saved = Kit.Money(profit.saved)
  if profit.saved and profit.saved > 0 then saved = Kit.GREEN .. "+|r" .. Kit.Money(profit.saved, Kit.GREEN) end
  pair(c, "Saved by crafting", saved)
  local source = sell.source == "adapter" and ns.PriceSources.resolve(App.profile.priceSource, _G) or sell.source
  local meta = {}
  if source then meta[#meta + 1] = source end
  if sell.age then meta[#meta + 1] = Kit.Age(sell.age) .. " old" end
  local metaText = #meta > 0 and (Kit.GREY .. " (" .. table.concat(meta, ", ") .. ")|r") or ""
  pair(c, "AH sell price" .. metaText, Kit.Money(sell.unit) .. Kit.GREY .. " each|r")
  pair(c, "AH sell total (" .. profit.quantityMade .. ")", Kit.Money(profit.sellTotal))
  c.y = c.y + 2
  c:Divider(c.y)
  c.y = c.y + 4
  local value = Kit.Money(profit.profit)
  if profit.profit ~= nil then value = Kit.Money(profit.profit, profit.profit >= 0 and Kit.GREEN or Kit.RED) end
  pair(c, "Profit", value, { font = GameFontNormalLarge, height = 22 })
  c:Text(c.width - 330, c.y - 2, 300, Kit.GREY .. "after 5% AH cut|r", { font = GameFontDisableSmall, justify = "RIGHT" })
  c.y = c.y + 18
end

function CraftChain:render(c, win)
  local S = self.state
  local recipeID = App.selectedRecipeID
  local recipe = recipeID and App.global.recipes[recipeID]
  if not recipe then
    win:SetHeader(nil, recipeID and "This recipe has not been recorded yet (or makes no item)."
                       or "Select a recipe in a profession window")
    c.y = 8
    return
  end
  win:SetHeader(recipe.output.itemID, recipe.name or ("Recipe #" .. recipeID))
  win:ShowQuantity(true)
  win.quantity:SetValue(S.quantity)
  win.onQuantity = function(n)
    S.quantity = n
    win:render()
  end
  win:SetFooter(nil, { label = "Add Work Order", onClick = function()
    App:AddPlan(recipeID, S.quantity, copy(S.choices), copy(S.crafterChoices))
    App:Later(function() App:SnapshotCounts() end)
  end })

  local chain = App:Chain(recipeID, S.quantity, S.choices, S.crafterChoices)
  local result = chain.result

  c.y = 2
  heading(c, COL.name, "Item", "LEFT")
  heading(c, COL.need, "Need"); heading(c, COL.buy, "Buy"); heading(c, COL.craft, "Craft")
  heading(c, COL.crafter, "Crafter", "LEFT")
  c.y = c.y + 16
  c:Divider(c.y)
  c.y = c.y + 3

  self.unclaimed = {}
  self.approx = chain.approx
  for id, n in pairs(chain.inventory or {}) do self.unclaimed[id] = n end
  local byPath = nodeIndex(result.market, {})
  local rows = ns.ChainView.rows(result, S.expanded, function(id) return App:NameOf(id) end)
  for i, row in ipairs(rows) do self:drawRow(c, row, byPath, i) end

  drawBuildList(c, chain.build, result.leftovers)
  drawProfit(c, chain.profit, chain.sell)
end

Window.views[Window.TAB_CHAIN] = CraftChain

-- Shows a work order on the Chain tab: that recipe, quantity and Buy/Craft choices
-- (the Task List's "View Chain").
function App:ViewChain(recipeID, quantity, choices, crafterChoices)
  self:SelectRecipe(recipeID)   -- a different recipe resets the tab's state first
  local S = CraftChain.state
  S.quantity = quantity
  S.choices, S.crafterChoices, S.expanded = copy(choices or {}), copy(crafterChoices or {}), {}
  self:ShowMain(Window.TAB_CHAIN)
  Window:redraw()   -- next frame: never redraw under the button that was clicked
end

App:OnEnableDo(function(app)
  local events = {}
  LibStub("AceEvent-3.0"):Embed(events)
  events:RegisterMessage("CC_RECIPE_SELECTED", function()
    local S = CraftChain.state
    S.choices, S.crafterChoices, S.expanded = {}, {}, {}
    -- Another recipe picked: an open window goes back to the Chain tab to show it.
    if Window.frame and Window.frame:IsShown() and Window.tab ~= Window.TAB_CHAIN then
      Window.tab = Window.TAB_CHAIN
      PanelTemplates_SetTab(Window.frame, Window.tab)
    end
    if Window.tab == Window.TAB_CHAIN then Window:redraw() end   -- next frame: may come from a click
  end)
end)
