-- IRBO a/0/1/3 is a plain file: ten bytes per area, with its light table at 7.
local Nds = require("src.import.gen5.Nds")
local AreaTables = {rows=282, size=10}

function AreaTables.extract(data)
  return AreaTables.pack(Nds.open(data,"IRBO").file("a/0/1/3"))
end

function AreaTables.pack(bytes)
  assert(#bytes==AreaTables.rows*AreaTables.size, "Invalid Black area table")
  return require("src.import.gen5.ShopTables").pack({bytes})
end

return AreaTables
