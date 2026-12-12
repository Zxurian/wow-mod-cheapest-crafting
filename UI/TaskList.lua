-- Task List tab of the Cheapest Crafting window, and the one-line login reminder.
-- Each line states its task's total; the columns say where the items are (Alts =
-- other characters' bags + bank). Steps are ticked from what happened (bags, mail,
-- crafts) or by hand, and stay ticked once met. A step whose items aren't there yet
-- is dimmed; a ready step for the character you're on is yellow. At a mailbox, "Mail"
-- sends a mail step's items. Under each work order: materials its remaining crafts
-- are short of in the crafter's bags.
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

local function stepText(step)
  local item = step.itemID and Kit.ItemName(step.itemID)
  if step.kind == "buy" then
    return "Obtain " .. step.quantity .. " " .. item .. Kit.GREY .. " (" .. step.char .. ")|r"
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

-- Column x offsets from the right edge: Alts, In Bank, On Hand, Required.
local COLS = { { "alts", "Alts", 330 }, { "bank", "In Bank", 275 }, { "onHand", "On Hand", 220 },
               { "required", "Required", 165 } }
local COL_W = 52

local function altsTip(altsBy)
  local lines = {}
  for _, a in ipairs(altsBy) do lines[#lines + 1] = a.char .. ": " .. a.bags .. " bags, " .. a.bank .. " bank" end
  return #lines > 0 and table.concat(lines, "\n") or nil
end

function TaskListView:render(c, win)
  win:SetHeader(nil, "Task List")
  local s = App:Compute()
  local global = App.global
  self.cells = {}
  c.y = c.y + 4

  if #s.steps > 0 then
    for _, col in ipairs(COLS) do
      c:Text(c.width - col[3], c.y, COL_W, Kit.GREY .. col[2] .. "|r", { justify = "RIGHT" })
    end
    c.y = c.y + 16
  end

  if #s.steps == 0 then
    c:Text(8, c.y, c.width - 16, "No tasks. Add a recipe from the Chain tab.", { font = GameFontHighlight })
    c.y = c.y + 22
  end

  for i, step in ipairs(s.steps) do
    if i % 2 == 0 then c:Stripe(c.y, ROW) end
    local done = ns.Tasks.isDone(step, s.obs, global.overrides, s.latched)
    local ready = done or ns.Tasks.ready(step, s.byId, s.obs, global.overrides, s.latched)
    c:Check(4, c.y + 1, done, function()
      global.overrides[step.id] = not done
      refreshSoon()
    end)
    if step.itemID then c:Icon(30, c.y + 3, 18, step.itemID) end
    local text = stepText(step)
    if done then
      text = Kit.GREY .. text .. "|r"
    elseif not ready then
      text = DIM .. text .. "|r" .. Kit.GREY .. "  (waiting)|r"
    elseif step.char == App.charKey then
      text = Kit.YELLOW .. text .. "|r"
    end
    c:Text(54, c.y + 4, c.width - 54 - 340, text, { font = GameFontHighlight })
    local cols = ns.Tasks.columns(step, s.obs)
    local cells = {}
    for _, col in ipairs(COLS) do
      local value = tostring(cols[col[1]])
      if col[1] == "alts" then
        cells.alts = c:Link(c.width - col[3], c.y + 4, COL_W, value, nil, altsTip(cols.altsBy), "RIGHT")
      else
        cells[col[1]] = c:Text(c.width - col[3], c.y + 4, COL_W, value, { justify = "RIGHT" })
      end
    end
    self.cells[step.id] = cells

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
  c:Header("Work Orders")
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
    c:Text(34, c.y + 4, c.width - 340, label, { font = GameFontHighlight })
    local craft = App:WorkOrderCraft(entry.ids)
    if craft then
      local b = c:Button(c.width - 300, c.y + 2, 96, 22, "Craft " .. craft.remaining, function()
        App:CraftWorkOrder(craft.step, craft.remaining)
      end)
      if not craft.ready then b:Disable() end
      b:SetMotionScriptsWhileDisabled(true)
      b:SetScript("OnEnter", function(btn)
        GameTooltip:SetOwner(btn, "ANCHOR_RIGHT")
        GameTooltip:SetText(craft.reason or ("Craft " .. craft.remaining .. " " .. recipeName(entry.recipeID)))
        GameTooltip:Show()
      end)
      b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    end
    c:Button(c.width - 200, c.y + 2, 100, 22, "View Chain", function()
      local plan = global.store.plans[entry.ids[1]] or {}
      App:ViewChain(entry.recipeID, entry.quantity, plan.choices, plan.crafterChoices)
    end)
    c:Button(c.width - 96, c.y + 2, 90, 22, "Remove", function()
      for _, id in ipairs(entry.ids) do App:RemovePlan(id) end
      App:Later(function() App:SnapshotCounts() end)
    end)
    c.y = c.y + 28
    for _, short in ipairs(s.shortages or {}) do
      if self:belongs(short.step, entry.ids) then
        local st = short.step
        local per = st.perCraft or (((st.crafts or 0) > 0) and st.quantity / st.crafts) or 1
        local made = st.itemID and Kit.ItemName(st.itemID) or recipeName(st.recipeID)
        c:Text(34, c.y, c.width - 40, Kit.RED .. "short " .. (short.need - short.have) .. " "
               .. Kit.ItemName(short.itemID) .. " for the last " .. math.floor(short.remaining * per) .. " " .. made
               .. " (have " .. short.have .. ", need " .. short.need .. ")|r")
        c.y = c.y + 18
      end
    end
  end
end

-- Whether a step is part of one of these plans.
function TaskListView:belongs(step, planIDs)
  for _, p in ipairs(step.plans or {}) do
    for _, id in ipairs(planIDs) do if p == id then return true end end
  end
  return false
end

Window.views[Window.TAB_TASKS] = TaskListView

App:OnEnableDo(function(app)
  -- OnEnable runs at PLAYER_LOGIN.
  C_Timer.After(5, function()
    local n = app:Compute().pending
    if n > 0 then app:Say(n .. " tasks waiting — /cc") end
  end)
end)
