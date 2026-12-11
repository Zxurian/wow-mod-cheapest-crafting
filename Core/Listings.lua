-- Cost of buying N units across a set of AH listings, cheapest first.
-- Pure Lua: no WoW API calls.
local _, ns = ...

local Listings = {}
ns.Listings = Listings

-- listings: array of { unitPrice = copper, quantity = n }, any order (not mutated).
-- Returns totalCopper, filledQty. filledQty < qty means the listings ran out.
function Listings.costFor(listings, qty)
  if not qty or qty <= 0 then return 0, 0 end
  local sorted = {}
  for i, l in ipairs(listings or {}) do sorted[i] = l end
  table.sort(sorted, function(a, b) return a.unitPrice < b.unitPrice end)
  local total, filled = 0, 0
  for _, l in ipairs(sorted) do
    if filled >= qty then break end
    local take = math.min(l.quantity, qty - filled)
    if take > 0 then
      total = total + take * l.unitPrice
      filled = filled + take
    end
  end
  return total, filled
end
