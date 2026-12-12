-- Records mail sent (recipient + attachments, committed on MAIL_SEND_SUCCESS) and
-- items taken from the inbox (with their sender), via hooksecurefunc. At a mailbox the
-- Task List offers "Mail" on this character's mail steps: App:MailStep attaches the
-- items from the bags and sends them.
local _, ns = ...
local App = ns.App

local Mail = {}
LibStub("AceEvent-3.0"):Embed(Mail)

local pending

local function itemIDFromLink(link)
  local id = link and link:match("item:(%d+)")
  return id and tonumber(id) or nil
end

local function onSendMail(recipient)
  local items, any = {}, false
  for i = 1, (ATTACHMENTS_MAX_SEND or 12) do
    local _, itemID, _, count = GetSendMailItem(i)
    if type(itemID) ~= "number" then itemID = itemIDFromLink(GetSendMailItemLink(i)) end
    if itemID and count and count > 0 then
      items[itemID] = (items[itemID] or 0) + count
      any = true
    end
  end
  local to = ns.DB.canonicalName(App.global, recipient, App.realm, App.regional)
  pending = (any and to) and { to = to, items = items } or nil
end

-- Inbox takes are only requests (they fail with full bags): remember what was asked
-- for and the bag count then; record it when it shows up in the bags.
local RECEIPT_WAIT = 10   -- seconds a requested take may take to arrive
local receipts = {}
local receiptsGen = 0

local function settleReceipts()
  if next(receipts) == nil then return end
  local counts = {}
  for itemID in pairs(receipts) do counts[itemID] = C_Item.GetItemCount(itemID, false) end
  receipts = ns.Obs.settleReceipts(App.global.obs, App.charKey, receipts, counts)
  App:Refresh()
end

local function recordTaken(index, attachIndex)
  local sender = select(3, GetInboxHeaderInfo(index))
  local from = ns.DB.canonicalName(App.global, sender, App.realm, App.regional)
  if not from then return end
  local first, last = 1, (ATTACHMENTS_MAX_RECEIVE or 16)
  if attachIndex then first, last = attachIndex, attachIndex end
  local any = false
  for a = first, last do
    local _, itemID, _, count = GetInboxItem(index, a)
    if type(itemID) ~= "number" then itemID = itemIDFromLink(GetInboxItemLink(index, a)) end
    if itemID and count and count > 0 then
      ns.Obs.expectReceipt(receipts, itemID, C_Item.GetItemCount(itemID, false), from, count)
      any = true
    end
  end
  if any then
    receiptsGen = receiptsGen + 1
    local mine = receiptsGen
    C_Timer.After(RECEIPT_WAIT, function()
      if mine == receiptsGen then receipts = {} end
    end)
  end
end

App.atMailbox = false

-- Backpack (0), the bag slots and the reagent bag where the client has one.
local function lastBag() return NUM_TOTAL_EQUIPPED_BAG_SLOTS or NUM_BAG_SLOTS or 4 end

-- Items to mail for a step, when this character can mail them now: at a mailbox,
-- sender is this character, and all of what is left is in the bags. Else nil.
function App:MailableCount(step, obs)
  if not self.atMailbox or step.kind ~= "mail" or step.from ~= self.charKey then return nil end
  local sent = ns.Tasks.progress(step, obs)
  local left = step.quantity - sent
  if left <= 0 then return nil end
  if (C_Item.GetItemCount(step.itemID, false) or 0) < left then return nil end
  return left
end

-- Attaches n of the step's item from the bags (splitting a stack when needed) and
-- sends them to step.to. The SendMail hook records it like any other mail.
function App:MailStep(step, n)
  if not self.atMailbox then return end
  if MailFrameTab_OnClick then MailFrameTab_OnClick(nil, 2) end
  if ClearCursor then ClearCursor() end
  ClearSendMail()
  local slot, left = 1, n
  local maxSlots = ATTACHMENTS_MAX_SEND or 12
  for bag = 0, lastBag() do
    for s = 1, (C_Container.GetContainerNumSlots(bag) or 0) do
      if left <= 0 or slot > maxSlots then break end
      local info = C_Container.GetContainerItemInfo(bag, s)
      if info and info.itemID == step.itemID and not info.isLocked then
        local count = info.stackCount or 1
        if count <= left then
          C_Container.PickupContainerItem(bag, s)
        else
          C_Container.SplitContainerItem(bag, s, left)
          count = left
        end
        ClickSendMailItemButton(slot)
        slot = slot + 1
        left = left - count
      end
    end
  end
  local attached = n - left
  if attached <= 0 then
    self:Say("Couldn't find the items in your bags.")
    return
  end
  local name = self:NameOf(step.itemID) or ("item " .. step.itemID)
  SendMail(step.to, attached .. " " .. name, "")
  if left > 0 then
    self:Say("Mailed " .. attached .. " (a mail holds " .. maxSlots .. " stacks); click Mail again for the rest.")
  end
end

local function hasPendingMailSteps()
  local s = App:Compute()
  for _, step in ipairs(s.steps) do
    if step.kind == "mail" and step.char == App.charKey
      and not ns.Tasks.isDone(step, s.obs, App.global.overrides, s.latched) then
      return true
    end
  end
  return false
end

App:OnEnableDo(function(app)
  hooksecurefunc("SendMail", onSendMail)
  hooksecurefunc("TakeInboxItem", recordTaken)
  hooksecurefunc("AutoLootMailItem", function(index) recordTaken(index, nil) end)

  app:SafeRegister(Mail, "MAIL_SEND_SUCCESS", function()
    ns.Obs.commitMail(app.global.obs, app.charKey, pending)
    pending = nil
    app:Refresh()
  end)
  app:SafeRegister(Mail, "MAIL_FAILED", function() pending = nil end)
  app:SafeRegister(Mail, "BAG_UPDATE_DELAYED", settleReceipts)
  app:SafeRegister(Mail, "MAIL_SHOW", function()
    app.atMailbox = true
    app:Refresh()
    if app.ShowTaskList and hasPendingMailSteps() then app:ShowTaskList() end
  end)
  app:SafeRegister(Mail, "MAIL_CLOSED", function()
    app.atMailbox = false
    app:Refresh()
  end)
end)
