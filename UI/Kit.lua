-- Native-looking building blocks for our own windows: the game's window template,
-- scroll frame, tabs, coin strings and item icons. Every frame here is ours; Blizzard
-- frames are only used as anchors.
local _, ns = ...
local App = ns.App

local Kit = {}
ns.Kit = Kit

Kit.GREEN = "|cff20ff20"
Kit.RED = "|cffff4040"
Kit.GREY = "|cff888888"
Kit.ORANGE = "|cffff9933"
Kit.YELLOW = "|cffffd100"
Kit.WHITE = "|cffffffff"

local QUESTION_MARK = 134400

-- Uses the first atlas this client has, else the texture file.
function Kit.SetArt(tex, atlases, file)
  if C_Texture and C_Texture.GetAtlasInfo then
    for _, a in ipairs(atlases) do
      if C_Texture.GetAtlasInfo(a) then
        tex:SetAtlas(a)
        return
      end
    end
  end
  tex:SetTexture(file)
end

-- Copper as text with the unit letters in the coin colours (g gold, s silver,
-- c copper); numColor colours the digits (e.g. Kit.GREEN for the cheaper price).
-- nil -> grey "no price"; a loss gets "-".
function Kit.Money(copper, numColor)
  if copper == nil then return Kit.GREY .. "no price|r" end
  return ns.Money.format(math.floor(copper + 0.5), ns.Money.COLORS, numColor)
end

-- "5m", "3h", "2d".
function Kit.Age(seconds)
  if seconds == nil then return nil end
  if seconds < 3600 then return math.floor(seconds / 60) .. "m" end
  if seconds < 86400 then return math.floor(seconds / 3600) .. "h" end
  return math.floor(seconds / 86400) .. "d"
end

function Kit.ItemName(itemID)
  return App:NameOf(itemID) or ("Item #" .. itemID)
end

function Kit.ItemIcon(itemID)
  return (C_Item.GetItemIconByID and C_Item.GetItemIconByID(itemID)) or QUESTION_MARK
end

local function setTitle(f, title)
  if f.SetTitle then
    f:SetTitle(title)
  elseif f.TitleContainer and f.TitleContainer.TitleText then
    f.TitleContainer.TitleText:SetText(title)
  elseif f.TitleText then
    f.TitleText:SetText(title)
  end
end

-- A standard game window (title bar, close button, inset). opts = { movable, escape }.
function Kit.Window(name, title, width, height, opts)
  opts = opts or {}
  local f = CreateFrame("Frame", name, UIParent, "ButtonFrameTemplate")
  if ButtonFrameTemplate_HidePortrait then ButtonFrameTemplate_HidePortrait(f) end
  setTitle(f, title)
  f:SetSize(width, height)
  f:SetPoint("CENTER")
  f:SetToplevel(true)
  f:SetClampedToScreen(true)
  f:EnableMouse(true)
  if opts.movable then
    f:SetMovable(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(self) self:StartMoving() end)
    f:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
  end
  if opts.escape and UISpecialFrames then table.insert(UISpecialFrames, name) end
  f:Hide()
  return f
end

-- Puts the inset (our window's content well) at the given offsets.
function Kit.PlaceInset(f, top, bottom)
  local inset = f.Inset or f
  inset:ClearAllPoints()
  inset:SetPoint("TOPLEFT", f, "TOPLEFT", 4, -top)
  inset:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -6, bottom)
  return inset
end

-- A scroll area filling parent; returns the scroll frame and its content frame.
function Kit.Scroll(parent, contentWidth)
  local ok, sf = pcall(CreateFrame, "ScrollFrame", nil, parent, "ScrollFrameTemplate")
  if not ok then sf = CreateFrame("ScrollFrame", nil, parent, "UIPanelScrollFrameTemplate") end
  sf:SetPoint("TOPLEFT", parent, "TOPLEFT", 4, -4)
  sf:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", -24, 4)
  local content = CreateFrame("Frame", nil, sf)
  content:SetSize(contentWidth, 1)
  sf:SetScrollChild(content)
  return sf, content
end

-- Bottom tabs like the game's panels. Returns the tab buttons.
function Kit.Tabs(f, labels, onSelect)
  local tabs = {}
  for i, label in ipairs(labels) do
    local tab = CreateFrame("Button", f:GetName() .. "Tab" .. i, f, "PanelTabButtonTemplate")
    tab:SetID(i)
    tab:SetText(label)
    if i == 1 then
      tab:SetPoint("TOPLEFT", f, "BOTTOMLEFT", 12, 2)
    else
      tab:SetPoint("LEFT", tabs[i - 1], "RIGHT", -16, 0)
    end
    tab:SetScript("OnClick", function(self)
      PanelTemplates_SetTab(f, self:GetID())
      if PlaySound and SOUNDKIT then PlaySound(SOUNDKIT.IG_CHARACTER_INFO_TAB) end
      onSelect(self:GetID())
    end)
    tabs[i] = tab
  end
  f.Tabs = tabs
  PanelTemplates_SetNumTabs(f, #labels)
  PanelTemplates_SetTab(f, 1)
  return tabs
end

-- Number box with up/down arrows. Typing updates after a short pause; arrows and the
-- mouse wheel update at once. onChange(n) gets whole numbers >= 1.
function Kit.Spinner(parent, name, initial, onChange)
  local box = CreateFrame("EditBox", name, parent, "InputBoxTemplate")
  box:SetSize(44, 20)
  box:SetAutoFocus(false)
  box:SetNumeric(true)
  box:SetMaxLetters(4)
  box:SetJustifyH("CENTER")
  box:SetText(tostring(initial))
  local value = initial
  local pending = 0

  local function set(n, rewrite)
    n = math.max(1, math.floor(n))
    if rewrite then box:SetText(tostring(n)) end
    if n ~= value then
      value = n
      onChange(n)
    end
  end

  box:SetScript("OnTextChanged", function(self, userInput)
    if not userInput then return end
    pending = pending + 1
    local mine = pending
    C_Timer.After(0.4, function()
      if mine ~= pending then return end
      set(tonumber(self:GetText()) or 1, false)
    end)
  end)
  box:SetScript("OnEnterPressed", function(self)
    set(tonumber(self:GetText()) or 1, true)
    self:ClearFocus()
  end)
  box:SetScript("OnEditFocusLost", function(self) self:SetText(tostring(value)) end)
  box:EnableMouseWheel(true)
  box:SetScript("OnMouseWheel", function(_, delta) set(value + delta, true) end)

  local function arrow(suffix, atlases, file, delta, point, yOffset)
    local b = CreateFrame("Button", name .. suffix, parent)
    b:SetSize(16, 10)
    b:SetPoint(point, box, "RIGHT", 4, yOffset)
    b.art = b:CreateTexture(nil, "ARTWORK")
    b.art:SetAllPoints()
    Kit.SetArt(b.art, atlases, file)
    b:SetHighlightTexture("Interface\\Buttons\\UI-Common-MouseHilight", "ADD")
    b:SetScript("OnClick", function()
      set(value + delta, true)
      if PlaySound and SOUNDKIT then PlaySound(SOUNDKIT.U_CHAT_SCROLL_BUTTON) end
    end)
    return b
  end
  arrow("Up", { "minimal-scrollbar-arrow-top" }, "Interface\\Buttons\\Arrow-Up-Up", 1, "BOTTOMLEFT", 0)
  arrow("Down", { "minimal-scrollbar-arrow-bottom" }, "Interface\\Buttons\\Arrow-Down-Up", -1, "TOPLEFT", 0)

  function box:SetValue(n)
    value = math.max(1, math.floor(n))
    self:SetText(tostring(value))
  end
  return box
end

--------------------------------------------------------------------------------
-- Canvas: pooled rows of text, icons and buttons laid out top to bottom.
--------------------------------------------------------------------------------
local Canvas = {}
Canvas.__index = Canvas

function Kit.Canvas(content, width)
  return setmetatable({ content = content, width = width, pools = {}, used = {}, y = 0 }, Canvas)
end

function Canvas:Reset()
  for kind, list in pairs(self.used) do
    local pool = self.pools[kind]
    for _, o in ipairs(list) do
      o:Hide()
      o:ClearAllPoints()
      pool[#pool + 1] = o
    end
    self.used[kind] = {}
  end
  self.y = 0
end

-- Height of what was drawn; sizes the scroll content.
function Canvas:Finish()
  self.content:SetHeight(math.max(1, self.y))
end

function Canvas:acquire(kind, make)
  self.pools[kind] = self.pools[kind] or {}
  self.used[kind] = self.used[kind] or {}
  local o = table.remove(self.pools[kind]) or make()
  o.ccPath, o.ccChoicePath, o.ccChoice, o.ccMailStep, o.ccBuyItem = nil, nil, nil, nil, nil   -- earlier markers
  o.ccSelected, o.ccCheaper = nil, nil
  o:Show()
  table.insert(self.used[kind], o)
  return o
end

-- Text at (x, y) from the content's top-left. opts = { font, justify, wrap }.
function Canvas:Text(x, y, width, text, opts)
  opts = opts or {}
  local fs = self:acquire("text", function() return self.content:CreateFontString(nil, "OVERLAY") end)
  fs:SetFontObject(opts.font or GameFontHighlightSmall)
  fs:SetJustifyH(opts.justify or "LEFT")
  fs:SetJustifyV("MIDDLE")
  fs:SetWordWrap(opts.wrap and true or false)
  fs:SetPoint("TOPLEFT", self.content, "TOPLEFT", x, -y)
  fs:SetWidth(width)
  if not opts.wrap then fs:SetHeight(opts.height or 16) else fs:SetHeight(0) end
  fs:SetText(text)
  return fs
end

-- Item icon with the item tooltip on hover.
function Canvas:Icon(x, y, size, itemID)
  local b = self:acquire("icon", function()
    local f = CreateFrame("Button", nil, self.content)
    f.icon = f:CreateTexture(nil, "ARTWORK")
    f.icon:SetAllPoints()
    f.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    f:SetScript("OnEnter", function(btn)
      if not btn.itemID then return end
      GameTooltip:SetOwner(btn, "ANCHOR_RIGHT")
      GameTooltip:SetItemByID(btn.itemID)
      GameTooltip:Show()
    end)
    f:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return f
  end)
  b.itemID = itemID
  b:SetSize(size, size)
  b:SetPoint("TOPLEFT", self.content, "TOPLEFT", x, -y)
  b.icon:SetTexture(Kit.ItemIcon(itemID))
  return b
end

-- Expand/collapse arrow (right = collapsed, down = expanded).
function Canvas:Arrow(x, y, expanded, onClick)
  local b = self:acquire("arrow", function()
    local f = CreateFrame("Button", nil, self.content)
    f:SetSize(14, 14)
    f.art = f:CreateTexture(nil, "ARTWORK")
    f.art:SetAllPoints()
    f:SetHighlightTexture("Interface\\Buttons\\UI-Common-MouseHilight", "ADD")
    return f
  end)
  local tex = b.art
  if expanded then
    Kit.SetArt(tex, { "Professions-recipe-header-collapse", "uitools-icon-chevron-down" },
               "Interface\\Buttons\\UI-MinusButton-Up")
  else
    Kit.SetArt(tex, { "Professions-recipe-header-expand", "uitools-icon-chevron-right" },
               "Interface\\Buttons\\UI-PlusButton-Up")
  end
  b:SetPoint("TOPLEFT", self.content, "TOPLEFT", x, -y)
  b:SetScript("OnClick", onClick)
  return b
end

-- A standard red game button.
function Canvas:Button(x, y, width, height, text, onClick)
  local b = self:acquire("button", function()
    return CreateFrame("Button", nil, self.content, "UIPanelButtonTemplate")
  end)
  b:SetSize(width, height)
  b:SetPoint("TOPLEFT", self.content, "TOPLEFT", x, -y)
  b:SetText(text)
  b:Enable()
  b:SetScript("OnClick", onClick)
  b:SetScript("OnEnter", nil)
  b:SetScript("OnLeave", nil)
  return b
end

-- Clickable text (highlights on hover). justify: "LEFT" (default) or "RIGHT".
function Canvas:Link(x, y, width, text, onClick, tooltip, justify)
  local b = self:acquire("link", function()
    local f = CreateFrame("Button", nil, self.content)
    local fs = f:CreateFontString(nil, "OVERLAY")
    fs:SetFontObject(GameFontHighlightSmall)
    fs:SetJustifyH("LEFT")
    fs:SetAllPoints()
    f:SetFontString(fs)
    f.label = fs
    f:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
    return f
  end)
  b.label:SetJustifyH(justify or "LEFT")
  b:SetSize(width, 16)
  b:SetPoint("TOPLEFT", self.content, "TOPLEFT", x, -y)
  b:SetText(text)
  b:SetScript("OnClick", onClick)
  b:SetScript("OnEnter", function(btn)
    if not btn.tip then return end
    GameTooltip:SetOwner(btn, "ANCHOR_RIGHT")
    GameTooltip:SetText(btn.tip)
    GameTooltip:Show()
  end)
  b:SetScript("OnLeave", function() GameTooltip:Hide() end)
  b.tip = tooltip
  return b
end

function Canvas:Check(x, y, checked, onClick)
  local b = self:acquire("check", function()
    return CreateFrame("CheckButton", nil, self.content, "UICheckButtonTemplate")
  end)
  b:SetSize(22, 22)
  b:SetPoint("TOPLEFT", self.content, "TOPLEFT", x, -y)
  b:SetChecked(checked)
  b:SetScript("OnClick", onClick)
  return b
end

-- Faint full-width band behind a row (alternate rows).
function Canvas:Stripe(y, height)
  local t = self:acquire("stripe", function() return self.content:CreateTexture(nil, "BACKGROUND") end)
  t:SetColorTexture(1, 1, 1, 0.04)
  t:SetPoint("TOPLEFT", self.content, "TOPLEFT", 0, -y)
  t:SetSize(self.width, height)
  return t
end

-- A tinted box (e.g. behind the selected Buy/Craft cost).
function Canvas:Box(x, y, width, height, r, g, b, a)
  local t = self:acquire("box", function() return self.content:CreateTexture(nil, "BORDER") end)
  t:SetColorTexture(r, g, b, a)
  t:SetPoint("TOPLEFT", self.content, "TOPLEFT", x, -y)
  t:SetSize(width, height)
  return t
end

function Canvas:Divider(y)
  local t = self:acquire("divider", function() return self.content:CreateTexture(nil, "ARTWORK") end)
  t:SetColorTexture(1, 0.82, 0, 0.25)
  t:SetPoint("TOPLEFT", self.content, "TOPLEFT", 0, -y)
  t:SetSize(self.width, 1)
  return t
end

-- Gold section heading with a rule under it; advances y.
function Canvas:Header(text)
  self.y = self.y + 6
  self:Text(4, self.y, self.width - 8, text, { font = GameFontNormal })
  self.y = self.y + 18
  self:Divider(self.y)
  self.y = self.y + 4
end
