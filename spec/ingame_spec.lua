-- Drives the real Main.lua, Game/ and UI/ files through a fake client (spec/wowmock.lua).
local Mock = require("spec.wowmock")

local SHOULDERS, BOLT, WOOL, THREAD = 4314, 2997, 2592, 2321

local function slot(q, ids)
  local reagents = {}
  for i, id in ipairs(ids) do reagents[i] = { itemID = id } end
  return { required = true, reagentType = 1, quantityRequired = q, reagents = reagents }
end

local function tailoring()
  return { name = "Tailoring", recipes = {
    [3848] = { name = "Double-stitched Woolen Shoulders", learned = true,
               schematic = { outputItemID = SHOULDERS, quantityMin = 1, quantityMax = 1,
                             reagentSlotSchematics = { slot(3, { BOLT }), slot(2, { THREAD }) } } },
    [2964] = { name = "Bolt of Woolen Cloth", learned = true,
               schematic = { outputItemID = BOLT, quantityMin = 1, quantityMax = 1,
                             reagentSlotSchematics = { slot(3, { WOOL }) } } },
  } }
end

local function newWorld(opts)
  opts = opts or {}
  return Mock.new{
    items = opts.items or { [SHOULDERS] = { name = "Double-stitched Woolen Shoulders" },
                            [BOLT] = { name = "Bolt of Woolen Cloth" }, [WOOL] = { name = "Wool Cloth" },
                            [THREAD] = { name = "Fine Thread" } },
    tsm = opts.tsm or { [WOOL] = 50, [BOLT] = 400, [THREAD] = 100, [SHOULDERS] = 3000 },
    professionList = opts.professionList,
    realm = opts.realm, displayRealm = opts.displayRealm,
    regional = opts.regional, surname = opts.surname,
    professionIndices = opts.professionIndices,
  }
end

local function chainWorld(opts)
  local w = newWorld(opts):login()
  w:openProfession(tailoring())
  w:selectRecipe(3848)
  return w
end

local function text(w, name) return Mock.joined(w.env[name]) end
local function has(haystack, needle) return haystack:find(needle, 1, true) ~= nil end

describe("in game (fake client)", function()
  it("loads and logs in without errors", function()
    local w = newWorld():login()
    assert.is_table(w.ns.App)
    assert.equal("Main Smith", w.ns.App.charKey)
  end)

  describe("minimap button", function()
    it("sits on the minimap edge", function()
      local w = newWorld():login()
      local b = w.env.CheapestCraftingMinimapButton
      local _, _, _, x, y = b:GetPoint(1)
      local r = math.sqrt(x * x + y * y)
      assert.is_true(r > 99 and r < 115, "radius " .. r)
    end)

    it("left-click opens and closes the window, right-click opens Options", function()
      local w = newWorld():login()
      local b = w.env.CheapestCraftingMinimapButton
      b:Click("LeftButton"); w:runTimers()
      assert.is_true(w.env.CheapestCraftingFrame:IsShown())
      b:Click("LeftButton"); w:runTimers()
      assert.is_false(w.env.CheapestCraftingFrame:IsShown())
      b:Click("RightButton"); w:runTimers()
      assert.truthy(w.opened[#w.opened]:find("^settings:"))
    end)
  end)

  local function frameText(w) return text(w, "CheapestCraftingFrame") end
  local function frame(w) return w.env.CheapestCraftingFrame end
  local function addToTasks(w)
    Mock.findButton(frame(w), "Add Work Order"):Click(); w:runTimers()
  end
  local function tab(w, i) w.env["CheapestCraftingFrameTab" .. i]:Click(); w:runTimers() end
  local function choiceCell(w, path, kind)
    return Mock.findAll(frame(w), function(o) return o.ccChoicePath == path and o.ccChoice == kind end)[1]
  end

  describe("Chain tab", function()
    it("opens beside the profession window, clear of its side tabs", function()
      local w = chainWorld()
      local f = frame(w)
      assert.is_true(f:IsShown())
      local _, rel, _, x = f:GetPoint(1)
      assert.equal(w.env.ProfessionsFrame, rel)
      assert.is_true(x >= 62, "x " .. tostring(x))
      local t = frameText(w)
      for _, s in ipairs({ "Double-stitched Woolen Shoulders", "Bolt of Woolen Cloth", "Wool Cloth", "Fine Thread",
                           "Item", "Buy", "Craft", "Full chain cost", "Profit", "after 5% AH cut",
                           "Cheapest Build List", "To buy", "Total to buy", "Add Work Order" }) do
        assert.is_true(has(t, s), "missing " .. s)
      end
      assert.is_false(has(t, "Use\n")); assert.is_false(has(t, "Raw materials"))
      w:closeProfession()
      assert.is_false(f:IsShown())
    end)

    it("clears side tabs that stick out further", function()
      local w = newWorld():login()
      w:openProfession(tailoring()); w:closeProfession()
      local pf = w.env.ProfessionsFrame
      pf.__right = 1000
      local tabs = w.env.CreateFrame("Frame", nil, pf)
      tabs.__right = 1090
      w:openProfession(tailoring())
      local _, _, _, x = frame(w):GetPoint(1)
      assert.equal(94, x)
    end)

    it("can be dragged, keeps that place, and Options puts it back", function()
      local w = chainWorld()
      local f = frame(w)
      f:ClearAllPoints(); f:SetPoint("CENTER", w.env.UIParent, "CENTER", 40, 50)
      f.__scripts.OnDragStop(f)
      local pos = w.ns.App.profile.window
      assert.is_false(pos.attached); assert.equal(40, pos.x)
      w:closeProfession(); w:openProfession(tailoring())
      local _, rel, _, x = f:GetPoint(1)
      assert.equal(w.env.UIParent, rel); assert.equal(40, x)
      w.options.CheapestCrafting().args.resetWindow.func()
      local _, rel2 = f:GetPoint(1)
      assert.equal(w.env.ProfessionsFrame, rel2)
    end)

    it("shows item icons in the tree and the build list", function()
      local w = chainWorld()
      local icons = Mock.findAll(frame(w), function(o) return o.__texture == 134400 + WOOL end)
      assert.is_true(#icons >= 2, "wool icons: " .. #icons)
    end)

    it("expands and collapses with arrow buttons", function()
      local w = chainWorld()
      local arrows = Mock.findAll(frame(w), function(o) return o.ccPath == "4314/2997" end)
      assert.equal(1, #arrows)
      assert.is_true((arrows[1].art.__atlas or arrows[1].art.__texture) ~= nil)
      local function woolIcons()
        return #Mock.findAll(frame(w), function(o) return o.__texture == 134400 + WOOL end)
      end
      assert.equal(2, woolIcons())  -- tree row + build list
      arrows[1]:Click(); w:runTimers()
      assert.equal(1, woolIcons())  -- build list only
    end)

    it("updates as the quantity is typed, and with the arrows", function()
      local w = chainWorld()
      local box = w.env.CheapestCraftingQuantity
      box:SetText("3")
      box.__scripts.OnTextChanged(box, true)
      w:runTimers()
      assert.equal(3, w.ns.CraftChain.state.quantity)
      assert.is_true(has(frameText(w), "27"))  -- 27 wool cloth
      w.env.CheapestCraftingQuantityUp:Click(); w:runTimers()
      assert.equal(4, w.ns.CraftChain.state.quantity); assert.equal("4", box:GetText())
      w.env.CheapestCraftingQuantityDown:Click(); w:runTimers()
      w.env.CheapestCraftingQuantityDown:Click(); w:runTimers()
      assert.equal(2, w.ns.CraftChain.state.quantity)
      box:SetText(""); box.__scripts.OnTextChanged(box, true); w:runTimers()
      assert.equal(1, w.ns.CraftChain.state.quantity)
    end)

    it("uses a placeholder for uncached items, then the name when it arrives", function()
      local w = newWorld{ items = { [SHOULDERS] = { name = "Double-stitched Woolen Shoulders" },
                                    [BOLT] = { name = "Bolt of Woolen Cloth" }, [WOOL] = { name = "Wool Cloth" } } }
      w:login(); w:openProfession(tailoring()); w:selectRecipe(3848)
      assert.is_true(has(frameText(w), "Item #2321"))
      w.items[THREAD] = { name = "Fine Thread" }
      w:fire("GET_ITEM_INFO_RECEIVED", THREAD, true); w:runTimers()
      assert.is_true(has(frameText(w), "Fine Thread"))
    end)

    it("lines under a bought line say not needed, not (have)", function()
      local w = chainWorld()
      choiceCell(w, "4314/2997", "buy"):Click(); w:runTimers()
      w.ns.CraftChain.state.expanded["4314/2997"] = true
      w.ns.Window:render()
      local t = frameText(w)
      assert.is_true(has(t, "not needed"), t); assert.is_false(has(t, "(have)"), t)
    end)

    it("shows what you have on bought lines, and owned crafts' reagents as not needed", function()
      local w = newWorld():login()
      w.bags[THREAD] = 49; w.bags[BOLT] = 3
      w:openProfession(tailoring()); w:selectRecipe(3848)
      local t = frameText(w)
      assert.is_true(has(t, "2|cff888888 (have 2)|r"), t)   -- Fine Thread
      assert.is_true(has(t, "3|cff888888 (have 3)|r"), t)   -- Bolts
      assert.is_true(has(t, "not needed"), t)                -- their Wool Cloth
      assert.is_false(has(t, "(have)|r"), t)
    end)

    it("lines you already have in full, and lines under them, highlight neither Buy nor Craft", function()
      local w = newWorld():login()
      w.bags[BOLT] = 3; w.bags[THREAD] = 2           -- everything one pair of shoulders needs
      w:openProfession(tailoring()); w:selectRecipe(3848)
      for _, path in ipairs({ "4314/2997", "4314/2997/2592", "4314/2321" }) do
        for _, kind in ipairs({ "buy", "craft" }) do
          local cell = choiceCell(w, path, kind)
          if cell then
            assert.is_false(cell.ccSelected, path .. " " .. kind .. " has the gold box")
            assert.is_false(cell.ccCheaper, path .. " " .. kind .. " is green")
          end
        end
      end
      assert.is_true(choiceCell(w, "4314", "craft").ccSelected)   -- the product is still made
    end)

    it("a line you have only part of keeps its highlight", function()
      local w = newWorld():login()
      w.bags[BOLT] = 2
      w:openProfession(tailoring()); w:selectRecipe(3848)
      assert.is_true(choiceCell(w, "4314/2997", "craft").ccSelected)
    end)

    it("clicking a Buy or Craft cost chooses it", function()
      local w = chainWorld()
      choiceCell(w, "4314/2997", "buy"):Click(); w:runTimers()
      assert.equal("buy", w.ns.CraftChain.state.choices["4314/2997"])
      choiceCell(w, "4314/2997", "craft"):Click(); w:runTimers()
      assert.equal("craft", w.ns.CraftChain.state.choices["4314/2997"])
    end)

    it("offers Buy on the product line and picks it when cheaper", function()
      local w = chainWorld{ tsm = { [WOOL] = 50, [BOLT] = 400, [THREAD] = 100, [SHOULDERS] = 100 } }
      assert.is_table(choiceCell(w, "4314", "buy"))
      assert.is_table(choiceCell(w, "4314", "craft"))
      assert.is_true(has(frameText(w), "not needed"))
      addToTasks(w)
      tab(w, 2)
      assert.is_true(has(frameText(w), "Obtain 1 Double-stitched Woolen Shoulders"), frameText(w))
      tab(w, 1)
      choiceCell(w, "4314", "craft"):Click(); w:runTimers()
      assert.equal("craft", w.ns.CraftChain.state.choices["4314"])
    end)

    it("shows ~ on AH buy prices that are estimates", function()
      local w = chainWorld()
      local cell = choiceCell(w, "4314/2997", "buy")        -- Bolts: the TSM estimate
      assert.equal("~", cell:GetText():sub(1, 1), cell:GetText())
      local craft = choiceCell(w, "4314/2997", "craft")      -- a craft cost is not an AH buy price
      assert.are_not.equal("~", craft:GetText():sub(1, 1))
    end)

    it("colours g, s and c in money", function()
      local w = chainWorld()
      assert.is_true(has(frameText(w), "|cffeda55fc|r"))
    end)

    it("adds the chain to the Task List; the Shopping List tab lists what to buy", function()
      local w = chainWorld()
      local box = w.env.CheapestCraftingQuantity
      box:SetText("3"); box.__scripts.OnTextChanged(box, true); w:runTimers()
      addToTasks(w)
      assert.is_true(has(w.chat[#w.chat], "Added 3 Double-stitched Woolen Shoulders to the Task List"), w.chat[#w.chat])
      tab(w, 3)
      local t = frameText(w)
      for _, s in ipairs({ "Estimated Prices", "Auction House", "Wool Cloth", "Fine Thread", "27", "AH total" }) do
        assert.is_true(has(t, s), "missing " .. s .. " in:\n" .. t)
      end
      tab(w, 2)
      assert.is_true(has(frameText(w), "Craft 3 Double-stitched Woolen Shoulders"))
      tab(w, 1)
      assert.is_true(has(frameText(w), "Full chain cost"))
    end)
  end)

  describe("Shopping List tab", function()
    it("says when it is empty", function()
      local w = newWorld():login()
      w:slashCmd("cc", "list")
      assert.is_true(has(frameText(w), "Nothing to buy"))
    end)

    it("shows learned vendors in the Vendor section", function()
      local w = chainWorld()
      w.merchant = { name = "Vendor Bob", faction = "Alliance", items = {
        { itemID = THREAD, info = { name = "Fine Thread", price = 100, stackCount = 1, numAvailable = -1,
                                    hasExtendedCost = false, isPurchasable = true } } } }
      w:fire("MERCHANT_SHOW"); w:runTimers()
      assert.is_table(w.ns.App.global.vendors[THREAD]["Vendor Bob"])
      addToTasks(w)
      w:slashCmd("cc", "list")
      local t = frameText(w)
      assert.is_true(has(t, "Vendor Bob"), t); assert.is_true(has(t, "Stormwind City"))
    end)
  end)

  describe("at a merchant", function()
    local function bob(w, lot)
      w.merchant = { name = "Vendor Bob", faction = "Alliance", items = {
        { itemID = THREAD, info = { name = "Fine Thread", price = 100, stackCount = lot or 1, numAvailable = -1,
                                    hasExtendedCost = false, isPurchasable = true } } } }
    end

    it("opens the Shopping List with a Buy button for what is missing", function()
      local w = chainWorld()
      bob(w); w:fire("MERCHANT_SHOW"); w:runTimers()   -- learn the vendor
      w:fire("MERCHANT_CLOSED"); w:runTimers()
      w.bags[THREAD] = 1
      addToTasks(w)
      frame(w):Hide()
      w:fire("MERCHANT_SHOW"); w:runTimers()
      assert.is_true(frame(w):IsShown()); assert.equal(3, w.ns.Window.tab)
      local b = Mock.findAll(frame(w), function(o) return o.ccBuyItem == THREAD end)[1]
      assert.is_table(b); assert.equal("Buy 1", b:GetText())
      b:Click(); w:runTimers()
      assert.same({ { itemID = THREAD, count = 1 } }, w.bought)
      w:fire("MERCHANT_CLOSED"); w:runTimers()
      assert.is_nil(Mock.findAll(frame(w), function(o) return o.ccBuyItem ~= nil end)[1])
    end)

    it("buys whole lots, in chunks the merchant allows", function()
      local w = newWorld():login()
      bob(w, 5); w:fire("MERCHANT_SHOW"); w:runTimers()
      w.ns.App:BuyFromMerchant(THREAD, 43)
      assert.same({ { itemID = THREAD, count = 20 }, { itemID = THREAD, count = 20 },
                    { itemID = THREAD, count = 5 } }, w.bought)
    end)

    local function bobBoth(w, threadPrice)
      w.merchant = { name = "Vendor Bob", faction = "Alliance", items = {
        { itemID = THREAD, info = { name = "Fine Thread", price = threadPrice or 100, stackCount = 1, numAvailable = -1,
                                    hasExtendedCost = false, isPurchasable = true } },
        { itemID = WOOL, info = { name = "Wool Cloth", price = 50, stackCount = 1, numAvailable = -1,
                                  hasExtendedCost = false, isPurchasable = true } } } }
    end
    local function revisit(threadPrice)
      local first = chainWorld()
      bobBoth(first); first:fire("MERCHANT_SHOW"); first:runTimers()
      first:fire("MERCHANT_CLOSED"); first:runTimers()
      addToTasks(first)
      bobBoth(first, threadPrice)
      first:fire("MERCHANT_SHOW"); first:runTimers()
      return first
    end

    it("each click of Buy all buys the next item the vendor sells", function()
      local w = revisit()
      local b = Mock.findButton(frame(w), "Buy all from this vendor (2)")
      assert.is_table(b, frameText(w))
      b:Click(); w:runTimers()
      assert.same({ { itemID = THREAD, count = 2 } }, w.bought)
      Mock.findButton(frame(w), "Buy all from this vendor (1)"):Click(); w:runTimers()
      assert.same({ { itemID = THREAD, count = 2 }, { itemID = WOOL, count = 9 } }, w.bought)
      local done = Mock.findButton(frame(w), "Bought everything here")
      assert.is_table(done); assert.is_false(done:IsEnabled())
    end)

    it("asks when the vendor's price went up", function()
      local w = revisit(120)
      Mock.findButton(frame(w), "Buy all from this vendor"):Click(); w:runTimers()   -- Wool: price unchanged
      Mock.findButton(frame(w), "Buy all from this vendor"):Click(); w:runTimers()   -- Thread: 100 -> 120
      assert.same({ { itemID = WOOL, count = 9 } }, w.bought)
      assert.is_true(has(frameText(w), "Fine Thread costs 1s 20c here now, 20% above the 1s seen before"), frameText(w))
      Mock.findButton(frame(w), "Buy anyway"):Click(); w:runTimers()
      assert.same({ { itemID = WOOL, count = 9 }, { itemID = THREAD, count = 2 } }, w.bought)
    end)

    it("the per-item Buy button uses the guard too", function()
      local w = revisit(120)
      Mock.findAll(frame(w), function(o) return o.ccBuyItem == THREAD end)[1]:Click(); w:runTimers()
      assert.same({}, w.bought)
      Mock.findButton(frame(w), "Skip"):Click(); w:runTimers()
      assert.same({}, w.bought)
      assert.is_nil(Mock.findAll(frame(w), function(o) return o.ccBuyItem == THREAD end)[1])
    end)

    it("a second buy of the same item this visit does nothing", function()
      local w = revisit()
      w.ns.App:GuardedMerchantBuy(THREAD, 2); w.ns.App:GuardedMerchantBuy(THREAD, 2)
      assert.same({ { itemID = THREAD, count = 2 } }, w.bought)
    end)

    it("does not buy the same item twice on a quick second click", function()
      local w = revisit()
      Mock.findAll(frame(w), function(o) return o.ccBuyItem == THREAD end)[1]:Click(); w:runTimers()
      assert.is_nil(Mock.findAll(frame(w), function(o) return o.ccBuyItem == THREAD end)[1])
      Mock.findButton(frame(w), "Buy all from this vendor (1)"):Click(); w:runTimers()
      assert.same({ { itemID = THREAD, count = 2 }, { itemID = WOOL, count = 9 } }, w.bought)
    end)

    it("does not open for a merchant who sells nothing on the list", function()
      local w = newWorld():login()
      bob(w); w:fire("MERCHANT_SHOW"); w:runTimers()
      assert.is_true(w.env.CheapestCraftingFrame == nil or not w.env.CheapestCraftingFrame:IsShown())
    end)
  end)

  describe("at the Auction House", function()
    local function listing(price, qty) return { { unitPrice = price, quantity = qty or 100 } } end
    local function ahWorld(listings)
      local w = chainWorld()
      addToTasks(w)
      w.ah.listings = listings or { [WOOL] = listing(50), [THREAD] = listing(100), [BOLT] = listing(400, 50),
                                    [SHOULDERS] = listing(3000, 5) }
      w:openAH()
      return w
    end
    local function scrape(w)
      Mock.findButton(frame(w), "Scrape Auction House"):Click(); w:runTimers()
    end
    local function chatHas(w, needle)
      for _, line in ipairs(w.chat) do if has(line, needle) then return true end end
      return false
    end

    it("opens the Shopping List at the AH, with nothing added to the AH window", function()
      local w = ahWorld()
      assert.is_true(frame(w):IsShown()); assert.equal(3, w.ns.Window.tab)
      assert.is_nil(Mock.findButton(w.env.AuctionHouseFrame, "Shopping List"))
      assert.is_nil(Mock.findButton(w.env.AuctionHouseFrame, "Scrape"))
      assert.is_table(Mock.findButton(frame(w), "Scrape Auction House"))
    end)

    it("shows ~ on AH prices until a recent scrape prices them exactly", function()
      local w = ahWorld()
      local t = frameText(w)
      assert.is_true(has(t, "AH total: ~"), t)
      assert.is_true(has(t, "~4|cffc7c7cfs|r 50|cffeda55fc|r"), t)   -- Wool: 9 x 50c, the TSM estimate
      scrape(w)
      t = frameText(w)
      assert.is_false(has(t, "~"), t)
      w:runTimers(901)
      w.ns.App:Refresh(); w:runTimers()        -- nothing redraws on a timer; the next event does
      assert.is_true(has(frameText(w), "AH total: ~"))
    end)

    it("/cc clearah clears all saved Auction House data", function()
      local w = ahWorld()
      scrape(w)
      w.ns.App.profile.confirmNeedsClick = true
      w.ns.App.notCommodity[THREAD] = true
      w:slashCmd("cc", "clearah")
      assert.same({}, w.ns.App.global.scrapes)
      assert.is_false(w.ns.App.profile.confirmNeedsClick)
      assert.same({}, w.ns.App.notCommodity)
      assert.is_true(chatHas(w, "Cleared all saved Auction House data (4 items)."))
      assert.is_true(has(frameText(w), "AH total: ~"))
    end)

    it("scrapes every item of the plans and shows Actual Prices", function()
      local w = ahWorld()
      scrape(w)
      assert.same({ THREAD, WOOL, BOLT, SHOULDERS }, w.ah.queries)
      local sc = w.ns.App.global.scrapes[WOOL]
      assert.equal(w.now, sc.scannedAt); assert.same({ { unitPrice = 50, quantity = 100 } }, sc.listings)
      assert.is_true(frame(w):IsShown()); assert.equal(3, w.ns.Window.tab)
      assert.is_true(has(frameText(w), "Actual Prices"), frameText(w))
      assert.same({}, w.blocked)
    end)

    it("switches to buying bolts when the scrape says so and tells you", function()
      local w = ahWorld()
      w.ah.listings[BOLT] = listing(100)
      scrape(w)
      assert.is_true(chatHas(w, "Prices changed: Bolt of Woolen Cloth is now cheaper to buy (saves 1s 50c). Task List updated."))
      assert.is_true(has(frameText(w), "Bolt of Woolen Cloth is now cheaper to buy"))   -- note on the list
      tab(w, 2)
      local t = frameText(w)
      assert.is_true(has(t, "Obtain 3 Bolt of Woolen Cloth"), t); assert.is_false(has(t, "Craft 3 Bolt"), t)
    end)

    it("says once what changed across several plans, savings added up", function()
      local w = chainWorld()
      addToTasks(w); addToTasks(w)                      -- the same recipe twice: two plans
      w.ah.listings = { [WOOL] = listing(50), [THREAD] = listing(100), [BOLT] = listing(100),
                        [SHOULDERS] = listing(3000, 5) }
      w:openAH()
      scrape(w)
      local n = 0
      for _, line in ipairs(w.chat) do if has(line, "Prices changed") then n = n + 1 end end
      assert.equal(1, n)
      assert.is_true(chatHas(w, "Prices changed: Bolt of Woolen Cloth is now cheaper to buy (saves 3s). Task List updated."))
      local _, notes = frameText(w):gsub("Prices changed", "")
      assert.equal(1, notes)
    end)

    it("says nothing changed when the plan stays as it is", function()
      local w = ahWorld()
      scrape(w)
      assert.is_true(chatHas(w, "Scraped 4 items"))
      assert.is_false(chatHas(w, "Prices changed"))
    end)

    it("waits for the throttle", function()
      local w = ahWorld()
      w.ah.throttled = true
      scrape(w)
      assert.same({}, w.ah.queries)
      assert.is_true(has(frameText(w), "Scraping 0/4"), frameText(w))
      w.ah.throttled = false
      w:fire("AUCTION_HOUSE_THROTTLED_SYSTEM_READY"); w:runTimers()
      assert.equal(4, #w.ah.queries)
    end)

    it("moves on when a search never answers", function()
      local w = ahWorld()
      w.ah.silent[BOLT] = true
      scrape(w)
      assert.same({ THREAD, WOOL, BOLT }, w.ah.queries)
      w:runTimers(6)
      assert.same({ THREAD, WOOL, BOLT, SHOULDERS }, w.ah.queries)
      assert.is_nil(w.ns.App.global.scrapes[BOLT]); assert.is_table(w.ns.App.global.scrapes[SHOULDERS])
    end)

    it("stops when the AH closes", function()
      local w = ahWorld()
      w.ah.throttled = true
      scrape(w)
      w:closeAH()
      w.ah.throttled = false
      w:openAH()
      w:fire("AUCTION_HOUSE_THROTTLED_SYSTEM_READY"); w:runTimers()
      assert.same({}, w.ah.queries)
    end)

    it("records your own searches of recipe items, not others", function()
      local w = ahWorld()
      w.ah.listings[99999] = listing(5)
      w:fire("COMMODITY_SEARCH_RESULTS_UPDATED", WOOL)
      w:fire("COMMODITY_SEARCH_RESULTS_UPDATED", 99999)
      assert.is_table(w.ns.App.global.scrapes[WOOL]); assert.is_nil(w.ns.App.global.scrapes[99999])
    end)

    describe("Buy next", function()
      local function scraped(listings)
        local w = ahWorld(listings)
        scrape(w)
        return w
      end
      local function click(w, label) Mock.findButton(frame(w), label):Click() end

      it("buys an item in one click when the price is within the guard", function()
        local w = scraped()
        assert.is_table(Mock.findButton(frame(w), "Buy next: 2 Fine Thread"))
        click(w, "Buy next"); w:runTimers(); w:runTimers()
        assert.same({ { itemID = THREAD, quantity = 2 } }, w.ah.starts)
        assert.same({ { itemID = THREAD, quantity = 2 } }, w.ah.confirms)
        assert.is_true(chatHas(w, "Bought 2 Fine Thread for 2s"))
        assert.equal(2, w.bags[THREAD])
        local t = frameText(w)
        assert.is_true(has(t, "Done"), t)
        assert.is_true(has(t, "Buy next: 9 Wool Cloth"), t)
        local S = w.ns.App:Compute()
        assert.is_true(w.ns.Tasks.isDone(S.byId["buy:Main Smith:" .. THREAD], S.obs, w.ns.App.global.overrides))
        assert.same({}, w.blocked)
      end)

      it("asks when the price is over the guard, and Buy anyway buys", function()
        local w = scraped()
        w.ah.markup = 110
        click(w, "Buy next"); w:runTimers()
        assert.same({}, w.ah.confirms)
        assert.is_true(has(frameText(w), "Fine Thread: 2s 20c is 10% above the scraped 2s"), frameText(w))
        click(w, "Buy anyway"); w:runTimers()
        assert.same({ { itemID = THREAD, quantity = 2 } }, w.ah.confirms)
        assert.same({}, w.blocked)
      end)

      it("Skip passes over the item this visit", function()
        local w = scraped()
        w.ah.markup = 110
        click(w, "Buy next"); w:runTimers()
        click(w, "Skip"); w:runTimers()
        assert.equal(1, w.ah.cancels)
        assert.is_false(has(frameText(w), "above the scraped"))
        click(w, "Buy next"); w:runTimers()
        assert.equal(WOOL, w.ah.starts[2].itemID)
      end)

      it("Rescrape searches the item again", function()
        local w = scraped()
        w.ah.markup = 110
        click(w, "Buy next"); w:runTimers()
        click(w, "Rescrape"); w:runTimers()
        assert.equal(THREAD, w.ah.queries[#w.ah.queries]); assert.equal(5, #w.ah.queries)
      end)

      it("falls back to a confirm click when the client blocks it", function()
        local w = scraped()
        w.ah.confirmNeedsHardware = true
        click(w, "Buy next"); w:runTimers()
        assert.same({ "ConfirmCommoditiesPurchase" }, w.blocked)
        assert.is_true(w.ns.App.profile.confirmNeedsClick)
        click(w, "Confirm 2 Fine Thread"); w:runTimers()
        assert.same({ { itemID = THREAD, quantity = 2 } }, w.ah.confirms)
        click(w, "Buy next"); w:runTimers()
        assert.equal(1, #w.blocked)                                    -- not tried again
        assert.is_table(Mock.findButton(frame(w), "Confirm 9 Wool Cloth"))
      end)

      it("skips an item bought this visit", function()
        local w = scraped()
        click(w, "Buy next"); w:runTimers()      -- bought; bag counts not taken yet
        click(w, "Buy next"); w:runTimers()
        assert.equal(WOOL, w.ah.starts[2].itemID)
      end)

      it("buys only what is listed", function()
        local w = scraped{ [WOOL] = listing(50), [THREAD] = listing(100, 1), [BOLT] = listing(400, 50),
                           [SHOULDERS] = listing(3000, 5) }
        click(w, "Buy next"); w:runTimers()
        assert.same({ { itemID = THREAD, quantity = 1 } }, w.ah.starts)
      end)

      it("checks a stale item first", function()
        local w = scraped()
        w:runTimers(4000)
        click(w, "Buy next"); w:runTimers()
        assert.same({}, w.ah.starts); assert.equal(THREAD, w.ah.queries[#w.ah.queries])
        click(w, "Buy next"); w:runTimers()
        assert.same({ { itemID = THREAD, quantity = 2 } }, w.ah.starts)
      end)

      it("ignores a price update it did not ask for", function()
        local w = scraped()
        w:fire("COMMODITY_PRICE_UPDATED", 1, 2); w:runTimers()
        assert.same({}, w.ah.confirms)
      end)

      it("leaves non-commodities to buy by hand", function()
        local w = scraped()
        w.items[THREAD].stack = 1
        w.ns.App:Refresh(); w:runTimers()
        local t = frameText(w)
        assert.is_true(has(t, "Buy next: 9 Wool Cloth"), t)
        assert.is_true(has(t, "Buy by hand: Fine Thread"), t)
      end)

      it("skips an item whose check never answers", function()
        local w = scraped()
        w:runTimers(4000)
        w.ah.silent[THREAD] = true
        click(w, "Buy next"); w:runTimers(); w:runTimers(6)
        assert.is_true(chatHas(w, "No answer for Fine Thread: skipped."))
        assert.is_table(Mock.findButton(frame(w), "Buy next: 9 Wool Cloth"))
      end)

      it("gives up on a price that never comes", function()
        local w = scraped()
        w.ah.dropStart = true
        click(w, "Buy next"); w:runTimers()
        assert.is_true(has(frameText(w), "Getting price"))
        w:runTimers(16)
        assert.is_true(chatHas(w, "No answer from the Auction House for 2 Fine Thread."))
        local b = Mock.findButton(frame(w), "Buy next: 2 Fine Thread")
        assert.is_table(b); assert.is_true(b:IsEnabled())
      end)

      it("asks again when the price expired before Buy anyway", function()
        local w = scraped()
        w.ah.markup = 110
        click(w, "Buy next"); w:runTimers()
        w.ah.quoteLeft = 0
        click(w, "Buy anyway"); w:runTimers()
        assert.same({}, w.ah.confirms)
        assert.is_true(chatHas(w, "The price for 2 Fine Thread expired"))
        assert.is_false(has(frameText(w), "above the scraped"))
      end)

      it("waits for the throttle before confirming", function()
        local w = scraped()
        click(w, "Buy next")
        w.ah.throttled = true
        w:runTimers()
        assert.same({}, w.ah.confirms)
        w.ah.throttled = false
        w:fire("AUCTION_HOUSE_THROTTLED_SYSTEM_READY"); w:runTimers()
        assert.same({ { itemID = THREAD, quantity = 2 } }, w.ah.confirms)
        assert.is_true(chatHas(w, "Bought 2 Fine Thread"))
      end)

      it("does not ask for a price while the AH is busy", function()
        local w = scraped()
        w.ah.throttled = true
        click(w, "Buy next"); w:runTimers()
        assert.same({}, w.ah.starts); assert.is_true(chatHas(w, "The Auction House is busy"))
      end)

      it("drops its price when another purchase starts meanwhile", function()
        local w = scraped()
        click(w, "Buy next")
        w.hardware = true; w.env.C_AuctionHouse.StartCommoditiesPurchase(WOOL, 1); w.hardware = false
        w:runTimers()
        assert.same({}, w.ah.confirms)
        assert.is_true(chatHas(w, "Another purchase was started"))
        assert.is_table(Mock.findButton(frame(w), "Buy next: 2 Fine Thread"))
      end)

      it("says when gold is short", function()
        local w = scraped()
        w.money = 1
        click(w, "Buy next"); w:runTimers()
        assert.same({}, w.ah.confirms); assert.is_true(chatHas(w, "Not enough gold for 2 Fine Thread (2s)"))
      end)
    end)

    it("leaves your own listings out of the scrape", function()
      local w = ahWorld{ [WOOL] = listing(50), [THREAD] = { { unitPrice = 10, quantity = 50, own = true },
                                                            { unitPrice = 100, quantity = 100 } },
                         [BOLT] = listing(400, 50), [SHOULDERS] = listing(3000, 5) }
      scrape(w)
      assert.same({ { unitPrice = 100, quantity = 100 } }, w.ns.App.global.scrapes[THREAD].listings)
    end)

    it("skips items that don't stack (not commodities)", function()
      local w = ahWorld()
      w.items[THREAD].stack = 1
      scrape(w)
      assert.same({ WOOL, BOLT, SHOULDERS }, w.ah.queries)
    end)

    it("learns from the search when an item is not a commodity", function()
      local w = ahWorld()
      w.ah.notCommodity[THREAD] = true
      scrape(w)
      assert.same({ THREAD, WOOL, BOLT, SHOULDERS }, w.ah.queries)
      assert.is_nil(w.ns.App.global.scrapes[THREAD])
      local t = frameText(w)
      assert.is_true(has(t, "Buy by hand: Fine Thread"), t); assert.is_true(has(t, "Buy next: 9 Wool Cloth"), t)
    end)
  end)

  describe("Task List tab", function()
    it("lists steps and plans, and removing the plan empties it", function()
      local w = chainWorld()
      addToTasks(w)
      w:slashCmd("cc")
      local t = frameText(w)
      assert.is_true(has(t, "Craft 1 Double-stitched Woolen Shoulders on Main Smith"), t)
      assert.is_false(has(t, "×"))
      assert.is_true(has(t, "Obtain 9 Wool Cloth"), t)
      for _, head in ipairs({ "Alts", "In Bank", "On Hand", "Required" }) do assert.is_true(has(t, head), head) end
      assert.is_true(has(t, "Work Orders"), t); assert.is_true(has(t, "1 Double-stitched Woolen Shoulders"), t)
      Mock.findButton(frame(w), "Remove"):Click(); w:runTimers()
      assert.is_true(has(frameText(w), "No tasks"))
    end)

    it("picking another recipe in the profession window switches back to the Chain tab", function()
      local w = chainWorld()
      tab(w, 2)
      assert.equal(2, w.ns.Window.tab)
      w:selectRecipe(2964); w:runTimers()
      assert.equal(1, w.ns.Window.tab)
      assert.is_true(frame(w):IsShown())
    end)

    describe("Craft button on a work order", function()
      local function ordered(qty)
        local w = chainWorld()
        local box = w.env.CheapestCraftingQuantity
        box:SetText(tostring(qty)); box.__scripts.OnTextChanged(box, true); w:runTimers()
        choiceCell(w, "4314/2997", "buy"):Click(); w:runTimers()     -- bolts bought: the shoulders craft is all
        addToTasks(w)
        w:slashCmd("cc")
        return w
      end
      local function craftButton(w) return Mock.findButton(frame(w), "Craft 2") end

      it("is greyed until the bags hold the reagents for every craft left", function()
        local w = ordered(2)
        local b = craftButton(w)
        assert.is_table(b); assert.is_false(b:IsEnabled())
        w.bags[BOLT] = 6; w.bags[THREAD] = 3; w:fire("BAG_UPDATE_DELAYED"); w:runTimers()
        assert.is_false(craftButton(w):IsEnabled())                 -- 4 thread needed
        w.bags[THREAD] = 4; w:fire("BAG_UPDATE_DELAYED"); w:runTimers()
        assert.is_true(craftButton(w):IsEnabled())
      end)

      it("crafts exactly what is left of the work order, in one click", function()
        local w = ordered(2)
        w.bags[BOLT] = 6; w.bags[THREAD] = 4; w:fire("BAG_UPDATE_DELAYED"); w:runTimers()
        craftButton(w):Click(); w:runTimers()
        assert.same({ { 3848, 2 } }, w.craftCalls)
        w:fire("UNIT_SPELLCAST_SUCCEEDED", "player", "x", 3848); w:runTimers()
        w.bags[BOLT] = 3; w.bags[THREAD] = 2; w:fire("BAG_UPDATE_DELAYED"); w:runTimers()
        assert.is_true(Mock.findButton(frame(w), "Craft 1"):IsEnabled())
      end)

      it("is greyed while the profession window is closed", function()
        local w = ordered(2)
        w.bags[BOLT] = 6; w.bags[THREAD] = 4; w:fire("BAG_UPDATE_DELAYED"); w:runTimers()
        w:closeProfession()
        w:slashCmd("cc")
        assert.is_false(craftButton(w):IsEnabled())
      end)

      it("updates when the profession window closes, without reopening the list", function()
        local w = ordered(2)
        w.bags[BOLT] = 6; w.bags[THREAD] = 4; w:fire("BAG_UPDATE_DELAYED"); w:runTimers()
        assert.is_true(craftButton(w):IsEnabled())
        w.trade = nil; w:fire("TRADE_SKILL_CLOSE"); w:runTimers()
        assert.is_false(craftButton(w):IsEnabled())
      end)

      it("says so when the game blocks crafting from the addon", function()
        local w = ordered(2)
        w.bags[BOLT] = 6; w.bags[THREAD] = 4; w:fire("BAG_UPDATE_DELAYED"); w:runTimers()
        w.ns.App:CraftWorkOrder(w.ns.App:WorkOrderCraft(w.ns.App.global.store.plans[1] and { 1 }).step, 2)
        w:runTimers()
        assert.is_true(has(w.chat[#w.chat], "blocked"), w.chat[#w.chat])
      end)
    end)

    it("View Chain shows that work order on the Chain tab: recipe, quantity and choices", function()
      local w = chainWorld()
      local box = w.env.CheapestCraftingQuantity
      box:SetText("3"); box.__scripts.OnTextChanged(box, true); w:runTimers()
      choiceCell(w, "4314/2997", "buy"):Click(); w:runTimers()
      addToTasks(w)
      w:selectRecipe(2964)                                   -- look at something else
      w:closeProfession()
      w:slashCmd("cc")
      Mock.findButton(frame(w), "View Chain"):Click(); w:runTimers()
      assert.is_true(frame(w):IsShown()); assert.equal(1, w.ns.Window.tab)
      assert.is_true(has(frameText(w), "Double-stitched Woolen Shoulders"))
      assert.equal("3", box:GetText())
      assert.equal("buy", w.ns.CraftChain.state.choices["4314/2997"])
      assert.is_true(choiceCell(w, "4314/2997", "buy").ccSelected)
    end)

    it("adding again combines into one list, totalled under Work Orders, and un-ticks what now needs more", function()
      local w = chainWorld()
      addToTasks(w)
      w.ns.App.global.overrides["buy:Main Smith:" .. WOOL] = true
      addToTasks(w)
      w:slashCmd("cc")
      local t = frameText(w)
      assert.is_true(has(t, "2 Double-stitched Woolen Shoulders"), t)
      assert.is_false(has(t, "1 Double-stitched Woolen Shoulders"), t)
      assert.is_true(has(t, "Craft 2 Double-stitched Woolen Shoulders"), t)
      assert.is_true(has(t, "Obtain 18 Wool Cloth"), t)
      assert.is_nil(w.ns.App.global.overrides["buy:Main Smith:" .. WOOL])
      Mock.findButton(frame(w), "Remove"):Click(); w:runTimers()
      assert.is_nil(next(w.ns.App.global.store.plans))
    end)

    it("Obtain lines state the total; the columns say where the items are", function()
      local w = chainWorld()
      addToTasks(w)
      w.bags[WOOL] = 4; w:fire("BAG_UPDATE_DELAYED"); w:runTimers()
      w:slashCmd("cc")
      local t = frameText(w)
      assert.is_true(has(t, "Obtain 9 Wool Cloth"), t); assert.is_false(has(t, "4/9"), t)
      local cells = w.ns.TaskListView.cells["buy:Main Smith:" .. WOOL]
      assert.same({ "0", "0", "4", "9" }, { cells.alts:GetText(), cells.bank:GetText(), cells.onHand:GetText(),
                                            cells.required:GetText() })
    end)

    it("the Alts cell adds up other characters' bags and bank, listed on hover", function()
      local w = chainWorld()
      addToTasks(w)
      local chars = w.ns.App.global.chars
      chars["Alt-R"] = { counts = { [WOOL] = 2 }, bank = { [WOOL] = 3 } }   -- as saved by that alt
      w.ns.App:Refresh()
      w:slashCmd("cc")
      local cell = w.ns.TaskListView.cells["buy:Main Smith:" .. WOOL].alts
      assert.equal("5", cell:GetText())
      assert.equal("Alt-R: 2 bags, 3 bank", cell.tip)
    end)

    it("a met Obtain line stays ticked when its items leave the bags", function()
      local w = chainWorld()
      addToTasks(w)
      w.bags[WOOL] = 9; w:fire("BAG_UPDATE_DELAYED"); w:runTimers()
      w.bags[WOOL] = 0; w:fire("BAG_UPDATE_DELAYED"); w:runTimers()
      local s = w.ns.App:Compute()
      assert.is_true(w.ns.Tasks.isDone(s.byId["buy:Main Smith:" .. WOOL], s.obs, {}, s.latched))
    end)

    it("warns under the work order when the bags no longer hold what the remaining crafts need", function()
      local w = chainWorld()
      local box = w.env.CheapestCraftingQuantity
      box:SetText("3"); box.__scripts.OnTextChanged(box, true); w:runTimers()
      choiceCell(w, "4314/2997", "buy"):Click(); w:runTimers()   -- bolts bought: the last craft is next
      addToTasks(w)
      local s = w.ns.App:Compute()
      local craft
      for _, st in ipairs(s.steps) do if st.kind == "craft" and st.itemID == SHOULDERS then craft = st end end
      for itemID in pairs(craft.inputs) do w.bags[itemID] = 50 end
      w:fire("BAG_UPDATE_DELAYED"); w:runTimers()
      w:slashCmd("cc")
      assert.is_false(has(frameText(w), "short "), frameText(w))
      w.bags[BOLT] = 0; w:fire("BAG_UPDATE_DELAYED"); w:runTimers()
      local t = frameText(w)
      assert.is_true(has(t, "short " .. (3 * craft.inputs[BOLT]) .. " Bolt of Woolen Cloth for the last 3"), t)
    end)

    it("a manual tick sticks", function()
      local w = chainWorld()
      addToTasks(w)
      w:slashCmd("cc")
      local boxes = Mock.findAll(frame(w), function(o) return o.__kind == "CheckButton" end)
      assert.is_true(#boxes >= 4)
      boxes[1]:Click(); w:runTimers()
      local n = 0
      for _ in pairs(w.ns.App.global.overrides) do n = n + 1 end
      assert.equal(1, n)
    end)

    it("keeps its steps and ticks when items are made, recipes change or another character logs in", function()
      local w = chainWorld()
      addToTasks(w)
      local before = #w.ns.App:Compute().steps
      w.bags[BOLT] = 3; w:fire("BAG_UPDATE_DELAYED"); w:runTimers()   -- bolts crafted for the plan
      w:selectRecipe(2964)
      local s = w.ns.App:Compute()
      assert.equal(before, #s.steps)
      assert.is_table(s.byId["craft:Main Smith:2964"])
      w.ns.App.global.overrides["buy:Main Smith:" .. WOOL] = true
      local alt = newWorld{ surname = "Alt" }
      alt.env.CheapestCraftingDB = w.env.CheapestCraftingDB
      alt:login()
      local s2 = alt.ns.App:Compute()
      assert.equal(before, #s2.steps)
      assert.is_true(alt.ns.Tasks.isDone(s2.byId["buy:Main Smith:" .. WOOL], s2.obs, alt.ns.App.global.overrides))
    end)

    it("counts only the bags, and says what is in the bank", function()
      local w = chainWorld()
      addToTasks(w)
      w.bank[WOOL] = 9; w:fire("BAG_UPDATE_DELAYED"); w:runTimers()
      w:slashCmd("cc")
      local s = w.ns.App:Compute()
      assert.is_false(w.ns.Tasks.isDone(s.byId["buy:Main Smith:" .. WOOL], s.obs, {}))
      assert.equal("9", w.ns.TaskListView.cells["buy:Main Smith:" .. WOOL].bank:GetText())
      assert.is_true(has(frameText(w), "Obtain 9 Wool Cloth"), frameText(w))
      w.bank[WOOL] = 0; w.bags[WOOL] = 9; w:fire("BAG_UPDATE_DELAYED"); w:runTimers()
      s = w.ns.App:Compute()
      assert.is_true(w.ns.Tasks.isDone(s.byId["buy:Main Smith:" .. WOOL], s.obs, {}))
    end)

    it("removes a plan and all its steps once the final item is made", function()
      local w = chainWorld()
      addToTasks(w)
      w:fire("UNIT_SPELLCAST_SUCCEEDED", "player", "guid", 3848); w:runTimers()
      assert.is_nil(next(w.ns.App.global.store.plans))
      assert.equal(0, #w.ns.App:Compute().steps)
      local said = false
      for _, line in ipairs(w.chat) do if has(line, "Finished 1 Double-stitched Woolen Shoulders") then said = true end end
      assert.is_true(said)
    end)

    it("at a mailbox, Mail sends a mail step's items from the bags", function()
      local w = chainWorld()
      local g = w.ns.App.global
      w.ns.DB.ensureChar(g, "Main Alt")
      g.known[2964] = { ["Main Alt"] = true }          -- only the alt makes the bolts
      addToTasks(w)
      local id = "mail:Main Smith>Main Alt:" .. WOOL
      assert.is_table(w.ns.App:Compute().byId[id])
      w:slashCmd("cc")
      w:fire("MAIL_SHOW"); w:runTimers()
      assert.is_nil(Mock.findAll(frame(w), function(o) return o.ccMailStep == id end)[1])  -- nothing in the bags
      w.bags[WOOL] = 25; w:fire("BAG_UPDATE_DELAYED"); w:runTimers()
      local b = Mock.findAll(frame(w), function(o) return o.ccMailStep == id end)[1]
      assert.is_table(b)
      b:Click(); w:runTimers()
      assert.equal("Main Alt", w.mail.sentTo)
      local n = 0
      for _, a in pairs(w.mail.send) do n = n + a.count end
      assert.equal(9, n)
      w:fire("MAIL_SEND_SUCCESS"); w:runTimers()
      assert.equal(9, g.obs.sent["Main Smith"]["Main Alt"][WOOL])
      w:fire("MAIL_CLOSED"); w:runTimers()
      assert.is_nil(Mock.findAll(frame(w), function(o) return o.ccMailStep ~= nil end)[1])
    end)
  end)

  describe("character key", function()
    it("uses the full First Last name on WoW: Forever, whatever the realm says", function()
      local w = newWorld{ realm = "", displayRealm = "Realm 6927" }:login()
      assert.equal("Main Smith", w.ns.App.charKey)
    end)

    it("repairs data saved as Name-, Name-Realm or Name", function()
      local w = newWorld{ realm = "" }
      w.env.CheapestCraftingDB = { global = { chars = { ["Main-"] = { professions = { Tailoring = { skill = 5 } },
                                                                       counts = {} },
                                                        ["Main-RPPvP"] = { professions = {}, counts = {} } },
                                              known = { [2964] = { ["Main-"] = true } } } }
      w:login()
      local g = w.ns.App.global
      assert.is_nil(g.chars["Main-"]); assert.is_nil(g.chars["Main-RPPvP"])
      assert.is_table(g.chars["Main Smith"].professions.Tailoring)
      assert.is_true(g.known[2964]["Main Smith"])
    end)

    it("realm clients: falls back to the display realm and never builds Name-", function()
      local w = newWorld{ regional = false, realm = "", displayRealm = "Some Realm" }:login()
      assert.equal("Main-SomeRealm", w.ns.App.charKey)
      local w2 = newWorld{ regional = false, realm = "R" }
      w2.env.CheapestCraftingDB = { global = { chars = { ["Main-"] = { professions = {}, counts = {} },
                                                         ["Main-Other"] = { professions = {}, counts = {} } } } }
      w2:login()
      local g = w2.ns.App.global
      assert.is_nil(g.chars["Main-"]); assert.is_table(g.chars["Main-R"]); assert.is_table(g.chars["Main-Other"])
    end)

    it("Options lists characters by their full name and asks for First Last crafters", function()
      local w = newWorld():login()
      local t = w.options.CheapestCrafting()
      assert.equal("Characters: Main Smith", t.args.professions.args.Tailoring.desc)
      local found = false
      local function walk(n) for _, v in pairs(n.args or {}) do
        if type(v.name) == "string" and v.name:find("First Last", 1, true) then found = true end; walk(v) end end
      walk(t)
      assert.is_true(found)
    end)
  end)

  describe("capture", function()
    it("records Mining and ticks it in Options", function()
      local w = newWorld{ professionList = { { "Mining", 100 } } }:login()
      assert.is_true(w.ns.App.global.includedProfessions.Mining)
    end)

    it("records sent mail to an owned character typed in lower case", function()
      local w = newWorld():login()
      w.ns.DB.ensureChar(w.ns.App.global, "Alt Smith")
      w.mail.send = { { itemID = WOOL, count = 20 } }
      w.env.SendMail("alt", "", "")
      w:fire("MAIL_SEND_SUCCESS")
      assert.equal(20, w.ns.App.global.obs.sent["Main Smith"]["Alt Smith"][WOOL])
    end)
  end)

  describe("options and changelog", function()
    it("/cc options opens the game's settings", function()
      local w = newWorld():login()
      w:slashCmd("cc", "options")
      assert.truthy(w.opened[#w.opened]:find("^settings:"))
      assert.is_table(w.options.CheapestCrafting())
    end)

    it("shows the changelog once per version", function()
      local w = newWorld():login()
      assert.is_true(w.env.CheapestCraftingChangelog:IsShown())
      assert.is_true(has(text(w, "CheapestCraftingChangelog"), w.ns.Changelog[1].version))
      local sv = w.env.CheapestCraftingDB
      local w2 = newWorld()
      w2.env.CheapestCraftingDB = sv
      w2:login()
      assert.is_true(w2.env.CheapestCraftingChangelog == nil or not w2.env.CheapestCraftingChangelog:IsShown())
      w2:slashCmd("cc", "changelog")
      assert.is_true(w2.env.CheapestCraftingChangelog:IsShown())
    end)
  end)
end)
