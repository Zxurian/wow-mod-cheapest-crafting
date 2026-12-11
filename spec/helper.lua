-- Loads Core/<name>.lua files into a fresh fake addon namespace, the way
-- WoW does: each file is called with (addonName, ns).
local H = {}

function H.load(...)
  local ns = {}
  for i = 1, select("#", ...) do
    local name = select(i, ...)
    local chunk = assert(loadfile("Core/" .. name .. ".lua"))
    chunk("CheapestCrafting", ns)
  end
  return ns
end

return H
