-- Records the character's professions and skill levels at login and when they change.
local _, ns = ...
local App = ns.App

local Characters = {}
LibStub("AceEvent-3.0"):Embed(Characters)

local function capture()
  if not (GetProfessions and GetProfessionInfo) then return end
  local indices = { GetProfessions() }
  local list = {}
  -- GetProfessions returns up to six indices with nil holes (no second profession, ...).
  for i = 1, 6 do
    local index = indices[i]
    if index then
      local name, _, skill = GetProfessionInfo(index)
      if name then list[#list + 1] = { name = ns.Capture.professionName(name), skill = skill } end
    end
  end
  ns.Capture.storeProfessions(App.global, App.charKey, list)
end

App:OnEnableDo(function(app)
  capture()  -- OnEnable runs at PLAYER_LOGIN
  app:SafeRegister(Characters, "SKILL_LINES_CHANGED", function()
    app:Throttle("professions", 1, function() capture(); app:Refresh() end)
  end)
end)
