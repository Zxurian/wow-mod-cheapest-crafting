-- Options: the AceConfig table from Core/OptionsTable.lua, registered in the game's
-- AddOns settings and openable with /cc options.
local _, ns = ...
local App = ns.App

App:OnEnableDo(function(app)
  local AceConfig = LibStub("AceConfig-3.0")
  local AceConfigDialog = LibStub("AceConfigDialog-3.0")
  AceConfig:RegisterOptionsTable("CheapestCrafting", function()
    return ns.OptionsTable.build(app.global, app.profile, {
      env = _G,
      realm = GetNormalizedRealmName(),
      showChangelog = function() app.commands.changelog() end,
      onChange = function()
        app:UpdateMinimapButton()
        app:Refresh()
      end,
    })
  end)
  AceConfigDialog:AddToBlizOptions("CheapestCrafting", "Cheapest Crafting")
  app.commands.options = function() AceConfigDialog:Open("CheapestCrafting") end
end)
