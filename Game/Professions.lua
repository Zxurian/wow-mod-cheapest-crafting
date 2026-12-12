-- Records every recipe of an opened profession (learned or not) and which ones this
-- character knows, and tracks the recipe selected in the profession window.
local _, ns = ...
local App = ns.App

local Professions = {}
LibStub("AceEvent-3.0"):Embed(Professions)

local CHUNK = 50          -- recipes read per frame
local DEBOUNCE = 0.5      -- seconds

local capturedThisOpen = {}   -- [professionName] = true while the window stays open
local busy = false
local generation = 0

local function isLinked()
  local T = C_TradeSkillUI
  return (T.IsTradeSkillLinked and T.IsTradeSkillLinked())
      or (T.IsTradeSkillGuild and T.IsTradeSkillGuild())
      or (T.IsNPCCrafting and T.IsNPCCrafting())
      or false
end

local function recordBop(recipes)
  local items = App.global.items
  for _, recipe in ipairs(recipes) do
    local itemID = recipe.output.itemID
    local bindType = select(14, C_Item.GetItemInfo(itemID))
    if bindType ~= nil then
      items[itemID] = items[itemID] or {}
      items[itemID].bop = ns.Capture.itemBop(bindType)
    end
  end
end

local function capture()
  if busy or not (C_TradeSkillUI and C_TradeSkillUI.IsTradeSkillReady and C_TradeSkillUI.IsTradeSkillReady()) then
    return
  end
  local base = C_TradeSkillUI.GetBaseProfessionInfo and C_TradeSkillUI.GetBaseProfessionInfo()
  local profession = ns.Capture.professionName(base and base.professionName)
  if not profession or profession == "" or capturedThisOpen[profession] then return end
  local ids = C_TradeSkillUI.GetAllRecipeIDs and C_TradeSkillUI.GetAllRecipeIDs()
  if not ids or #ids == 0 then return end

  capturedThisOpen[profession] = true
  busy = true
  local linked = isLinked()
  local entries, recipes = {}, {}
  local i = 1
  local function step()
    local last = math.min(i + CHUNK - 1, #ids)
    for k = i, last do
      local id = ids[k]
      local info = C_TradeSkillUI.GetRecipeInfo(id)
      if info then
        local schematic = C_TradeSkillUI.GetRecipeSchematic(id, false)
        local recipe = ns.Capture.recipeFromSchematic(id, info.name, profession, schematic)
        entries[#entries + 1] = { recipeID = id, learned = info.learned and true or false, recipe = recipe }
        if recipe then recipes[#recipes + 1] = recipe end
      end
    end
    i = last + 1
    if i <= #ids then
      C_Timer.After(0, step)
      return
    end
    ns.Capture.storeProfession(App.global, App.charKey, entries, linked)
    recordBop(recipes)
    busy = false
    App:Refresh()
  end
  step()
end

local function schedule()
  generation = generation + 1
  local mine = generation
  C_Timer.After(DEBOUNCE, function()
    if mine == generation then capture() end
  end)
end

local function readSelectedFromFrame()
  local form = ProfessionsFrame and ProfessionsFrame.CraftingPage and ProfessionsFrame.CraftingPage.SchematicForm
  if not (form and form.GetRecipeInfo) then return end
  local ok, info = pcall(form.GetRecipeInfo, form)
  if ok and type(info) == "table" and info.recipeID then App:SelectRecipe(info.recipeID) end
end

App:OnEnableDo(function(app)
  app:SafeRegister(Professions, "TRADE_SKILL_SHOW", function()
    wipe(capturedThisOpen)
    schedule()
    C_Timer.After(0, readSelectedFromFrame)
  end)
  app:SafeRegister(Professions, "TRADE_SKILL_LIST_UPDATE", schedule)
  app:SafeRegister(Professions, "TRADE_SKILL_DATA_SOURCE_CHANGED", function()
    wipe(capturedThisOpen)
    schedule()
  end)
  app:SafeRegister(Professions, "TRADE_SKILL_CLOSE", function() wipe(capturedThisOpen) end)

  if EventRegistry and EventRegistry.RegisterCallback then
    EventRegistry:RegisterCallback("ProfessionsRecipeListMixin.Event.OnRecipeSelected", function(_, recipeInfo)
      if type(recipeInfo) == "table" and recipeInfo.recipeID then app:SelectRecipe(recipeInfo.recipeID) end
    end, Professions)
  end
end)
