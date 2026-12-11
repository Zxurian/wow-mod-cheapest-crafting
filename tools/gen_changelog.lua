-- Generates Changelog.lua from CHANGELOG.md (CHANGELOG.md is the source of truth).
--   Script:  lua tools/gen_changelog.lua CHANGELOG.md Changelog.lua
--   Module:  require("tools.gen_changelog").generate(markdownString) -> luaSourceString
-- CHANGELOG.md format: newest first, "## [x.y.z] - YYYY-MM-DD" headings, "- " bullet lines.
local M = {}

local HEADER = "-- GENERATED from CHANGELOG.md by tools/gen_changelog.lua. Do not edit.\n"

function M.parse(md)
  local entries, current = {}, nil
  for line in (md .. "\n"):gmatch("([^\n]*)\n") do
    line = line:gsub("\r$", "")
    local version, date = line:match("^##%s*%[([^%]]+)%]%s*%-%s*(%S+)")
    if version then
      current = { version = version, date = date, lines = {} }
      entries[#entries + 1] = current
    elseif current then
      local bullet = line:match("^%-%s+(.*)$")
      if bullet then current.lines[#current.lines + 1] = bullet end
    end
  end
  return entries
end

function M.generate(md)
  local out = { HEADER, "local _, ns = ...\n\nns.Changelog = {\n" }
  for _, e in ipairs(M.parse(md)) do
    out[#out + 1] = string.format("  {\n    version = %q,\n    date = %q,\n    lines = {\n", e.version, e.date)
    for _, l in ipairs(e.lines) do
      out[#out + 1] = string.format("      %q,\n", l)
    end
    out[#out + 1] = "    },\n  },\n"
  end
  out[#out + 1] = "}\n"
  return table.concat(out)
end

local function runAsScript()
  local input, output = arg[1], arg[2]
  assert(input and output, "usage: lua tools/gen_changelog.lua CHANGELOG.md Changelog.lua")
  local f = assert(io.open(input, "rb"))
  local md = f:read("*a")
  f:close()
  local o = assert(io.open(output, "wb"))
  o:write(M.generate(md))
  o:close()
  print("wrote " .. output)
end

if arg and arg[0] and arg[0]:match("gen_changelog%.lua$") then
  runAsScript()
end

return M
