-- Task List tab of the Cheapest Crafting window, and the one-line login reminder.
-- Steps are ticked from what happened (bags, mail, crafts) or by hand. A step whose
-- items aren't there yet (an earlier step isn't done) is dimmed; a ready step for the
-- character you're on is yellow. At a mailbox, "Mail" sends a mail step's items.
local _, ns = ...
local App = ns.App
local Kit = ns.Kit
local Window = ns.Window

local ROW = 24
local DIM = "|cffa0a0a0"

local TaskListView = {}
ns.TaskListView = TaskListView

local function recipeName(recipeID)
  local r = App.global.recipes[recipeID]
  return (r and r.name) or ("Recipe #" .. recipeID)
end

-- done: the step is ticked; obs: for what a buy step still misses.
local function stepText(step, done, obs)
  local item = step.itemID and Kit.ItemName(step.itemID)
  if step.kind == "buy" then
    local who = Kit.GREY .. " (" .. step.char .. ")|r"
    if done then return "Buy " .. step.quantity .. " " .. item .. who end
    local missing = ns.Tasks.toBuy(step, obs)
    if missing > 0 then return "Buy " .. missing .. " " .. item .. who end
    local fetch = step.quantity - ns.Tasks.progress(step, obs)
    return "Take " .. fetch .. " " .. item .. " from the bank" .. who
  elseif step.kind == "mail" then
    return "Mail " .. step.quantity .. " " .. item .. " to " .. step.to
  elseif step.kind == "craft" then
    return "Craft " .. step.quantity .. " " .. (item or recipeName(step.recipeID)) .. " on " .. step.char
  elseif step.kind == "await" then
    return "Waiting on " .. step.quantity .. " " .. item .. " from " .. step.from
  end
  return step.id
end

local function refreshSoon()
  App:Later(function() App:Refresh() end)
end

function TaskListView:render(c, win)
  win:SetHeader(nil, "Task List")
  local s = App:Compute()
  local global = App.global
  c.y = c.y + 4

  if #s.steps == 0 then
    c:Text(8, c.y, c.width - 16, "No tasks. Add a recipe from the Chain tab.", { font = GameFontHighlight })
    c.y = c.y + 22
  end

  for i, step in ipairs(s.steps) do
    if i % 2 == 0 then c:Stripe(c.y, ROW) end
    local done = ns.Tasks.isDone(step, s.obs, global.overrides)
    local have, _, target = ns.Tasks.progress(step, s.obs)
    local ready = done or ns.Tasks.ready(step, s.byId, s.obs, global.overrides)
    c:Check(4, c.y + 1, done, function()
      global.overrides[step.id] = not done
      refreshSoon()
    end)
    if step.itemID then c:Icon(30, c.y + 3, 18, step.itemID) end
    local text = stepText(step, done, s.obs)
    if done then
      text = Kit.GREY .. text .. "|r"
    elseif not ready then
      text = DIM .. text .. "|r" .. Kit.GREY .. "  (waiting)|r"
    elseif step.char == App.charKey then
      text = Kit.YELLOW .. text .. "|r"
    end
    if not done and (step.kind == "buy" or step.kind == "mail") then
      local bank = ns.Tasks.inBank(step, s.obs)
      if bank > 0 then text = text .. Kit.ORANGE .. "  " .. bank .. " in bank|r" end
    end
    c:Text(54, c.y + 4, c.width - 236, text, { font = GameFontHighlight })
    c:Text(c.width - 178, c.y + 4, 60, math.min(have, target) .. "/" .. target, { justify = "RIGHT" })

    local mailable = not done and App:MailableCount(step, s.obs)
    if mailable then
      local b = c:Button(c.width - 110, c.y + 1, 64, 22, "Mail", function()
        App:MailStep(step, mailable)
      end)
      b.ccMailStep = step.id
    end
    if global.overrides[step.id] ~= nil then
      c:Link(c.width - 42, c.y + 4, 40, Kit.GREY .. "auto|r", function()
        global.overrides[step.id] = nil
        refreshSoon()
      end, "Ticked by hand. Click to tick automatically again.")
    end
    c.y = c.y + ROW
  end

  -- What the list is for: every plan of a recipe added together.
  c:Header("Making")
  local making = ns.Plans.summary(global.store)
  if #making == 0 then
    c:Text(8, c.y, c.width - 16, Kit.GREY .. "Nothing yet.|r")
    c.y = c.y + 18
  end
  for _, entry in ipairs(making) do
    local recipe = global.recipes[entry.recipeID]
    if recipe then c:Icon(8, c.y + 2, 20, recipe.output.itemID) end
    local label = entry.quantity .. " " .. recipeName(entry.recipeID)
    if entry.owner and entry.owner ~= App.charKey then label = label .. Kit.GREY .. " (" .. entry.owner .. ")|r" end
    c:Text(34, c.y + 4, c.width - 240, label, { font = GameFontHighlight })
    c:Button(c.width - 200, c.y + 2, 100, 22, "View Chain", function()
      local plan = global.store.plans[entry.ids[1]] or {}
      App:ViewChain(entry.recipeID, entry.quantity, plan.choices, plan.crafterChoices)
    end)
    c:Button(c.width - 96, c.y + 2, 90, 22, "Remove", function()
      for _, id in ipairs(entry.ids) do App:RemovePlan(id) end
      App:Later(function() App:SnapshotCounts() end)
    end)
    c.y = c.y + 28
  end
end

Window.views[Window.TAB_TASKS] = TaskListView

App:OnEnableDo(function(app)
  -- OnEnable runs at PLAYER_LOGIN.
  C_Timer.After(5, function()
    local n = app:Compute().pending
    if n > 0 then app:Say(n .. " tasks waiting — /cc") end
  end)
end)
