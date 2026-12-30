-- The ten events, each a file of its own in events/. One that nobody has built
-- yet says built=false, and no course with it can be started.
local Data=require("src.core.game4.pokeathlon.Data")
local Events={}

function Events.get(number) return require("src.core.game4.pokeathlon.events."..Data.events[number]) end
function Events.ready(list)
  for _,number in ipairs(list) do if not Events.get(number).built then return false end end
  return true
end

return Events
