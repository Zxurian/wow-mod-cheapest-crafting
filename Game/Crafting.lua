-- Counts crafts: a successful player spell whose ID is a recorded recipe ID. Also the
-- Work Orders "Craft" button: crafts what is left of a work order in one click.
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
  -- The Work Orders Craft button needs the profession window: redraw when it opens or closes.
  for _, event in ipairs({ "TRADE_SKILL_SHOW", "TRADE_SKILL_CLOSE" }) do
    app:SafeRegister(Crafting, event, function() app:Later(function() app:Refresh() end) end)
  end
  app:SafeRegister(Crafting, "ADDON_ACTION_BLOCKED", function(_, addon, fn)
    if addon == "CheapestCrafting" and tostring(fn):find("CraftRecipe", 1, true) then
      app:Say("The game blocked crafting from the addon: use the profession window's Create button.")
    end
  end)
end)

-- The Work Orders "Craft" button. Returns nil when the work order's last craft isn't
-- this character's (or its tasks predate 0.5.0), else { step, remaining, ready, reason }.
function App:WorkOrderCraft(planIDs)
  local plan = self.global.store.plans[planIDs[1]]
  if not plan or plan.rootBuy or not plan.rootStep then return nil end
  local s = self:Compute()
  local step = s.byId[plan.rootStep]
  if not step or step.char ~= self.charKey then return nil end
  local rows, full, remaining = ns.Tasks.bagStock(step, s.obs)
  if rows == nil or remaining <= 0 then return nil end
  local out = { step = step, remaining = remaining, ready = false }
  local recipe = self.global.recipes[step.recipeID]
  local T = C_TradeSkillUI
  local base = T and T.IsTradeSkillReady and T.IsTradeSkillReady() and T.GetBaseProfessionInfo
               and T.GetBaseProfessionInfo()
  local open = base and recipe and ns.Capture.professionName(base.professionName or "") == recipe.profession
  if not full then
    local missing = {}
    for _, r in ipairs(rows) do
      if r.have < r.need then missing[#missing + 1] = (r.need - r.have) .. " " .. ns.Kit.ItemName(r.itemID) end
    end
    out.reason = "Missing " .. table.concat(missing, ", ")
  elseif not open then
    out.reason = "Open " .. ((recipe and recipe.profession) or "the profession") .. " to craft"
  else
    out.ready = true
  end
  return out
end

-- Casts the recipe n times (a click: crafting needs a hardware event).
function App:CraftWorkOrder(step, n)
  if C_TradeSkillUI and C_TradeSkillUI.CraftRecipe then C_TradeSkillUI.CraftRecipe(step.recipeID, n) end
end
