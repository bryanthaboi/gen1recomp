-- Staff roll. Extract only the seven eye/target pairs and the two
-- text colors used by timeline member 1. No program code enters the cache.
local Binary = require("src.import.gen5.Binary")
local Overlay = require("src.import.gen4.Overlay")
local offsets = require("src.import.gen5.BwOffsets")
local CreditTables = {}

local function word(n)
  return string.char(n%256,math.floor(n/256)%256,0,0)
end

function CreditTables.extract(data)
  local layout = offsets(data)
  local bytes,base = Overlay.read(data,181)
  local r = Binary.reader(bytes)
  assert(base==layout.sceneBase and r.size==0x1800)
  local poses,colors = r.sub(layout.poses,7*24),r.sub(layout.colors,4)
  local size = #poses+#colors
  local body = "BTAF"..word(28)..word(2)..word(0)..word(#poses)..word(#poses)..word(size)
    .."BTNF"..word(16)..("\0"):rep(8).."GMIF"..word(8+size)..poses..colors
  return "NARC\254\255\0\1"..word(16+#body).."\16\0\3\0"..body
end

return CreditTables
