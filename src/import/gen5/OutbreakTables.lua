-- Black and White overlay 21: the route, species, form and levels of the 17
-- daily outbreaks, eight bytes each.
local Binary = require("src.import.gen5.Binary")
local Overlay = require("src.import.gen4.Overlay")
local OutbreakTables = {rows=17}

function OutbreakTables.extract(data)
  local layout=require("src.import.gen5.BwOffsets")(data)
  local bytes,base = Overlay.read(data,21)
  assert(base==layout.fieldBase)
  local r,members = Binary.reader(bytes),{}
  for i=0,OutbreakTables.rows-1 do members[i+1] = r.sub(layout.outbreaks+8*i,8) end
  return require("src.import.gen5.ShopTables").pack(members)
end

return OutbreakTables
