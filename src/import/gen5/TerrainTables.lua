-- Overlay 21 holds the surface normals and plane
-- distances named by the first two halfwords of a collision tile.
local Binary = require("src.import.gen5.Binary")
local Overlay = require("src.import.gen4.Overlay")
local offsets = require("src.import.gen5.BwOffsets")
local TerrainTables = {normals=329, planes=1314}

local function word(n)
  return string.char(n%256,math.floor(n/256)%256,0,0)
end

function TerrainTables.pack(normals,planes)
  assert(#normals==TerrainTables.normals*6 and #planes==TerrainTables.planes*4)
  local size = #normals+#planes
  local body = "BTAF"..word(28)..word(2)..word(0)..word(#normals)..word(#normals)..word(size)
    .."BTNF"..word(16)..("\0"):rep(8).."GMIF"..word(8+size)..normals..planes
  return "NARC\254\255\0\1"..word(16+#body).."\16\0\3\0"..body
end

function TerrainTables.extract(data)
  local layout = offsets(data)
  local bytes,base = Overlay.read(data,21)
  assert(base==layout.fieldBase)
  local r = Binary.reader(bytes)
  return TerrainTables.pack(r.sub(layout.normals,TerrainTables.normals*6),r.sub(layout.planes,TerrainTables.planes*4))
end

return TerrainTables
