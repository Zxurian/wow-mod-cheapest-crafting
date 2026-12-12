local FORBIDDEN = { "C_%u", "CreateFrame", "hooksecurefunc", "UnitName", "GetItemInfo", "GetItemCount",
                    "EventRegistry", "_G%[" }

describe("Core purity", function()
  it("core files use no WoW API", function()
    local p = io.popen('ls Core/*.lua')
    local files = 0
    for path in p:lines() do
      files = files + 1
      local f = assert(io.open(path, "rb"))
      local src = f:read("*a")
      f:close()
      for _, pat in ipairs(FORBIDDEN) do
        assert.is_nil(src:find(pat), path .. " matches " .. pat)
      end
    end
    p:close()
    assert.is_true(files > 0)
  end)
end)
