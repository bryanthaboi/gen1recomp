-- The Continue card, report, Trainer Card and Pokédex share these totals.
local Species = require("src.core.game5.Species")
local Records = {}

function Records.count(flags)
  local n = 0
  for _,set in pairs(flags or {}) do
    if set then n = n+1 end
  end
  return n
end

function Records.caught(p)
  local caught = {}
  for id,known in pairs(p.caught or {}) do
    if known then caught[tonumber(id)] = true end
  end
  -- Older profiles only recorded the current party.
  for _,mon in ipairs(p.party) do caught[Species.page(mon.id)] = true end
  return caught
end

return Records
