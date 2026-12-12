-- Copper -> "1g 2s 3c". Pure Lua: no WoW API calls.
local _, ns = ...

local Money = {}
ns.Money = Money

-- Colour codes for the unit letters (the game's coin colours).
Money.COLORS = { g = "|cffffd700", s = "|cffc7c7cf", c = "|cffeda55f" }

-- nil -> "no price"; zero units are left out; all zero -> "0c"; a loss gets "-".
-- colors: { g, s, c } wraps each unit letter in its colour; numColor wraps the digits
-- (the letters' colour codes end with |r, so the digits need their own).
function Money.format(copper, colors, numColor)
  if copper == nil then return "no price" end
  if copper < 0 then
    local minus = numColor and (numColor .. "-|r") or "-"
    return minus .. Money.format(-copper, colors, numColor)
  end
  copper = math.floor(copper)
  local g = math.floor(copper / 10000)
  local s = math.floor((copper % 10000) / 100)
  local c = copper % 100
  local function part(n, unit)
    local digits = numColor and (numColor .. n .. "|r") or tostring(n)
    local letter = colors and (colors[unit] .. unit .. "|r") or unit
    return digits .. letter
  end
  local parts = {}
  if g > 0 then parts[#parts + 1] = part(g, "g") end
  if s > 0 then parts[#parts + 1] = part(s, "s") end
  if c > 0 then parts[#parts + 1] = part(c, "c") end
  if #parts == 0 then return part(0, "c") end
  return table.concat(parts, " ")
end
