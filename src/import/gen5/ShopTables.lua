-- Overlay 21 +0x562a8 points at a list of items for every shop.
-- The counts and badge tables move between editions.
-- The Battle Points shops at +0x56264 pair an item with its price.
local Binary = require("src.import.gen5.Binary")
local Overlay = require("src.import.gen4.Overlay")
local offsets = require("src.import.gen5.BwOffsets")
local ShopTables = {shops=26, badges=9, points=2}

local function half(n) return string.char(n%256,math.floor(n/256)) end
local function word(n) return half(n%65536)..half(math.floor(n/65536)) end

function ShopTables.pack(members)
  local entries,at = {},0
  for i,bytes in ipairs(members) do
    entries[i] = word(at)..word(at+#bytes)
    at = at+#bytes
  end
  local body = "BTAF"..word(12+#entries*8)..word(#entries)..table.concat(entries)
    .."BTNF"..word(16)..("\0"):rep(8).."GMIF"..word(8+at)..table.concat(members)
  return "NARC\254\255\0\1"..word(16+#body).."\16\0\3\0"..body
end

function ShopTables.extract(data)
  local layout = offsets(data)
  local bytes,base = Overlay.read(data,21)
  assert(base==layout.fieldBase)
  local r = Binary.reader(bytes)
  local members = {r.sub(layout.badges,ShopTables.badges).."\0"}
  for shop=0,ShopTables.shops-1 do
    members[#members+1] = r.sub(r.u32(0x562a8+4*shop)-base,2*r.u8(layout.shopCounts+shop))
  end
  for shop=0,ShopTables.points-1 do
    members[#members+1] = r.sub(r.u32(0x56264+4*shop)-base,8*r.u8(layout.pointCounts+shop))
  end
  return ShopTables.pack(members)
end

return ShopTables
