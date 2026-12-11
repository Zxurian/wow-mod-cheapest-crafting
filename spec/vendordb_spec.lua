local H = require("spec.helper")

describe("VendorDB", function()
  local ns
  before_each(function() ns = H.load("VendorDB") end)

  local function rec(vendor, price, lot, faction)
    return { price = price, lot = lot or 1, vendor = vendor, zone = "Z", faction = faction, seenAt = 0 }
  end

  it("record replaces the same vendor's record and keeps other vendors", function()
    local v = {}
    ns.VendorDB.record(v, 159, rec("A", 25, 5))
    ns.VendorDB.record(v, 159, rec("B", 30, 5))
    ns.VendorDB.record(v, 159, rec("A", 20, 5))
    assert.equal(20, v[159].A.price); assert.equal(30, v[159].B.price)
  end)

  it("flatten honours faction", function()
    local v = {}
    ns.VendorDB.record(v, 1, rec("H", 10, 1, "Horde"))
    ns.VendorDB.record(v, 1, rec("A", 5, 1, "Alliance"))
    assert.equal(10, ns.VendorDB.flatten(v, "Horde")[1].price)
    assert.equal(5, ns.VendorDB.flatten(v, "Alliance")[1].price)
  end)

  it("flatten lets Neutral (and unknown) vendors serve any faction", function()
    local v = {}
    ns.VendorDB.record(v, 1, rec("H", 10, 1, "Horde"))
    ns.VendorDB.record(v, 1, rec("N", 8, 1, "Neutral"))
    assert.equal("N", ns.VendorDB.flatten(v, "Horde")[1].vendor)
    local w = {}
    ns.VendorDB.record(w, 2, rec("U", 8, 1, nil))
    assert.equal("U", ns.VendorDB.flatten(w, "Horde")[2].vendor)
  end)

  it("flatten compares price per unit", function()
    local v = {}
    ns.VendorDB.record(v, 1, rec("Single", 6, 1, "Alliance"))
    ns.VendorDB.record(v, 1, rec("Lot", 25, 5, "Alliance"))
    assert.equal("Lot", ns.VendorDB.flatten(v, "Alliance")[1].vendor)
  end)

  it("flatten breaks ties by vendor name", function()
    local v = {}
    ns.VendorDB.record(v, 1, rec("Zed", 5, 1, "Alliance"))
    ns.VendorDB.record(v, 1, rec("Amy", 5, 1, "Alliance"))
    assert.equal("Amy", ns.VendorDB.flatten(v, "Alliance")[1].vendor)
  end)

  it("flatten skips items only sold to the other faction", function()
    local v = {}
    ns.VendorDB.record(v, 1, rec("A", 5, 1, "Alliance"))
    assert.is_nil(ns.VendorDB.flatten(v, "Horde")[1])
  end)
end)
