-- In-game changelog window (from the generated Changelog.lua), shown on login when
-- the addon version changed since this account last saw it.
local _, ns = ...
local App = ns.App
local AceGUI = LibStub("AceGUI-3.0")

local ChangelogWindow = {}

function ChangelogWindow:Show(entries)
  if not self.widget then
    local f = AceGUI:Create("Frame")
    f:SetTitle("Cheapest Crafting — Changelog")
    f:SetLayout("Fill")
    f:SetWidth(520)
    f:SetHeight(420)
    f:SetCallback("OnClose", function() end)
    f.frame:SetFrameStrata("HIGH")  -- AceGUI uses FULLSCREEN_DIALOG; stay below the game's popups
    self.widget = f
  end
  self.widget:Show()
  self.widget:ReleaseChildren()
  local scroll = AceGUI:Create("ScrollFrame")
  scroll:SetLayout("List")
  self.widget:AddChild(scroll)
  for _, entry in ipairs(entries) do
    local h = AceGUI:Create("Heading")
    h:SetText(entry.version .. " - " .. entry.date)
    h:SetFullWidth(true)
    scroll:AddChild(h)
    for _, line in ipairs(entry.lines) do
      local l = AceGUI:Create("Label")
      l:SetFullWidth(true)
      l:SetText("• " .. line)
      scroll:AddChild(l)
    end
  end
end

local function addonVersion()
  if C_AddOns and C_AddOns.GetAddOnMetadata then
    return C_AddOns.GetAddOnMetadata("CheapestCrafting", "Version")
  end
  return nil
end

App:OnEnableDo(function(app)
  app.commands.changelog = function() ChangelogWindow:Show(ns.Changelog or {}) end
  -- OnEnable runs at PLAYER_LOGIN.
  C_Timer.After(3, function()
    local current = addonVersion()
    if not current then return end
    local global = app.global
    if ns.Versioning.shouldShow(global.lastSeenVersion, current, app.profile.showChangelog) then
      local entries = ns.Versioning.since(ns.Changelog, global.lastSeenVersion)
      if #entries > 0 then ChangelogWindow:Show(entries) end
    end
    global.lastSeenVersion = current
  end)
end)
