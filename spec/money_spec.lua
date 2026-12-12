local H = require("spec.helper")

describe("Money", function()
  local ns = H.load("Money")

  it("formats copper", function()
    assert.equal("1g 23s 45c", ns.Money.format(12345)); assert.equal("45c", ns.Money.format(45))
    assert.equal("1g", ns.Money.format(10000)); assert.equal("1g 5c", ns.Money.format(10005))
    assert.equal("0c", ns.Money.format(0)); assert.equal("no price", ns.Money.format(nil))
  end)

  it("formats a loss with a minus sign", function()
    assert.equal("-1g 5c", ns.Money.format(-10005)); assert.equal("-45c", ns.Money.format(-45))
  end)

  it("rounds fractional copper down", function()
    assert.equal("5c", ns.Money.format(5.6))
  end)
end)


describe("Money colours", function()
  local ns = H.load("Money")

  it("colours each unit letter gold, silver and copper", function()
    local C = ns.Money.COLORS
    assert.equal("1" .. C.g .. "g|r 2" .. C.s .. "s|r 3" .. C.c .. "c|r", ns.Money.format(10203, C))
  end)

  it("keeps the digits in their own colour", function()
    local C = ns.Money.COLORS
    assert.equal("|cff00ff005|r" .. C.c .. "c|r", ns.Money.format(5, C, "|cff00ff00"))
    assert.equal("|cff00ff00-|r|cff00ff005|r" .. C.c .. "c|r", ns.Money.format(-5, C, "|cff00ff00"))
  end)
end)
