local H = require("spec.helper")
local F = require("spec.fixtures")

describe("PriceService", function()
  local ns
  before_each(function() ns = H.load("Listings", "PriceService") end)

  local function ps(opts)
    opts.now = opts.now or function() return 100 end
    return ns.PriceService.new(opts)
  end

  describe("ahUnit", function()
    it("returns the adapter price when the adapter has one and the scrape is old", function()
      local p = ps{ vendor = {}, scrapes = { [1] = { scannedAt = 0, listings = {{unitPrice=10,quantity=1}} } },
                    adapter = function(id) return 77 end, now = function() return 3601 end }
      local price, source = p:ahUnit(1)
      assert.equal(77, price); assert.equal("adapter", source)
    end)

    it("a fresh scrape with nothing listed beats the adapter: no AH price", function()
      local p = ps{ vendor = {}, scrapes = { [1] = { scannedAt = 0, listings = {} } },
                    adapter = function() return 77 end, now = function() return 100 end }
      assert.is_nil((p:ahUnit(1))); assert.is_nil(p:ahCost(1, 5))
    end)

    it("a scrape older than 15 minutes no longer beats the adapter", function()
      local p = ps{ vendor = {}, scrapes = { [1] = { scannedAt = 0, listings = {{unitPrice=10,quantity=3}} } },
                    adapter = function() return 77 end, now = function() return 901 end }
      assert.same({77, "adapter"}, {p:ahUnit(1)})
    end)

    it("exact only from a scrape within 15 minutes that covers the quantity", function()
      local now = 900
      local p = ps{ vendor = {}, scrapes = { [1] = { scannedAt = 0, listings = {{unitPrice=10,quantity=3},
                                                                                {unitPrice=20,quantity=5}} } },
                    now = function() return now end }
      assert.is_true(p:exactAH(1, 8)); assert.is_false(p:exactAH(1, 9)); assert.is_false(p:exactAH(2, 1))
      now = 901
      assert.is_false(p:exactAH(1, 8))
    end)

    it("approxBuy: AH buy prices that aren't exact", function()
      local p = ps{ vendor = { [3] = { price = 1, lot = 1 } },
                    scrapes = { [1] = { scannedAt = 0, listings = {{unitPrice=10,quantity=3}} } },
                    adapter = function() return 50 end, now = function() return 100 end }
      assert.is_false(p:approxBuy(1, 3))   -- exact scrape
      assert.is_true(p:approxBuy(1, 4))    -- more than is listed
      assert.is_true(p:approxBuy(2, 1))    -- the adapter's estimate
      assert.is_false(p:approxBuy(3, 1))   -- vendor
    end)

    it("a fresh scrape beats the adapter", function()
      local p = ps{ vendor = {}, scrapes = { [1] = { scannedAt = 0, listings = {{unitPrice=10,quantity=3},
                                                                                {unitPrice=20,quantity=5}} } },
                    adapter = function(id) return 77 end, now = function() return 900 end }
      assert.same({10, "scrape", 900}, {p:ahUnit(1)})
      assert.equal(70, p:ahCost(1, 5))
    end)

    it("falls back to the lowest scraped listing with its age", function()
      local p = ps{ vendor = {}, adapter = function() return nil end,
                    scrapes = { [1] = { scannedAt = 40, listings = {
                      {unitPrice=30,quantity=1},{unitPrice=10,quantity=1},{unitPrice=20,quantity=1} } } } }
      assert.same({10, "scrape", 60}, {p:ahUnit(1)})
    end)

    it("returns nil when there is neither adapter price nor scrape", function()
      local p = ps{ vendor = {}, scrapes = {} }
      assert.is_nil((p:ahUnit(1)))
    end)
  end)

  describe("buyUnit (fixture world)", function()
    local w
    before_each(function() w = F.world() end)

    it("vendor-only item comes from the vendor", function()
      assert.same({10, "vendor"}, {w.ps:buyUnit(2320)})
    end)
    it("AH-only item comes from the AH", function()
      assert.same({10, "ah"}, {w.ps:buyUnit(2589)})
    end)
    it("vendor wins a tie", function()
      w.vendor[2589] = { price = 10, lot = 1, vendor = "V", zone = "Z" }
      assert.same({10, "vendor"}, {w.ps:buyUnit(2589)})
    end)
    it("cheaper AH beats vendor", function()
      w.vendor[2589] = { price = 11, lot = 1, vendor = "V", zone = "Z" }
      assert.same({10, "ah"}, {w.ps:buyUnit(2589)})
    end)
    it("unknown item gives nil, nil", function()
      local price, where = w.ps:buyUnit(123456)
      assert.is_nil(price); assert.is_nil(where)
    end)
  end)

  it("vendorUnit and scrape return the stored records", function()
    local w = F.world()
    local price, rec = w.ps:vendorUnit(2320)
    assert.equal(10, price); assert.equal("Tailoring Supplies", rec.vendor)
    assert.equal(w.scrapes[2589], w.ps:scrape(2589))
    assert.is_nil(w.ps:scrape(2320))
  end)

  describe("buyCost (review fix: bulk buys walk the listings)", function()
    it("walks scraped listings cheapest-first and prices a shortfall at the highest listing", function()
      local p = ps{ vendor = {}, scrapes = { [1] = { scannedAt = 0, listings = {
        {unitPrice=200,quantity=5},{unitPrice=100,quantity=5} } } } }
      assert.same({1500, "ah"}, {p:buyCost(1, 10)})
      assert.same({2500, "ah"}, {p:buyCost(1, 15)})
    end)
    it("uses the adapter per-unit value when there is one", function()
      local p = ps{ vendor = {}, scrapes = {}, adapter = function() return 7 end }
      assert.same({28, "ah"}, {p:buyCost(1, 4)})
    end)
    it("compares the vendor total against the AH total; tie to vendor", function()
      local p = ps{ vendor = { [1] = { price = 150, lot = 1 } }, scrapes = { [1] = { scannedAt = 0, listings = {
        {unitPrice=100,quantity=1},{unitPrice=300,quantity=10} } } } }
      assert.same({100, "ah"}, {p:buyCost(1, 1)})
      assert.same({300, "vendor"}, {p:buyCost(1, 2)})
    end)
    it("has no price for a scrape with no listings and nothing else", function()
      local p = ps{ vendor = {}, scrapes = { [1] = { scannedAt = 0, listings = {} } } }
      local c, where = p:buyCost(1, 3)
      assert.is_nil(c); assert.is_nil(where)
    end)
  end)

  describe("vendor lots", function()
    it("charges whole lots", function()
      local p = ps{ vendor = { [159] = { price = 25, lot = 5 } }, scrapes = {} }
      assert.equal(25, (p:vendorCost(159, 1)))
      assert.equal(50, (p:vendorCost(159, 6)))
      assert.equal(25, (p:vendorCost(159, 5)))
      assert.equal(5, (p:vendorUnit(159)))
      assert.is_nil((p:vendorCost(1, 3)))
    end)

    it("buyCost compares lot totals", function()
      local p = ps{ vendor = { [159] = { price = 25, lot = 5 } },
                    scrapes = { [159] = { scannedAt = 0, listings = { { unitPrice = 6, quantity = 100 } } } } }
      assert.same({25, "vendor"}, {p:buyCost(159, 5)})
      assert.same({6, "ah"}, {p:buyCost(159, 1)})
    end)
  end)
end)
