local H = require("spec.helper")

describe("Listings.costFor", function()
  local ns
  before_each(function() ns = H.load("Listings") end)

  it("walks cheapest first (spec example)", function()
    local L = {{unitPrice=200,quantity=20},{unitPrice=100,quantity=10}}
    assert.same({5000, 30}, {ns.Listings.costFor(L, 30)})
  end)

  it("takes a partial listing", function()
    assert.same({1200, 12}, {ns.Listings.costFor({{unitPrice=100,quantity=10},{unitPrice=100,quantity=5}}, 12)})
  end)

  it("reports shortfall", function()
    assert.same({1000, 10}, {ns.Listings.costFor({{unitPrice=100,quantity=10}}, 30)})
  end)

  it("does not reorder caller's table", function()
    local first = {unitPrice=200,quantity=20}
    local L = {first,{unitPrice=100,quantity=10}}
    ns.Listings.costFor(L, 30)
    assert.equal(first, L[1])
    assert.equal(2, #L)
    assert.equal(20, first.quantity)
  end)

  it("returns 0, 0 for qty <= 0", function()
    assert.same({0, 0}, {ns.Listings.costFor({{unitPrice=100,quantity=10}}, 0)})
    assert.same({0, 0}, {ns.Listings.costFor({{unitPrice=100,quantity=10}}, -5)})
  end)
end)
