-- Changelog-on-update decisions. Pure Lua: no WoW API calls.
local _, ns = ...

local Versioning = {}
ns.Versioning = Versioning

-- Show the changelog when enabled and the version differs from the last one seen
-- on this account (first install: lastSeen == nil -> show).
function Versioning.shouldShow(lastSeen, current, enabled)
  return (enabled and lastSeen ~= current) and true or false
end

-- Entries newer than lastSeen (changelog is newest first). All of them if
-- lastSeen is nil or not in the changelog.
function Versioning.since(changelog, lastSeen)
  local out = {}
  for _, entry in ipairs(changelog or {}) do
    if lastSeen ~= nil and entry.version == lastSeen then return out end
    out[#out + 1] = entry
  end
  return out
end
