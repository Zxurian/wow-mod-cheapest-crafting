-- Copper -> "1g 2s 3c". Pure Lua: no WoW API calls.
local _, ns = ...

local Money = {}
ns.Money = Money

-- nil -> "no price"; zero units are left out; all zero -> "0c"; a loss gets "-".
function Money.format(copper)
  if copper == nil then return "no price" end
  if copper < 0 then return "-" .. Money.format(-copper) end
  copper = math.floor(copper)
  local g = math.floor(copper / 10000)
  local s = math.floor((copper % 10000) / 100)
  local c = copper % 100
  local parts = {}
  if g > 0 then parts[#parts + 1] = g .. "g" end
  if s > 0 then parts[#parts + 1] = s .. "s" end
  if c > 0 then parts[#parts + 1] = c .. "c" end
  if #parts == 0 then return "0c" end
  return table.concat(parts, " ")
end
