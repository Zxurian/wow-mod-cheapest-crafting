-- Counts crafts: a successful player spell whose ID is a recorded recipe ID.
local _, ns = ...
local App = ns.App

local Crafting = {}
LibStub("AceEvent-3.0"):Embed(Crafting)

App:OnEnableDo(function(app)
  app:SafeRegister(Crafting, "UNIT_SPELLCAST_SUCCEEDED", function(_, unit, _, spellID)
    if unit == "player" and ns.Obs.onSpell(app.global.obs, app.global.recipes, app.charKey, spellID) then
      app:Invalidate()
      app:Compute()   -- removes plans whose final craft this was
      app:Refresh()
    end
  end)
end)
