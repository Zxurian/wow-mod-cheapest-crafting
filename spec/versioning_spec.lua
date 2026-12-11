local H = require("spec.helper")

local function read(path)
  local f = assert(io.open(path, "rb"))
  local s = f:read("*a")
  f:close()
  return s
end

describe("changelog pipeline", function()
  local gen = require("tools.gen_changelog")

  it("Changelog.lua matches CHANGELOG.md (run `make changelog` after editing it)", function()
    assert.equal(gen.generate(read("CHANGELOG.md")), read("Changelog.lua"))
  end)

  it("generates newest-first entries with their lines", function()
    local src = gen.generate("# Changelog\n\n## [0.2.0] - 2027-01-02\n- Two \"quoted\"\n- Three\n\n## [0.1.0] - 2026-12-11\n- One\n")
    assert.truthy(src:find("^%-%- GENERATED from CHANGELOG.md by tools/gen_changelog.lua. Do not edit."))
    local ns = {}
    assert(loadstring(src))("CheapestCrafting", ns)
    assert.same({
      { version = "0.2.0", date = "2027-01-02", lines = { "Two \"quoted\"", "Three" } },
      { version = "0.1.0", date = "2026-12-11", lines = { "One" } },
    }, ns.Changelog)
  end)

  it("Changelog.lua loads into ns", function()
    local ns = {}
    assert(loadfile("Changelog.lua"))("CheapestCrafting", ns)
    assert.is_table(ns.Changelog[1]); assert.is_string(ns.Changelog[1].version)
  end)
end)

describe("TOC", function()
  local toc = read("CheapestCrafting.toc")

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

  it("lists every Core file that exists", function()
    for _, name in ipairs({ "Listings", "PriceService", "RecipeDB", "ChainSolver", "Profit", "Plans",
                            "Planner", "ShoppingList", "Tasks", "Versioning" }) do
      assert.truthy(toc:find("Core\\" .. name .. ".lua", 1, true) or toc:find("Core/" .. name .. ".lua", 1, true), name)
    end
  end)
end)

describe("Versioning", function()
  local ns = H.load("Versioning")

  it("shouldShow", function()
    assert.is_true(ns.Versioning.shouldShow(nil, "0.1.0", true))
    assert.is_false(ns.Versioning.shouldShow("0.1.0", "0.1.0", true))
    assert.is_false(ns.Versioning.shouldShow("0.1.0", "0.2.0", false))
    assert.is_true(ns.Versioning.shouldShow("0.1.0", "0.2.0", true))
  end)

  it("since returns only newer entries", function()
    local cl = { { version = "0.3.0" }, { version = "0.2.0" }, { version = "0.1.0" } }
    local got = ns.Versioning.since(cl, "0.1.0")
    assert.same({ { version = "0.3.0" }, { version = "0.2.0" } }, got)
    assert.same({}, ns.Versioning.since(cl, "0.3.0"))
    assert.equal(3, #ns.Versioning.since(cl, nil))
    assert.equal(3, #ns.Versioning.since(cl, "9.9.9"))
  end)
end)
