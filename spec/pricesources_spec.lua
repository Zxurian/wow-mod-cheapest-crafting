local H = require("spec.helper")

describe("PriceSources", function()
  local ns, calls
  before_each(function() ns = H.load("PriceSources"); calls = {} end)

  local function tsmEnv(value)
    return { TSM_API = { GetCustomPriceValue = function(str, item)
      calls[#calls + 1] = { str, item }
      if type(value) == "function" then return value() end
      return value
    end } }
  end

  local function auctionatorEnv()
    return { Auctionator = { API = { v1 = { GetAuctionPriceByItemID = function(caller, id)
      calls[#calls + 1] = { caller, id }; return 55 end } } } }
  end

  local function auctioneerEnv()
    return { AucAdvanced = { API = { GetMarketValue = function(link)
      calls[#calls + 1] = { link }; return 66.9 end } } }
  end

  it("detects available sources in order, then Builtin", function()
    assert.same({ "TSM", "Builtin" }, ns.PriceSources.detect(tsmEnv(1)))
    assert.same({ "Builtin" }, ns.PriceSources.detect({}))
    assert.same({ "Builtin" }, ns.PriceSources.detect({ TSM_API = {} }))
    local env = tsmEnv(1)
    env.Auctionator = auctionatorEnv().Auctionator
    env.AucAdvanced = auctioneerEnv().AucAdvanced
    assert.same({ "TSM", "Auctionator", "Auctioneer", "Builtin" }, ns.PriceSources.detect(env))
  end)

  it("resolves auto and unavailable settings to the first detected", function()
    assert.equal("TSM", ns.PriceSources.resolve("auto", tsmEnv(1)))
    assert.equal("TSM", ns.PriceSources.resolve("Auctionator", tsmEnv(1)))
    assert.equal("Builtin", ns.PriceSources.resolve("auto", {}))
    assert.equal("Builtin", ns.PriceSources.resolve("Builtin", tsmEnv(1)))
    assert.equal("Auctionator", ns.PriceSources.resolve("Auctionator", auctionatorEnv()))
  end)

  it("TSM adapter asks for dbmarket and floors", function()
    local fn = ns.PriceSources.adapter("TSM", tsmEnv(33.7))
    assert.equal(33, fn(2589))
    assert.same({ { "dbmarket", "i:2589" } }, calls)
  end)

  it("Auctionator and Auctioneer adapters", function()
    assert.equal(55, ns.PriceSources.adapter("Auctionator", auctionatorEnv())(2589))
    assert.same({ "CheapestCrafting", 2589 }, calls[1])
    assert.equal(66, ns.PriceSources.adapter("Auctioneer", auctioneerEnv())(2589))
    assert.same({ "item:2589" }, calls[2])
  end)

  it("an erroring or non-number source gives nil", function()
    assert.is_nil(ns.PriceSources.adapter("TSM", tsmEnv(function() error("boom") end))(1))
    assert.is_nil(ns.PriceSources.adapter("TSM", tsmEnv("12"))(1))
    assert.is_nil(ns.PriceSources.adapter("TSM", tsmEnv(nil))(1))
  end)

  it("Builtin has no adapter", function()
    assert.is_nil(ns.PriceSources.adapter("Builtin", tsmEnv(1)))
  end)
end)
