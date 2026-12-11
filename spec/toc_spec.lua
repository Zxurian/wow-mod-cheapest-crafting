local function read(path)
  local f = assert(io.open(path, "rb"))
  local s = f:read("*a")
  f:close()
  return s
end

local function exists(path)
  local f = io.open(path, "rb")
  if f then f:close() return true end
  return false
end

-- Addon Lua files on disk: Core/, Game/, UI/ (top level) plus Main.lua and Changelog.lua.
local function luaFilesOnDisk()
  local out = {}
  for _, dir in ipairs({ "Core", "Game", "UI" }) do
    local p = io.popen('ls "' .. dir .. '" 2>/dev/null')
    for name in p:lines() do
      if name:match("%.lua$") then out[dir .. "/" .. name] = true end
    end
    p:close()
  end
  for _, f in ipairs({ "Main.lua", "Changelog.lua" }) do
    if exists(f) then out[f] = true end
  end
  return out
end

describe("TOC", function()
  local toc = read("CheapestCrafting.toc")

  it("interface is 16001", function()
    assert.equal("16001", toc:match("## Interface:%s*([^\r\n]+)"))
  end)

  it("version equals the newest CHANGELOG version", function()
    local tocVersion = toc:match("## Version:%s*([^\r\n]+)")
    local clVersion = read("CHANGELOG.md"):match("## %[([^%]]+)%]")
    assert.is_not_nil(tocVersion); assert.equal(clVersion, tocVersion)
  end)

  it("has the required metadata", function()
    assert.truthy(toc:find("## Title:", 1, true))
    assert.truthy(toc:find("## Author:", 1, true))
    assert.truthy(toc:find("## Interface:", 1, true))
    assert.truthy(toc:find("## SavedVariables: CheapestCraftingDB", 1, true))
  end)

  it("lists every addon Lua file and nothing missing", function()
    local listed = {}
    for line in toc:gmatch("[^\r\n]+") do
      if not line:match("^#") and line:match("%S") then
        local path = line:gsub("\\", "/"):match("^%s*(.-)%s*$")
        assert.is_true(exists(path), "TOC names a missing file: " .. path)
        if path:match("%.lua$") then listed[path] = true end
      end
    end
    assert.same(luaFilesOnDisk(), listed)
  end)

  it("embeds every library folder the addon uses", function()
    local embeds = read("embeds.xml")
    local pkgmeta = read(".pkgmeta")
    for _, lib in ipairs({ "LibStub", "CallbackHandler-1.0", "AceAddon-3.0", "AceDB-3.0", "AceEvent-3.0",
                           "AceConsole-3.0", "AceGUI-3.0", "AceConfig-3.0" }) do
      assert.truthy(embeds:find("Libs\\" .. lib .. "\\", 1, true), "embeds.xml: " .. lib)
      assert.truthy(pkgmeta:find("Libs/" .. lib .. ":", 1, true), ".pkgmeta: " .. lib)
    end
    assert.truthy(toc:find("embeds.xml", 1, true))
  end)
end)
