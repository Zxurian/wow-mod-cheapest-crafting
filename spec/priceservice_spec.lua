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
    it("returns the adapter price when the adapter has one", function()
      local p = ps{ vendor = {}, scrapes = { [1] = { scannedAt = 0, listings = {{unitPrice=10,quantity=1}} } },
                    adapter = function(id) return 77 end }
      local price, source = p:ahUnit(1)
      assert.equal(77, price); assert.equal("adapter", source)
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
      w.vendor[2589] = { unitPrice = 10, vendor = "V", zone = "Z" }
      assert.same({10, "vendor"}, {w.ps:buyUnit(2589)})
    end)
    it("cheaper AH beats vendor", function()
      w.vendor[2589] = { unitPrice = 11, vendor = "V", zone = "Z" }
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
end)
