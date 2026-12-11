-- Task List: the standalone window and the Craft Chain's "Task List" tab share
-- TaskListView.render. Also the one-line login reminder.
local _, ns = ...
local App = ns.App
local AceGUI = LibStub("AceGUI-3.0")

local GREY = "|cff888888"
local YELLOW = "|cffffd100"

local TaskListView = { scroll = {} }
ns.TaskListView = TaskListView

local function itemName(itemID)
  return App:NameOf(itemID) or ("Item #" .. itemID)
end

local function recipeName(recipeID)
  local r = App.global.recipes[recipeID]
  return (r and r.name) or ("Recipe #" .. recipeID)
end

local function stepText(step)
  if step.kind == "buy" then
    return "Buy " .. step.quantity .. " " .. itemName(step.itemID) .. GREY .. " (" .. step.char .. ")|r"
  elseif step.kind == "mail" then
    return "Mail " .. step.quantity .. " " .. itemName(step.itemID) .. " to " .. step.to
  elseif step.kind == "craft" then
    return "Craft " .. step.crafts .. "× " .. recipeName(step.recipeID) .. " on " .. step.char
  elseif step.kind == "await" then
    return "Waiting on " .. step.quantity .. " " .. itemName(step.itemID) .. " from " .. step.from
  end
  return step.id
end

-- Draws the task list into an AceGUI container (Fill layout).
function TaskListView.render(container)
  local s = App:Compute()
  local global = App.global
  local scroll = AceGUI:Create("ScrollFrame")
  scroll:SetLayout("List")
  scroll:SetStatusTable(TaskListView.scroll)
  container:AddChild(scroll)

  if #s.steps == 0 then
    local l = AceGUI:Create("Label")
    l:SetFullWidth(true)
    l:SetText("No tasks. Add a recipe from the Craft Chain window.")
    scroll:AddChild(l)
  end

  for _, step in ipairs(s.steps) do
    local line = AceGUI:Create("SimpleGroup")
    line:SetFullWidth(true)
    line:SetLayout("Flow")
    local done = ns.Tasks.isDone(step, s.obs, global.overrides)
    local have = ns.Tasks.progress(step, s.obs)
    local target = step.kind == "craft" and step.crafts or step.quantity
    local text = stepText(step) .. GREY .. "  " .. math.min(math.floor(have), target) .. "/" .. target .. "|r"
    if step.char == App.charKey then text = YELLOW .. text .. "|r" end

    local box = AceGUI:Create("CheckBox")
    box:SetWidth(440)
    box:SetLabel(text)
    box:SetValue(done)
    box:SetCallback("OnValueChanged", function()
      global.overrides[step.id] = not done
      App:Later(function() App:Refresh() end)
    end)
    line:AddChild(box)

    if global.overrides[step.id] ~= nil then
      local auto = AceGUI:Create("InteractiveLabel")
      auto:SetText(GREY .. "[auto]|r")
      auto:SetWidth(50)
      auto:SetCallback("OnClick", function()
        global.overrides[step.id] = nil
        App:Later(function() App:Refresh() end)
      end)
      line:AddChild(auto)
    end
    scroll:AddChild(line)
  end

  local heading = AceGUI:Create("Heading")
  heading:SetText("Plans")
  heading:SetFullWidth(true)
  scroll:AddChild(heading)
  for _, plan in ipairs(ns.Plans.ordered(global.store)) do
    local line = AceGUI:Create("SimpleGroup")
    line:SetFullWidth(true)
    line:SetLayout("Flow")
    local l = AceGUI:Create("Label")
    l:SetWidth(300)
    l:SetText(plan.quantity .. " × " .. recipeName(plan.recipeID))
    line:AddChild(l)
    local remove = AceGUI:Create("Button")
    remove:SetText("Remove")
    remove:SetWidth(90)
    remove:SetCallback("OnClick", function()
      ns.Plans.cancel(global.store, plan.recipeID)
      ns.Obs.resetIfIdle(global)
      App:Later(function() App:SnapshotCounts() end)
    end)
    line:AddChild(remove)
    scroll:AddChild(line)
  end
end

local TaskWindow = {}

function TaskWindow:render()
  if not (self.widget and self.widget:IsShown()) then return end
  self.widget:ReleaseChildren()
  TaskListView.render(self.widget)
end

function TaskWindow:refresh()
  self:render()
end

function TaskWindow:Show()
  if not self.widget then
    local f = AceGUI:Create("Frame")
    f:SetTitle("Task List")
    f:SetLayout("Fill")
    f:SetWidth(560)
    f:SetHeight(480)
    f:SetCallback("OnClose", function() end)
    f.frame:SetFrameStrata("HIGH")  -- AceGUI uses FULLSCREEN_DIALOG; stay below the game's popups
    self.widget = f
  end
  self.widget:Show()
  self:render()
end

function TaskWindow:Toggle()
  if self.widget and self.widget:IsShown() then self.widget:Hide() else self:Show() end
end

function App:ShowTaskList()
  TaskWindow:Show()
end

App:OnEnableDo(function(app)
  app.commands.tasks = function() TaskWindow:Toggle() end
  app:RegisterWindow(TaskWindow)
  -- OnEnable runs at PLAYER_LOGIN.
  C_Timer.After(5, function()
    local n = app:Compute().pending
    if n > 0 then app:Say(n .. " tasks waiting — /cc") end
  end)
end)
