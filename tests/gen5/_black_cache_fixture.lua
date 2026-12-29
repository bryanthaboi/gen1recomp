-- Tiny synthetic containers for cache and launcher tests without a cartridge.
local Fixture = {}
local function u16(n) return string.char(n%256, math.floor(n/256)%256) end
local function u32(n) return u16(n)..u16(math.floor(n/65536)) end
local function header(tag, size, offset, count)
  return tag..u16(0xfffe)..u16(0x100)..u32(size)..u16(offset)..u16(count)
end
local chunks = "BTAF"..u32(20)..u32(1)..u32(0)..u32(4)
  .."BTNF"..u32(8).."GMIF"..u32(12).."test"
local archive = header("NARC", 16+#chunks, 16, 3)..chunks
local sound = header("SDAT", 92, 64, 3)..u32(0)..u32(0)
  ..u32(64)..u32(8)..u32(72)..u32(12)..u32(84)..u32(8)..string.rep("\0", 16)
  .."INFO"..u32(8).."FAT "..u32(12)..u32(0).."FILE"..u32(8)

function Fixture.bytes(path)
  return path:match("%.sdat$") and sound or archive
end

return Fixture
