-- Records mail sent (recipient + attachments, committed on MAIL_SEND_SUCCESS) and
-- items taken from the inbox (with their sender). Observation only: hooksecurefunc.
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
  local to = ns.DB.canonicalName(App.global, recipient, GetNormalizedRealmName())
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
  local from = ns.DB.canonicalName(App.global, sender, GetNormalizedRealmName())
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

local function hasPendingMailSteps()
  local s = App:Compute()
  for _, step in ipairs(s.steps) do
    if step.kind == "mail" and step.char == App.charKey
      and not ns.Tasks.isDone(step, s.obs, App.global.overrides) then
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
    if app.ShowTaskList and hasPendingMailSteps() then app:ShowTaskList() end
  end)
end)
