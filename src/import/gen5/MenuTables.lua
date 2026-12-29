-- Only the IRBO lookup data needed by Lua. As in gen4/Tables, store these
-- small tables in a Nitro archive alongside the game's other archives.
local Binary = require("src.import.gen5.Binary")
local Overlay = require("src.import.gen4.Overlay")
local MenuTables = {}

local function word(n)
  return string.char(n%256,math.floor(n/256)%256,math.floor(n/65536)%256,math.floor(n/16777216))
end

function MenuTables.extract(data)
  local r = Binary.reader(data)
  assert(r.sub(12,4)=="IRBO" and r.u32(0x28)==0x02004000,"Expected English Black")
  local arm = Binary.reader(Overlay.unpack(r.sub(r.u32(0x20),r.u32(0x2c))))
  local tables = {
    arm.sub(0x9a474,712),   -- icon palettes: species, two eggs, then forms
    arm.sub(0x9aaa0,101*2), -- machine to move, TM01..92, HM01..06, TM93..95
    arm.sub(0x9ab6c,627*4), -- tile and palette indices, item 0..626
  }
  local entries,at = {},0
  for i,bytes in ipairs(tables) do
    entries[i] = word(at)..word(at+#bytes)
    at = at+#bytes
  end
  local body = "BTAF"..word(12+#entries*8)..word(#entries)..table.concat(entries)
    .."BTNF"..word(16)..("\0"):rep(8).."GMIF"..word(8+at)..table.concat(tables)
  return "NARC\254\255\0\1"..word(16+#body).."\16\0\3\0"..body
end

return MenuTables
