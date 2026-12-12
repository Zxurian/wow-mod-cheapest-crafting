-- In-game changelog window (from the generated Changelog.lua), shown on login when
-- the addon version changed since this account last saw it.
local _, ns = ...
local App = ns.App
local Kit = ns.Kit

local WIDTH, HEIGHT = 520, 440
local CONTENT_WIDTH = WIDTH - 50

local ChangelogWindow = {}

function ChangelogWindow:Show(entries)
  if not self.frame then
    local f = Kit.Window("CheapestCraftingChangelog", "Cheapest Crafting — Changelog", WIDTH, HEIGHT,
                         { movable = true, escape = true })
    self.frame = f
    local inset = Kit.PlaceInset(f, 30, 28)
    local _, content = Kit.Scroll(inset, CONTENT_WIDTH)
    self.canvas = Kit.Canvas(content, CONTENT_WIDTH)
  end
  local c = self.canvas
  c:Reset()
  for _, entry in ipairs(entries) do
    c:Header(entry.version .. "  " .. Kit.GREY .. entry.date .. "|r")
    for _, line in ipairs(entry.lines) do
      local fs = c:Text(18, c.y, CONTENT_WIDTH - 26, "• " .. line, { wrap = true, font = GameFontHighlight })
      c.y = c.y + math.max(14, fs:GetStringHeight()) + 4
    end
  end
  c:Finish()
  self.frame:Show()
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
