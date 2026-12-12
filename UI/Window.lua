-- The Cheapest Crafting window: one game-style window with three tabs (Chain, Task
-- List, Shopping List). It opens beside the profession window (clear of any tabs on
-- that window's right edge) and can be dragged anywhere; a dragged position is kept
-- until "Reset window position" in Options. Blizzard frames are only anchors and are
-- observed with HookScript, never changed.
--
-- Views (UI/CraftChain.lua, UI/TaskList.lua, UI/ShoppingList.lua) register with
-- Window.views[tab] = { render = function(view, canvas, win) }.
local _, ns = ...
local App = ns.App
local Kit = ns.Kit

local WIDTH, HEIGHT = 720, 600
local CONTENT_WIDTH = WIDTH - 50
local MIN_SIDE_ROOM = 62   -- room for tabs on the profession window's right edge
local TABS = { "Chain", "Task List", "Shopping List" }

local Window = { tab = 1, views = {} }
ns.Window = Window
Window.TAB_CHAIN, Window.TAB_TASKS, Window.TAB_SHOPPING = 1, 2, 3
Window.CONTENT_WIDTH = CONTENT_WIDTH

-- Header: icon (item ID or nil) and title.
function Window:SetHeader(itemID, text)
  if itemID then
    self.icon:SetTexture(Kit.ItemIcon(itemID))
    self.icon:Show()
  else
    self.icon:Hide()
  end
  self.title:SetText(text or "")
end

-- Footer: text on the left of the action button; action = { label, onClick } or nil.
function Window:SetFooter(text, action)
  self.footer:SetText(text or "")
  if action then
    self.action:SetText(action.label)
    self.action:SetScript("OnClick", action.onClick)
    self.action:Show()
  else
    self.action:Hide()
  end
end

function Window:ShowQuantity(shown)
  self.quantityLabel:SetShown(shown)
  self.quantity:SetShown(shown)
  self.quantityUp:SetShown(shown)
  self.quantityDown:SetShown(shown)
end

function Window:render()
  if not (self.frame and self.frame:IsShown()) then return end
  local c = self.canvas
  c:Reset()
  self:ShowQuantity(false)
  self:SetFooter(nil, nil)
  local view = self.views[self.tab]
  if view then view:render(c, self) end
  c:Finish()
end

function Window:refresh()
  self:render()
end

function Window:redraw()
  App:Later(function() self:render() end)
end

function Window:SelectTab(id)
  self.tab = id
  if self.frame then PanelTemplates_SetTab(self.frame, id) end
  self:render()
end

-- How far right of the profession window our window starts: past any of its child
-- frames that stick out on the right (side tabs), and never less than MIN_SIDE_ROOM.
local function sideRoom()
  local pf = ProfessionsFrame
  local right = pf.GetRight and pf:GetRight()
  local room = 0
  if right then
    for _, child in ipairs({ pf:GetChildren() }) do
      local r = child.GetRight and child:IsShown() and child:GetRight()
      if r and r - right > room then room = r - right end
    end
  end
  return math.max(MIN_SIDE_ROOM, room + 4)
end

-- Puts the window where it belongs: a dragged position, else beside the profession
-- window when that is open, else the middle of the screen.
function App:PlaceMain()
  local f = Window.frame
  if not f then return end
  local pos = App.profile.window or { attached = true }
  f:ClearAllPoints()
  if not pos.attached and pos.point then
    f:SetPoint(pos.point, UIParent, pos.relPoint or pos.point, pos.x or 0, pos.y or 0)
  elseif ProfessionsFrame and ProfessionsFrame:IsShown() then
    f:SetPoint("TOPLEFT", ProfessionsFrame, "TOPRIGHT", sideRoom(), 0)
  else
    f:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
  end
end

function Window:create()
  if self.frame then return end
  local f = Kit.Window("CheapestCraftingFrame", "Cheapest Crafting", WIDTH, HEIGHT, { escape = true })
  self.frame = f
  f:SetMovable(true)
  f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", function(frame) frame:StartMoving() end)
  f:SetScript("OnDragStop", function(frame)
    frame:StopMovingOrSizing()
    local point, _, relPoint, x, y = frame:GetPoint(1)
    App.profile.window = { attached = false, point = point, relPoint = relPoint, x = x, y = y }
  end)

  self.icon = f:CreateTexture(nil, "ARTWORK")
  self.icon:SetSize(28, 28)
  self.icon:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -28)
  self.title = f:CreateFontString(nil, "OVERLAY")
  self.title:SetFontObject(GameFontNormalLarge)
  self.title:SetJustifyH("LEFT")
  self.title:SetPoint("TOPLEFT", f, "TOPLEFT", 48, -34)
  self.title:SetWidth(WIDTH - 300)

  self.quantity = Kit.Spinner(f, "CheapestCraftingQuantity", 1, function(n)
    if self.onQuantity then self.onQuantity(n) end
  end)
  self.quantity:SetPoint("TOPRIGHT", f, "TOPRIGHT", -36, -32)
  self.quantityUp = _G.CheapestCraftingQuantityUp
  self.quantityDown = _G.CheapestCraftingQuantityDown
  self.quantityLabel = f:CreateFontString(nil, "OVERLAY")
  self.quantityLabel:SetFontObject(GameFontNormal)
  self.quantityLabel:SetPoint("RIGHT", self.quantity, "LEFT", -10, 0)
  self.quantityLabel:SetText("How many to make")

  local inset = Kit.PlaceInset(f, 64, 28)
  local _, content = Kit.Scroll(inset, CONTENT_WIDTH)
  self.canvas = Kit.Canvas(content, CONTENT_WIDTH)

  self.action = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
  self.action:SetSize(170, 22)
  self.action:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -8, 4)
  self.footer = f:CreateFontString(nil, "OVERLAY")
  self.footer:SetFontObject(GameFontHighlight)
  self.footer:SetJustifyH("RIGHT")
  self.footer:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -190, 9)

  Kit.Tabs(f, TABS, function(id)
    self.tab = id
    self:render()
  end)
  PanelTemplates_SetTab(f, self.tab)
  f:SetScript("OnShow", function()
    App:Invalidate()
    self:render()
  end)
  f:SetScript("OnHide", function() self.withProfessions = false end)
end

-- Opens on a tab (keeps the current one when tab is nil).
function App:ShowMain(tab)
  Window:create()
  if tab then
    Window.tab = tab
    PanelTemplates_SetTab(Window.frame, tab)
  end
  if Window.frame:IsShown() then
    Window:render()
  else
    App:PlaceMain()
    Window.frame:Show()
  end
end

-- Toggles the window; on a tab other than the shown one it switches instead.
function App:ToggleMain(tab)
  local f = Window.frame
  if f and f:IsShown() and (tab == nil or tab == Window.tab) then
    f:Hide()
  else
    self:ShowMain(tab)
  end
end

function App:ShowTaskList()
  self:ShowMain(Window.TAB_TASKS)
end

local function showWithProfessions()
  Window:create()
  local f = Window.frame
  local wasShown = f:IsShown()
  Window.tab = Window.TAB_CHAIN
  PanelTemplates_SetTab(f, Window.tab)
  if not wasShown then
    f:SetHeight(math.max(400, ProfessionsFrame:GetHeight() or HEIGHT))
    App:PlaceMain()
    f:Show()
    Window.withProfessions = true
  else
    App:PlaceMain()
    Window:render()
  end
end

local function hideWithProfessions()
  if Window.frame and Window.withProfessions then Window.frame:Hide() end
end

local hooked = false
local function hookProfessions()
  if hooked or not ProfessionsFrame then return end
  hooked = true
  ProfessionsFrame:HookScript("OnShow", showWithProfessions)
  ProfessionsFrame:HookScript("OnHide", hideWithProfessions)
  if ProfessionsFrame:IsShown() then showWithProfessions() end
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
  app.commands.chain = function() app:ToggleMain(Window.TAB_CHAIN) end
  app.commands.tasks = function() app:ToggleMain(Window.TAB_TASKS) end
  app.commands.list = function() app:ToggleMain(Window.TAB_SHOPPING) end
  app:RegisterWindow(Window)
end)
