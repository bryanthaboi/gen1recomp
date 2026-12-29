-- Overlay 110 +0x88e4 lists the words of the 12 groups and +0x86e8 those
-- of the 27 letters. Overlay 21 holds the 31 quiz answers and the
-- program the 13 sets of words that count as the same.
local Binary = require("src.import.gen5.Binary")
local Overlay = require("src.import.gen4.Overlay")
local offsets = require("src.import.gen5.BwOffsets")
local pack = require("src.import.gen5.ShopTables").pack
local PhraseTables = {groups=12, letters=27, answers=31, sets=13}

function PhraseTables.extract(data)
  local layout = offsets(data)
  local bytes,base = Overlay.read(data,110)
  assert(base==layout.sceneBase)
  local r,members = Binary.reader(bytes),{}
  for i=0,PhraseTables.groups-1 do
    local first,count = r.u32(0x88e4+12*i)-base,r.u32(0x88e8+12*i)
    local at = first
    for _=1,count do
      at = at+(r.u16(at)==0xfffe and 4+2*r.u16(at+2) or 2)
    end
    members[#members+1] = r.sub(first,at-first)
  end
  for i=0,PhraseTables.letters-1 do
    local first = r.u32(0x86e8+4*i)-base
    local at = first
    while r.u16(at)~=0xffff do at = at+2 end
    members[#members+1] = r.sub(first,at+2-first)
  end
  local quiz,quizBase = Overlay.read(data,21)
  assert(quizBase==layout.fieldBase)
  members[#members+1] = Binary.reader(quiz).sub(layout.quiz,2*PhraseTables.answers)
  local rom = Binary.reader(data)
  assert(rom.u32(0x28)==0x02004000,"Unexpected ARM9 base")
  local arm = Binary.reader(Overlay.unpack(rom.sub(rom.u32(0x20),rom.u32(0x2c))))
  local sets = {}
  for i=0,PhraseTables.sets-1 do
    local row = layout.wordSets+8*i
    local first,count = arm.u32(row)-0x2004000,arm.u32(row+4)
    sets[#sets+1] = string.char(count,0)..arm.sub(first,2*count)
  end
  members[#members+1] = table.concat(sets)
  return pack(members)
end

return PhraseTables
