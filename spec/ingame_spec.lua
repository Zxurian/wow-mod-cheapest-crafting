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
    tsm = { [WOOL] = 50, [BOLT] = 400, [THREAD] = 100, [SHOULDERS] = 3000 },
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

    it("left: tasks, right: shopping list, shift: options", function()
      local w = newWorld():login()
      local b = w.env.CheapestCraftingMinimapButton
      b:Click("LeftButton"); w:runTimers()
      assert.is_true(w.env.CheapestCraftingTaskList:IsShown())
      b:Click("RightButton"); w:runTimers()
      assert.is_true(w.env.CheapestCraftingShoppingList:IsShown())
      w.shift = true
      b:Click("LeftButton"); w:runTimers()
      assert.truthy(w.opened[#w.opened]:find("^settings:"))
    end)
  end)

  describe("Craft Chain", function()
    it("opens beside the profession window for the selected recipe", function()
      local w = chainWorld()
      local f = w.env.CheapestCraftingChain
      assert.is_true(f:IsShown())
      local _, rel = f:GetPoint(1)
      assert.equal(w.env.ProfessionsFrame, rel)
      local t = text(w, "CheapestCraftingChain")
      for _, s in ipairs({ "Double-stitched Woolen Shoulders", "Bolt of Woolen Cloth", "Wool Cloth", "Fine Thread",
                           "Item", "Buy", "Craft", "Full chain cost", "Profit", "after 5% AH cut",
                           "Raw materials" }) do
        assert.is_true(has(t, s), "missing " .. s)
      end
      w:closeProfession()
      assert.is_false(f:IsShown())
    end)

    it("shows item icons in the tree and the raw materials", function()
      local w = chainWorld()
      local icons = Mock.findAll(w.env.CheapestCraftingChain, function(o) return o.__texture == 134400 + WOOL end)
      assert.is_true(#icons >= 2, "wool icons: " .. #icons)
    end)

    it("expands and collapses with arrow buttons", function()
      local w = chainWorld()
      local arrows = Mock.findAll(w.env.CheapestCraftingChain, function(o) return o.ccPath == "4314/2997" end)
      assert.equal(1, #arrows)
      assert.is_true((arrows[1].art.__atlas or arrows[1].art.__texture) ~= nil)
      assert.is_nil(arrows[1].__text)
      local function woolIcons()
        return #Mock.findAll(w.env.CheapestCraftingChain, function(o) return o.__texture == 134400 + WOOL end)
      end
      assert.equal(2, woolIcons())  -- tree row + raw materials
      arrows[1]:Click(); w:runTimers()
      assert.equal(1, woolIcons())  -- raw materials only
    end)

    it("updates as the quantity is typed, and with the arrows", function()
      local w = chainWorld()
      local box = w.env.CheapestCraftingChainQuantity
      box:SetText("3")
      box.__scripts.OnTextChanged(box, true)
      w:runTimers()
      assert.equal(3, w.ns.CraftChain.state.quantity)
      assert.is_true(has(text(w, "CheapestCraftingChain"), "27"))  -- 27 wool cloth
      w.env.CheapestCraftingChainQuantityUp:Click(); w:runTimers()
      assert.equal(4, w.ns.CraftChain.state.quantity); assert.equal("4", box:GetText())
      w.env.CheapestCraftingChainQuantityDown:Click(); w:runTimers()
      w.env.CheapestCraftingChainQuantityDown:Click(); w:runTimers()
      assert.equal(2, w.ns.CraftChain.state.quantity)
      box:SetText(""); box.__scripts.OnTextChanged(box, true); w:runTimers()
      assert.equal(1, w.ns.CraftChain.state.quantity)
    end)

    it("uses a placeholder for uncached items, then the name when it arrives", function()
      local w = newWorld{ items = { [SHOULDERS] = { name = "Double-stitched Woolen Shoulders" },
                                    [BOLT] = { name = "Bolt of Woolen Cloth" }, [WOOL] = { name = "Wool Cloth" } } }
      w:login(); w:openProfession(tailoring()); w:selectRecipe(3848)
      assert.is_true(has(text(w, "CheapestCraftingChain"), "Item #2321"))
      w.items[THREAD] = { name = "Fine Thread" }
      w:fire("GET_ITEM_INFO_RECEIVED", THREAD, true); w:runTimers()
      assert.is_true(has(text(w, "CheapestCraftingChain"), "Fine Thread"))
    end)

    it("toggles a line between buy and craft", function()
      local w = chainWorld()
      local b = Mock.findAll(w.env.CheapestCraftingChain, function(o) return o.ccChoicePath == "4314/2997" end)[1]
      assert.equal("Craft", b:GetText())
      b:Click(); w:runTimers()
      assert.equal("buy", w.ns.CraftChain.state.choices["4314/2997"])
      b = Mock.findAll(w.env.CheapestCraftingChain, function(o) return o.ccChoicePath == "4314/2997" end)[1]
      assert.equal("Buy", b:GetText())
    end)

    it("adds the chain to the shopping list, which then lists its items", function()
      local w = chainWorld()
      local box = w.env.CheapestCraftingChainQuantity
      box:SetText("3"); box.__scripts.OnTextChanged(box, true); w:runTimers()
      Mock.findButton(w.env.CheapestCraftingChain, "Add to Shopping List"):Click(); w:runTimers()
      assert.is_true(has(w.chat[#w.chat], "Added 3"))
      w:slashCmd("cc", "list")
      local t = text(w, "CheapestCraftingShoppingList")
      for _, s in ipairs({ "Estimated Prices", "Auction House", "Wool Cloth", "Fine Thread", "27", "AH total" }) do
        assert.is_true(has(t, s), "missing " .. s .. " in:\n" .. t)
      end
    end)

    it("has a Task List tab", function()
      local w = chainWorld()
      Mock.findButton(w.env.CheapestCraftingChain, "Add to Shopping List"):Click(); w:runTimers()
      w.env.CheapestCraftingChainTab2:Click(); w:runTimers()
      assert.is_true(has(text(w, "CheapestCraftingChain"), "Craft 1"))
      w.env.CheapestCraftingChainTab1:Click(); w:runTimers()
      assert.is_true(has(text(w, "CheapestCraftingChain"), "Full chain cost"))
    end)
  end)

  describe("Shopping List", function()
    it("says when it is empty", function()
      local w = newWorld():login()
      w:slashCmd("cc", "list")
      assert.is_true(has(text(w, "CheapestCraftingShoppingList"), "Nothing to buy"))
    end)

    it("shows learned vendors in the Vendor section", function()
      local w = chainWorld()
      w.merchant = { name = "Vendor Bob", faction = "Alliance", items = {
        { itemID = THREAD, info = { name = "Fine Thread", price = 100, stackCount = 1, numAvailable = -1,
                                    hasExtendedCost = false, isPurchasable = true } } } }
      w:fire("MERCHANT_SHOW"); w:runTimers()
      assert.is_table(w.ns.App.global.vendors[THREAD]["Vendor Bob"])
      Mock.findButton(w.env.CheapestCraftingChain, "Add to Shopping List"):Click(); w:runTimers()
      w:slashCmd("cc", "list")
      local t = text(w, "CheapestCraftingShoppingList")
      assert.is_true(has(t, "Vendor Bob"), t); assert.is_true(has(t, "Stormwind City"))
    end)
  end)

  describe("Task List", function()
    it("lists steps and plans, and removing the plan empties it", function()
      local w = chainWorld()
      Mock.findButton(w.env.CheapestCraftingChain, "Add to Shopping List"):Click(); w:runTimers()
      w:slashCmd("cc")
      local t = text(w, "CheapestCraftingTaskList")
      assert.is_true(has(t, "Craft 1× Double-stitched Woolen Shoulders on Main Smith"), t)
      assert.is_true(has(t, "Buy 9 Wool Cloth"), t)
      Mock.findButton(w.env.CheapestCraftingTaskList, "Remove"):Click(); w:runTimers()
      assert.is_true(has(text(w, "CheapestCraftingTaskList"), "No tasks"))
    end)

    it("a manual tick sticks", function()
      local w = chainWorld()
      Mock.findButton(w.env.CheapestCraftingChain, "Add to Shopping List"):Click(); w:runTimers()
      w:slashCmd("cc")
      local boxes = Mock.findAll(w.env.CheapestCraftingTaskList, function(o) return o.__kind == "CheckButton" end)
      assert.is_true(#boxes >= 4)
      boxes[1]:Click(); w:runTimers()
      local n = 0
      for _ in pairs(w.ns.App.global.overrides) do n = n + 1 end
      assert.equal(1, n)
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
