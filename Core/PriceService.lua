-- One place every window gets prices from. Pure Lua: no WoW API calls.
-- Money is integer copper; an unknown price is nil, never 0.
local _, ns = ...

local PriceService = {}
PriceService.__index = PriceService
ns.PriceService = PriceService

-- opts = { vendor = { [itemID] = vendorRecord } (VendorDB.flatten output:
--            { price, lot, vendor, zone, faction, stock, seenAt }),
--          scrapes = { [itemID] = { scannedAt, listings = { { unitPrice, quantity }, ... } } },
--          adapter = function(itemID) -> copper|nil  (3rd-party source, optional),
--          now = function() -> seconds,
--          freshFor = seconds (PriceService.FRESH): a scrape this recent beats the adapter }
-- A scrape counts as exact, current prices for 15 minutes (prices shown without "~").
PriceService.FRESH = 900

function PriceService.new(opts)
  local self = setmetatable({}, PriceService)
  self.freshFor = opts.freshFor or PriceService.FRESH
  self.vendor = opts.vendor or {}
  self.scrapes = opts.scrapes or {}
  self.adapter = opts.adapter
  self.now = opts.now or function() return 0 end
  return self
end

function PriceService:scrape(itemID)
  return self.scrapes[itemID]
end

-- Whether itemID was scraped recently enough to beat a 3rd-party estimate: real
-- listings seen at the AH just now are better than any market average, and a recent
-- scrape that found none listed means it can't be bought there now (no AH price).
function PriceService:freshScrape(itemID)
  local rec = self.scrapes[itemID]
  return rec ~= nil and rec.listings ~= nil and rec.scannedAt ~= nil
    and self.now() - rec.scannedAt <= self.freshFor
end

-- Whether buying qty from the AH is priced from exact listings: a fresh scrape that
-- lists at least qty.
function PriceService:exactAH(itemID, qty)
  if not self:freshScrape(itemID) then return false end
  local _, filled = ns.Listings.costFor(self.scrapes[itemID].listings, qty)
  return filled >= qty
end

-- Whether the price of buying qty is an AH price that isn't exact (shown with "~").
function PriceService:approxBuy(itemID, qty)
  local cost, where = self:buyCost(itemID, qty)
  return cost ~= nil and where == "ah" and not self:exactAH(itemID, qty)
end

-- Returns copper|nil, source ("adapter"|"scrape"|nil), ageSeconds|nil.
function PriceService:ahUnit(itemID)
  if self.adapter and not self:freshScrape(itemID) then
    local v = self.adapter(itemID)
    if v ~= nil then return v, "adapter", nil end
  end
  local rec = self.scrapes[itemID]
  if rec and rec.listings then
    local best
    for _, l in ipairs(rec.listings) do
      if l.unitPrice and (best == nil or l.unitPrice < best) then best = l.unitPrice end
    end
    if best ~= nil then
      local age = rec.scannedAt and (self.now() - rec.scannedAt) or nil
      return best, "scrape", age
    end
  end
  return nil, nil, nil
end

-- Price of one item from a vendor (price / lot: may be fractional, display and
-- comparison only). Returns number|nil, vendorRecord|nil.
function PriceService:vendorUnit(itemID)
  local rec = self.vendor[itemID]
  if rec and rec.price ~= nil then return rec.price / math.max(1, rec.lot or 1), rec end
  return nil, nil
end

-- Vendors sell in lots: buying qty costs whole lots. Returns copper|nil, vendorRecord|nil.
function PriceService:vendorCost(itemID, qty)
  local rec = self.vendor[itemID]
  if not (rec and rec.price ~= nil) then return nil, nil end
  local lot = math.max(1, rec.lot or 1)
  return math.ceil(qty / lot) * rec.price, rec
end

-- Cheaper of vendor and AH; a tie goes to the vendor.
-- Returns copper|nil, where ("vendor"|"ah"|nil).
function PriceService:buyUnit(itemID)
  local v = self:vendorUnit(itemID)
  local a = self:ahUnit(itemID)
  if v ~= nil and (a == nil or v <= a) then return v, "vendor" end
  if a ~= nil then return a, "ah" end
  return nil, nil
end

-- Cost of buying qty from the AH. Unless the item was scraped recently, the adapter
-- (a 3rd-party market value) prices per unit; otherwise the scraped listings are walked cheapest-first, so a single
-- cheap listing can't make a bulk buy look cheap. Units beyond the listed supply
-- are priced at the highest listed price. Returns copper|nil.
function PriceService:ahCost(itemID, qty)
  if self.adapter and not self:freshScrape(itemID) then
    local v = self.adapter(itemID)
    if v ~= nil then return v * qty end
  end
  local rec = self.scrapes[itemID]
  if not (rec and rec.listings and #rec.listings > 0) then return nil end
  local cost, filled = ns.Listings.costFor(rec.listings, qty)
  if filled < qty then
    local highest
    for _, l in ipairs(rec.listings) do
      if highest == nil or l.unitPrice > highest then highest = l.unitPrice end
    end
    cost = cost + (qty - filled) * highest
  end
  return cost
end

-- Cheaper total of vendor and AH for qty units; a tie goes to the vendor.
-- Returns copper|nil, where ("vendor"|"ah"|nil).
function PriceService:buyCost(itemID, qty)
  local v = self:vendorCost(itemID, qty)
  local a = self:ahCost(itemID, qty)
  if v ~= nil and (a == nil or v <= a) then return v, "vendor" end
  if a ~= nil then return a, "ah" end
  return nil, nil
end
