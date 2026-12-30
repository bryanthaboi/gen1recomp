-- A few map puzzles keep their layout beside the code that animates it, in
-- a compressed ARM9 overlay instead of a Nitro archive. This unpacks one
-- overlay in memory so a data table can be copied out. The code in it is
-- never run and never written to the cache.
local Binary = require("src.import.gen5.Binary")
local Overlay = {}
local limit = 1024*1024

-- Nintendo's backwards LZ. The footer gives the packed length, its own
-- length and the growth; the stream is then read from the end downwards.
function Overlay.unpack(data)
  local r = Binary.reader(data)
  assert(r.size >= 8 and r.size <= limit, "Invalid overlay size")
  local growth = r.u32(r.size-4)
  if growth == 0 then return data end
  local info = r.u32(r.size-8)
  local packed, footer = info%0x1000000, math.floor(info/0x1000000)
  assert(footer >= 8 and footer <= packed and packed <= r.size
    and r.size+growth <= limit, "Invalid overlay footer")
  local first, source, target = r.size-packed, r.size-footer, r.size+growth
  local total, out = target, {}
  while source > first do
    source = source-1
    local flags = data:byte(source+1)
    for _ = 1, 8 do
      if source <= first then break end
      if flags >= 128 then
        assert(source-2 >= first, "Truncated overlay")
        source = source-2
        local low, high = data:byte(source+1, source+2)
        local offset = low+high%16*256+3
        for _ = 1, math.floor(high/16)+3 do
          target = target-1
          local byte = out[target+offset]
          assert(target >= first and byte, "Invalid overlay reference")
          out[target] = byte
        end
      else
        source, target = source-1, target-1
        assert(target >= first, "Invalid overlay length")
        out[target] = data:byte(source+1)
      end
      flags = flags*2%256
    end
  end
  assert(target == first, "Invalid overlay length")
  local parts = {data:sub(1, first)}
  for i = first, total-1, 4096 do
    local chunk = {}
    for j = i, math.min(i+4095, total-1) do chunk[#chunk+1] = string.char(out[j]) end
    parts[#parts+1] = table.concat(chunk)
  end
  return table.concat(parts)
end

-- The unpacked bytes and the address the overlay is linked at.
function Overlay.read(rom, id)
  local r = Binary.reader(rom)
  assert(r.size >= 512, "Truncated cartridge")
  local files, filesSize, list, listSize = r.u32(0x48), r.u32(0x4C), r.u32(0x50), r.u32(0x54)
  r.bounds(files, filesSize)
  r.bounds(list, listSize)
  assert(listSize%32 == 0 and id*32+32 <= listSize, "Missing overlay "..id)
  local row = list+id*32
  local base, size, file = r.u32(row+4), r.u32(row+8), r.u32(row+24)
  assert(r.u32(row) == id and file*8+8 <= filesSize and size <= limit, "Invalid overlay "..id)
  local first, last = r.u32(files+file*8), r.u32(files+file*8+4)
  assert(last >= first and last-first <= limit, "Invalid overlay "..id)
  local bytes = r.sub(first, last-first)
  if math.floor(r.u8(row+31))%2 == 1 then bytes = Overlay.unpack(bytes) end
  assert(#bytes == size, "Invalid overlay "..id)
  return bytes, base
end

return Overlay
