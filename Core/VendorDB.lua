-- Learned vendor offers, per vendor, and the best offer per item for a faction.
-- Pure Lua: no WoW API calls.
--   vendorRecord = { price, lot, vendor, zone, faction, stock, seenAt }
--   price: copper per purchase; lot: items per purchase (>= 1); stock: nil = unlimited.
--   vendors = { [itemID] = { [vendorName] = vendorRecord } }
local _, ns = ...

local VendorDB = {}
ns.VendorDB = VendorDB

function VendorDB.record(vendors, itemID, rec)
  vendors[itemID] = vendors[itemID] or {}
  vendors[itemID][rec.vendor] = rec
end

local function serves(rec, faction)
  return rec.faction == nil or rec.faction == "Neutral" or rec.faction == faction
end

local function perUnit(rec)
  return rec.price / math.max(1, rec.lot or 1)
end

-- { [itemID] = vendorRecord }: the lowest price per unit among vendors of this
-- faction or neutral; ties go to the vendor name that sorts first.
function VendorDB.flatten(vendors, faction)
  local out = {}
  for itemID, byVendor in pairs(vendors or {}) do
    local best
    for _, rec in pairs(byVendor) do
      if rec.price ~= nil and serves(rec, faction) then
        if best == nil or perUnit(rec) < perUnit(best)
          or (perUnit(rec) == perUnit(best) and rec.vendor < best.vendor) then
          best = rec
        end
      end
    end
    out[itemID] = best
  end
  return out
end
