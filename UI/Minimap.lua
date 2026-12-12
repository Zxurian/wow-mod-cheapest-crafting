-- Hand-built minimap button (our own frame on the minimap edge). Left-click: Task
-- List; right-click: Shopping List; shift-click: Options; drag: move around the edge.
local _, ns = ...
local App = ns.App

local EDGE = 5   -- how far past the minimap's edge the button's centre sits
local button

-- On the minimap's ring whatever its size (the Mainline minimap is larger than the
-- classic one).
local function radius()
  local w = Minimap:GetWidth()
  if not w or w <= 0 then w = 140 end
  return w / 2 + EDGE
end

local function place()
  local a = math.rad(App.profile.minimap.angle or 225)
  local r = radius()
  button:ClearAllPoints()
  button:SetPoint("CENTER", Minimap, "CENTER", math.cos(a) * r, math.sin(a) * r)
end

local function onDragUpdate()
  local mx, my = Minimap:GetCenter()
  local px, py = GetCursorPosition()
  local scale = Minimap:GetEffectiveScale()
  px, py = px / scale, py / scale
  App.profile.minimap.angle = math.deg(math.atan2(py - my, px - mx)) % 360
  place()
end

local function create()
  button = CreateFrame("Button", "CheapestCraftingMinimapButton", Minimap)
  button:SetSize(31, 31)
  button:SetFrameStrata("MEDIUM")
  button:SetFrameLevel(8)
  button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  button:RegisterForDrag("LeftButton")
  button:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")

  local bg = button:CreateTexture(nil, "BACKGROUND")
  bg:SetSize(20, 20)
  bg:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
  bg:SetPoint("TOPLEFT", 7, -5)
  local icon = button:CreateTexture(nil, "ARTWORK")
  icon:SetSize(17, 17)
  icon:SetTexture("Interface\\Icons\\Trade_BlackSmithing")
  icon:SetPoint("TOPLEFT", 7, -6)
  local border = button:CreateTexture(nil, "OVERLAY")
  border:SetSize(53, 53)
  border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
  border:SetPoint("TOPLEFT")

  button:SetScript("OnClick", function(_, mouse)
    if IsShiftKeyDown() then
      App.commands.options()
    elseif mouse == "RightButton" then
      App.commands.list()
    else
      App.commands.tasks()
    end
  end)
  button:SetScript("OnDragStart", function(self) self:SetScript("OnUpdate", onDragUpdate) end)
  button:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)
  button:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    GameTooltip:SetText("Cheapest Crafting")
    GameTooltip:AddLine("Left-click: Task List", 1, 1, 1)
    GameTooltip:AddLine("Right-click: Shopping List", 1, 1, 1)
    GameTooltip:AddLine("Shift-click: Options", 1, 1, 1)
    GameTooltip:AddLine("Drag: move", 0.6, 0.6, 0.6)
    GameTooltip:Show()
  end)
  button:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

-- Shows or hides the button per Options.
function App:UpdateMinimapButton()
  if not button then create() end
  place()
  if self.profile.minimap.hide then button:Hide() else button:Show() end
end

App:OnEnableDo(function(app)
  app:UpdateMinimapButton()
end)
