-- Buying decisions: the price guard and which item to buy next. Pure Lua: no WoW API calls.
local _, ns = ...

local Buying = {}
ns.Buying = Buying

-- Whether a live price is within pct % of the baseline (integer maths: no rounding
-- lets a price slip through). No baseline means nothing to compare with: ok.
-- Returns ok, overPct (percent above the baseline, rounded; when there is one).
function Buying.within(quoted, baseline, pct)
  if baseline == nil then return true, nil end
  local over
  if baseline > 0 then over = math.floor((quoted - baseline) * 100 / baseline + 0.5) end
  return quoted * 100 <= baseline * (100 + (pct or 0)), over
end

-- What a scrape says about buying qty: { qty (capped at what is listed), cost of that
-- qty, listed (total listed), fresh (scraped within maxAge seconds of now) }.
function Buying.scraped(scrape, qty, now, maxAge)
  local listings = scrape and scrape.listings or {}
  local listed = 0
  for _, l in ipairs(listings) do listed = listed + (l.quantity or 0) end
  local take = math.min(qty or 0, listed)
  local cost
  if scrape then cost = (ns.Listings.costFor(listings, take)) end
  local fresh = scrape ~= nil and scrape.scannedAt ~= nil and (now - scrape.scannedAt) <= maxAge
  return { qty = take, cost = cost, listed = listed, fresh = fresh }
end

local function firstNeeded(rows, ok)
  for _, row in ipairs(rows or {}) do
    if row.toBuy > 0 and ok(row) then return row end
  end
  return nil
end

-- The next Auction House row to buy, in list order: still needed and not skipped.
function Buying.nextAH(list, skip)
  return firstNeeded(list.ah, function(row) return not skip[row.itemID] end)
end

-- The next row the open merchant sells (sells = { [itemID] = merchant index }):
-- the Vendor section first, then Auction House rows the merchant also has.
function Buying.nextVendor(list, sells, skip)
  if not sells then return nil end
  local function ok(row) return sells[row.itemID] ~= nil and not skip[row.itemID] end
  return firstNeeded(list.vendor, ok) or firstNeeded(list.ah, ok)
end
