-- Black and White overlay 18: where visitors stand in the Deepest Clearing, in
-- the row next to it and in the other clearings, as x and y.
local Binary = require("src.import.gen5.Binary")
local Overlay = require("src.import.gen4.Overlay")
local ForestTables = {spots={{0x8858,40},{0x87d8,20},{0x8830,40}}}

function ForestTables.extract(data)
  local r,members = Binary.reader((Overlay.read(data,18))),{}
  for i,row in ipairs(ForestTables.spots) do members[i] = r.sub(row[1],row[2]) end
  return require("src.import.gen5.ShopTables").pack(members)
end

return ForestTables
