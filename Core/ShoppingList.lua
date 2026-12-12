-- Shopping list: Auction House / Vendor / Done sections, totals and the price label.
-- Pure Lua: no WoW API calls. Crafted reagents never appear: only planned.raw does.
local _, ns = ...

local ShoppingList = {}
ns.ShoppingList = ShoppingList


local function sortRows(rows)
  table.sort(rows, function(a, b) return a.itemID < b.itemID end)
end

-- planned: Planner.solveAll result (uses raw + remaining); prices: PriceService;
-- opts = { now, actualMaxAge = prices.freshFor (15 minutes) }.
-- row.approx: an AH price that isn't exact (no fresh scrape, or not enough listed);
-- list.ahApprox: any AH row is approximate.
function ShoppingList.build(planned, prices, opts)
  opts = opts or {}
  local now = opts.now or 0
  local maxAge = opts.actualMaxAge or prices.freshFor or 900
  local list = { ah = {}, vendor = {}, done = {}, vendorSubtotal = 0, ahTotal = 0, ahUnpriced = 0, ahApprox = false }
  local allActual = true

  for itemID, need in pairs(planned.raw or {}) do
    local have = (planned.remaining and planned.remaining[itemID]) or 0
    local row = { itemID = itemID, need = need, have = have, toBuy = math.max(0, need - have),
                  actual = false, short = false }
    -- Where to buy: the cheaper total for what is left to buy (vendors sell in lots).
    local where
    if row.toBuy > 0 then
      _, where = prices:buyCost(itemID, row.toBuy)
    else
      _, where = prices:buyUnit(itemID)
    end
    row.source = where or "ah"

    if row.source == "vendor" then
      local unit, rec = prices:vendorUnit(itemID)
      row.unitPrice = unit
      row.cost = prices:vendorCost(itemID, row.toBuy)
      row.vendor, row.zone, row.lot = rec.vendor, rec.zone, math.max(1, rec.lot or 1)
    else
      local scrape = prices:scrape(itemID)
      local age = scrape and scrape.scannedAt and (now - scrape.scannedAt) or nil
      if scrape and scrape.listings and age and age <= maxAge then
        local cost, filled = ns.Listings.costFor(scrape.listings, row.toBuy)
        local lowest
        for _, l in ipairs(scrape.listings) do
          if lowest == nil or l.unitPrice < lowest then lowest = l.unitPrice end
        end
        row.unitPrice, row.cost, row.actual = lowest, cost, true
        row.short = filled < row.toBuy
        row.ageSeconds = age
      else
        local ahUnit, _, ahAge = prices:ahUnit(itemID)
        row.unitPrice = ahUnit
        row.cost = prices:ahCost(itemID, row.toBuy)
        row.ageSeconds = ahAge
      end
    end

    if row.toBuy == 0 then
      list.done[#list.done + 1] = row
    elseif row.source == "vendor" then
      list.vendor[#list.vendor + 1] = row
      list.vendorSubtotal = list.vendorSubtotal + row.cost
    else
      list.ah[#list.ah + 1] = row
      row.approx = row.cost ~= nil and (not row.actual or row.short)
      if row.approx then list.ahApprox = true end
      if row.cost == nil then
        list.ahUnpriced = list.ahUnpriced + 1
      else
        list.ahTotal = list.ahTotal + row.cost
      end
      if not row.actual then allActual = false end
    end
  end

  sortRows(list.ah); sortRows(list.vendor); sortRows(list.done)
  list.label = allActual and "Actual Prices" or "Estimated Prices"
  return list
end
