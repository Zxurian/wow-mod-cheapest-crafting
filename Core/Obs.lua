-- Task observations: what was sent, received and crafted. Pure Lua: no WoW API calls.
local _, ns = ...

local Obs = {}
ns.Obs = Obs

function Obs.new()
  return { sent = {}, received = {}, crafted = {} }
end
