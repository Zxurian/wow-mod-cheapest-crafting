-- Task List: the standalone window and the Craft Chain's "Task List" tab both draw
-- with TaskListView.render. Also the one-line login reminder.
local _, ns = ...
local App = ns.App
local Kit = ns.Kit

local WIDTH, HEIGHT = 560, 500
local CONTENT_WIDTH = WIDTH - 50
local ROW = 24

local TaskListView = {}
ns.TaskListView = TaskListView

local function recipeName(recipeID)
  local r = App.global.recipes[recipeID]
  return (r and r.name) or ("Recipe #" .. recipeID)
end

local function stepText(step)
  if step.kind == "buy" then
    return "Buy " .. step.quantity .. " " .. Kit.ItemName(step.itemID) .. Kit.GREY .. " (" .. step.char .. ")|r"
  elseif step.kind == "mail" then
    return "Mail " .. step.quantity .. " " .. Kit.ItemName(step.itemID) .. " to " .. step.to
  elseif step.kind == "craft" then
    return "Craft " .. step.crafts .. "× " .. recipeName(step.recipeID) .. " on " .. step.char
  elseif step.kind == "await" then
    return "Waiting on " .. step.quantity .. " " .. Kit.ItemName(step.itemID) .. " from " .. step.from
  end
  return step.id
end

local function refreshSoon()
  App:Later(function() App:Refresh() end)
end

-- Draws the task list onto a Kit canvas (already Reset).
function TaskListView.render(c)
  local s = App:Compute()
  local global = App.global
  c.y = c.y + 4

  if #s.steps == 0 then
    c:Text(8, c.y, c.width - 16, "No tasks. Add a recipe from the Craft Chain window.", { font = GameFontHighlight })
    c.y = c.y + 22
  end

  for i, step in ipairs(s.steps) do
    if i % 2 == 0 then c:Stripe(c.y, ROW) end
    local done = ns.Tasks.isDone(step, s.obs, global.overrides)
    local have = ns.Tasks.progress(step, s.obs)
    local target = step.kind == "craft" and step.crafts or step.quantity
    c:Check(4, c.y + 1, done, function()
      global.overrides[step.id] = not done
      refreshSoon()
    end)
    local iconID = step.itemID
    if iconID then c:Icon(30, c.y + 3, 18, iconID) end
    local text = stepText(step)
    if done then
      text = Kit.GREY .. text .. "|r"
    elseif step.char == App.charKey then
      text = Kit.YELLOW .. text .. "|r"
    end
    c:Text(54, c.y + 4, c.width - 170, text, { font = GameFontHighlight })
    c:Text(c.width - 112, c.y + 4, 60, math.min(math.floor(have), target) .. "/" .. target, { justify = "RIGHT" })
    if global.overrides[step.id] ~= nil then
      c:Link(c.width - 46, c.y + 4, 40, Kit.GREY .. "auto|r", function()
        global.overrides[step.id] = nil
        refreshSoon()
      end, "Ticked by hand. Click to tick automatically again.")
    end
    c.y = c.y + ROW
  end

  c:Header("Plans")
  local plans = ns.Plans.ordered(global.store)
  if #plans == 0 then
    c:Text(8, c.y, c.width - 16, Kit.GREY .. "No plans.|r")
    c.y = c.y + 18
  end
  for _, plan in ipairs(plans) do
    local recipe = global.recipes[plan.recipeID]
    if recipe then c:Icon(8, c.y + 2, 20, recipe.output.itemID) end
    c:Text(34, c.y + 4, c.width - 150, plan.quantity .. " × " .. recipeName(plan.recipeID), { font = GameFontHighlight })
    c:Button(c.width - 96, c.y + 2, 90, 22, "Remove", function()
      ns.Plans.cancel(global.store, plan.recipeID)
      ns.Obs.resetIfIdle(global)
      App:Later(function() App:SnapshotCounts() end)
    end)
    c.y = c.y + 28
  end
end

local TaskWindow = {}

function TaskWindow:render()
  if not (self.frame and self.frame:IsShown()) then return end
  self.canvas:Reset()
  TaskListView.render(self.canvas)
  self.canvas:Finish()
end

function TaskWindow:refresh()
  self:render()
end

function TaskWindow:create()
  if self.frame then return end
  local f = Kit.Window("CheapestCraftingTaskList", "Task List", WIDTH, HEIGHT, { movable = true, escape = true })
  self.frame = f
  local inset = Kit.PlaceInset(f, 30, 28)
  local _, content = Kit.Scroll(inset, CONTENT_WIDTH)
  self.canvas = Kit.Canvas(content, CONTENT_WIDTH)
  f:SetScript("OnShow", function() self:render() end)
end

function TaskWindow:Show()
  self:create()
  if self.frame:IsShown() then self:render() else self.frame:Show() end
end

function TaskWindow:Toggle()
  if self.frame and self.frame:IsShown() then self.frame:Hide() else self:Show() end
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
