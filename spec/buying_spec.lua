local H = require("spec.helper")

local ns = H.load("Listings", "Buying")
local B = ns.Buying

local function scrape(at, listings) return { scannedAt = at, listings = listings } end

describe("Buying", function()
  it("within the guard", function()
    assert.is_true((B.within(105, 100, 5)))
    assert.same({ false, 6 }, { B.within(106, 100, 5) })
    assert.is_true((B.within(500, nil, 5)))
    assert.is_true((B.within(0, 0, 5)))
    assert.same({ false, 24 }, { B.within(260, 210, 5) })
  end)

  it("caps the quantity at what is listed", function()
    local s = scrape(0, { { unitPrice = 10, quantity = 30 }, { unitPrice = 20, quantity = 5 } })
    local r = B.scraped(s, 50, 0, 3600)
    assert.equal(35, r.qty); assert.equal(400, r.cost); assert.equal(35, r.listed)
    assert.equal(320, B.scraped(s, 31, 0, 3600).cost)
  end)

  it("fresh only within maxAge", function()
    local s = scrape(100, { { unitPrice = 10, quantity = 30 } })
    assert.is_true(B.scraped(s, 1, 3700, 3600).fresh)
    assert.is_false(B.scraped(s, 1, 3701, 3600).fresh)
  end)

  it("no scrape gives nil cost and 0 listed", function()
    local r = B.scraped(nil, 5, 0, 3600)
    assert.is_nil(r.cost); assert.equal(0, r.listed); assert.equal(0, r.qty); assert.is_false(r.fresh)
  end)

  local list = {
    ah = { { itemID = 1, toBuy = 0 }, { itemID = 2, toBuy = 5 }, { itemID = 3, toBuy = 2 } },
    vendor = { { itemID = 4, toBuy = 3 }, { itemID = 5, toBuy = 1 } },
  }

  it("nextAH skips done and skipped rows", function()
    assert.equal(2, B.nextAH(list, {}).itemID)
    assert.equal(3, B.nextAH(list, { [2] = true }).itemID)
    assert.is_nil(B.nextAH(list, { [2] = true, [3] = true }))
  end)

  it("nextVendor prefers vendor rows, needs the merchant to sell it", function()
    assert.equal(5, B.nextVendor(list, { [5] = 1, [3] = 2 }, {}).itemID)
    assert.equal(3, B.nextVendor(list, { [5] = 1, [3] = 2 }, { [5] = true }).itemID)
    assert.is_nil(B.nextVendor(list, { [1] = 1 }, {}))
    assert.is_nil(B.nextVendor(list, nil, {}))
  end)
end)
