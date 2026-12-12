-- Nothing in the addon runs on a schedule: it reacts to game events and clicks.
-- Allowed: one-off C_Timer.After calls (folding event bursts, typing pause, waiting
-- for an inbox item to land, login messages) and an OnUpdate only while the minimap
-- button is being dragged.
local function read(path)
  local f = assert(io.open(path, "rb"))
  local s = f:read("*a")
  f:close()
  return s
end

local function luaFiles()
  local out = {}
  local p = io.popen("ls Main.lua Core/*.lua Game/*.lua UI/*.lua")
  for line in p:lines() do out[#out + 1] = line end
  p:close()
  return out
end

describe("no periodic work", function()
  it("uses no tickers or repeating timers", function()
    for _, path in ipairs(luaFiles()) do
      local src = read(path)
      for _, pat in ipairs({ "NewTicker", "NewTimer", "C_Timer%.Every", "AceTimer", "ScheduleRepeatingTimer" }) do
        assert.is_nil(src:find(pat), path .. " uses " .. pat)
      end
    end
  end)

  it("sets OnUpdate only for dragging the minimap button", function()
    for _, path in ipairs(luaFiles()) do
      local src = read(path)
      if src:find("OnUpdate", 1, true) then
        assert.equal("UI/Minimap.lua", path)
        assert.truthy(src:find('OnDragStart", function%(self%) self:SetScript%("OnUpdate", onDragUpdate%)'))
        assert.truthy(src:find('OnDragStop", function%(self%) self:SetScript%("OnUpdate", nil%)'))
      end
    end
  end)
end)
