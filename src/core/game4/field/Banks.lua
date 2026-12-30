-- Script, initialization, message and zone_event bank IDs, indexed by map.
local Banks = {}
for id, row in pairs(require("src.core.game4.Maps").all) do
  Banks[id] = {row.script, row.header, row.message, row.events}
end
return Banks
