-- The tables HeartGold and SoulSilver keep beside their code instead of in an archive: Safari
-- objects, Voltorb Flip boards, Frontier rules, phone calls, credit timing and
-- so on. Every import costs the player a wait, so one import copies the whole
-- data section of the main program and of each overlay a later feature needs.
-- A table that nobody has named yet can then be read without a new import.
--
-- A section starts after the last function of its file, so no code is copied.
-- The main menu and overlays that only serve wireless or online play are left
-- out, apart from the two of the Wi-Fi Plaza.
--
-- They are stored as one small archive: the loose files first, then one
-- member per block, in the order of the two lists below.
local Binary = require("src.import.gen5.Binary")
local Tables = {}
local limit = 2*1024*1024

-- Small loose files outside the archives.
Tables.files = {
  "data/mushi/mushi_trainer.bin", "data/mushi/mushi_encount.bin", -- Bug Contest
  -- Which materials and shapes of an outdoor or indoor prop go together.
  "fielddata/build_model/bm_field_matshp.dat", "fielddata/build_model/bm_room_matshp.dat",
}

-- Overlay number, address it is linked at, start and size of its data.
Tables.blocks = {
  {"arm9",0x2000000,0xF5078,0x1C7E8},
  {1,0x21E5900,0x209DC,0x3884}, {2,0x2245B80,0xD69C,0xC04}, {3,0x2253E20,0x530C,0x774},
  {4,0x2253E20,0x3508,0x858}, {6,0x221BA00,0x148,0x2D8}, {7,0x221BE20,0x18D58,0x2D48},
  {8,0x221BE20,0x9000,0x1120}, {10,0x221BE20,0x4C80,0xA7E0}, {12,0x22378C0,0x34714,0x2C6C},
  {14,0x21E5900,0x122B4,0x17CC}, {15,0x21F9380,0x7168,0xF98}, {16,0x22014A0,0x6BC,0x64},
  {17,0x2201BC0,0x2190,0x290}, {18,0x21E5900,0x13DF4,0x276C}, {19,0x22598C0,0x778,0x108},
  {20,0x22598C0,0x3B4,0x6C}, {21,0x22598C0,0x12C,0x34}, {24,0x22598C0,0x668,0x58},
  {25,0x22598C0,0x4C4,0x19C}, {26,0x22598C0,0x20C,0x314}, {27,0x2259F80,0x2F3C,0x664},
  {28,0x225D520,0x155C,0x124}, {29,0x225D520,0xBF4,0x20C}, {30,0x225D520,0x70C,0xB4},
  {31,0x225D520,0x1920,0x1E0}, {32,0x225D520,0xC38,0x188}, {36,0x21E5900,0x2FC,0x64},
  {40,0x222B6E0,0x19554,0x126C}, {41,0x2245EA0,0x60F0,0x110}, {42,0x2227060,0x2A98,0x3E8},
  {51,0x21E5AC0,0x22F8,0x308}, {52,0x21E80C0,0x13EC,0x234}, {53,0x21E5900,0x2BF8,0x3A8},
  {54,0x21E5900,0x1330,0x3F0}, {56,0x21E5C20,0x11B4,0x14C}, {57,0x22378C0,0x43C0,0x2C0},
  {59,0x2237D40,0x48DC,0x584}, {60,0x21E5900,0x551C,0xA64}, {61,0x21E5900,0x1A80,0x140},
  {63,0x221BE20,0x3CB4,0x90C}, {64,0x21E5900,0x1574,0x60C}, {67,0x21E5900,0x144C,0x3F4},
  {68,0x21E5900,0x22E4,0x51C}, {71,0x2246960,0x526C,0x474}, {76,0x21E5900,0x1588,0x1918},
  {78,0x21E5900,0xED8,0x168}, {80,0x2229EE0,0x11740,0x2720}, {81,0x223DD60,0x56F8,0x408},
  {82,0x223DD60,0x20BC,0x124}, {83,0x223DD60,0x9FA8,0x958}, {84,0x223DD60,0x1BA0,0x120},
  {86,0x21E5900,0x2594,0x50C}, {87,0x21E5900,0x2870,0x370}, {94,0x21E5900,0x3E4,0x3C},
  {95,0x21E5900,0x1C38,0x388}, {96,0x21E5900,0x34ED0,0x34D0}, {97,0x221E5C0,0x16D8,0xE8},
  {98,0x221E5C0,0xBD0,0xF0}, {99,0x21E5900,0x3C4C,0x10B4}, {100,0x21E5900,0x1B9C,0x2A4},
  {101,0x21E7740,0xFC14,0x3FAC}, {102,0x21E7740,0x4E94,0x36C}, {103,0x21EC940,0x21EC,0x554},
  {104,0x21E5900,0x5F0,0x230}, {105,0x21E5900,0x4AC,0x114}, {106,0x21E5900,0x1470,0x18D0},
  {108,0x21E5900,0x4E20,0x640}, {109,0x21E5900,0x1F80,0x2C0}, {110,0x21E5900,0x148C,0x294},
  {111,0x21E5900,0x1274,0x1EC}, {113,0x21E5900,0x126C,0x214}, {115,0x225F020,0x1350,0x190},
  {116,0x225F020,0x35C,0x104}, {117,0x225F020,0xA9C,0x104}, {118,0x225F020,0x244,0x5C},
  {120,0x225F020,0x1168,0x1D8}, {121,0x21E5900,0x170C,0x194}, {122,0x21E5900,0x3968,0x958},
  {45,0x2229EE0,0x2AB48,0x2D98}, {49,0x2258800,0x10E24,0x12FC},
}

-- SoulSilver's data starts four bytes earlier in overlay 18 and eight
-- earlier in overlay 60. The latter also ends 32 bytes earlier. Keep
-- the same archive member indices for both versions.
local ssBlockOverrides = {
  [18] = {18, 0x21E5900, 0x13DF0, 0x2770},
  [60] = {60, 0x21E5900, 0x5514, 0xA4C},
}

local ssBlocks = {}
for i, row in ipairs(Tables.blocks) do
  ssBlocks[i] = ssBlockOverrides[row[1]] or row
end

function Tables.blocksFor(version)
  return version == "soulsilver" and ssBlocks or Tables.blocks
end

-- Overlay, start and size. The offset counts from the start of the overlay.
Tables.names = {
  -- Safari Zone
  ["safari.areaSets"]={"arm9",0xF6888,0x3C}, ["safari.objectBoosts"]={"arm9",0x108EDA,0x14},
  ["safari.objects"]={"arm9",0x108EEE,0x48}, ["safari.catchStages"]={12,0x34B0E,0x1A},
  ["safari.fleeRates"]={12,0x35880,0x1A}, ["safari.placement"]={2,0xDECC,0x8},
  ["safari.objectGroup0"]={108,0x53E8,0x8}, ["safari.objectGroup1"]={108,0x5400,0x8},
  ["safari.objectGroup2"]={108,0x53F8,0x8}, ["safari.objectGroup3"]={108,0x53F0,0x8},
  ["safari.objectCameras"]={108,0x50E4,0xC0},
  -- Bug Contest, Voltorb Flip and Ruins of Alph
  ["contest.classes"]={24,0x668,0x14}, ["voltorb.boards"]={122,0x3D4C,0x140},
  ["voltorb.boardOdds"]={122,0x3E8C,0x280}, ["alph.kabuto"]={110,0x15C4,0x24},
  ["alph.aerodactyl"]={110,0x15E8,0x24}, ["alph.omanyte"]={110,0x160C,0x24},
  ["alph.hooh"]={110,0x1630,0x24}, ["alph.unown"]={2,0xD734,0x28},
  -- Battle Frontier and Trainer House
  ["frontier.commands"]={80,0x11B24,0x340}, ["frontier.maps"]={80,0x11844,0x2A8},
  ["frontier.brains"]={80,0x13CB8,0x48}, ["frontier.items"]={80,0x11740,0x8},
  ["frontier.brackets"]={"arm9",0xFBFAC,0x20}, ["frontier.bosses"]={"arm9",0xFBFCC,0x20},
  ["frontier.trainerSprites"]={"arm9",0xFBFEC,0xFC}, ["frontier.banned"]={"arm9",0xFF564,0x24},
  ["tower.points"]={"arm9",0xFBF84,0x8}, ["tower.replacements"]={"arm9",0xFBFA4,0x8},
  ["tower.partners"]={"arm9",0xFBF70,0xA}, ["tower.sampleTrainers"]={80,0x12170,0x2C},
  ["tower.sampleHeaders"]={80,0x1219C,0x30}, ["tower.sampleMons"]={80,0x121CC,0x3B8},
  ["factory.points"]={80,0x11EF4,0xC}, ["factory.trades"]={80,0x12584,0x14},
  ["factory.trainers"]={80,0x12598,0x40}, ["factory.rentals100"]={80,0x125D8,0x50},
  ["factory.sets50"]={80,0x12628,0x50}, ["factory.sets100"]={80,0x12678,0x50},
  ["hall.points"]={80,0x11F1C,0x14}, ["hall.streakPoints"]={"arm9",0xFC22C,0x178},
  ["hall.matron"]={80,0x126C8,0xC}, ["hall.goldMatron"]={80,0x126D4,0x4}, ["hall.ivs"]={80,0x126D9,0x27},
  ["hall.ranks"]={80,0x12700,0x28}, ["hall.cellClasses"]={80,0x12728,0x90},
  ["hall.rankClasses"]={80,0x127B8,0xA0}, ["hall.classes"]={80,0x12858,0x258},
  ["hall.species"]={80,0x12AB0,0x3BA}, ["hall.types"]={80,0x12E6A,0x774}, ["hall.cells"]={80,0x135E0,0x14},
  ["castle.points"]={80,0x11F74,0xC}, ["castle.trainers"]={80,0x135F4,0x40},
  ["castle.healCosts"]={83,0x9FB8,0x6}, ["castle.rankCosts"]={83,0x9FE8,0x12},
  ["castle.items"]={83,0xA180,0x36}, ["castle.itemCosts"]={83,0xA1B6,0x36},
  ["castle.berries"]={83,0xA228,0x40}, ["castle.berryCosts"]={83,0xA268,0x40},
  ["arcade.points"]={80,0x1213C,0xC}, ["arcade.trainers"]={80,0x13634,0x40},
  ["arcade.rankPoints"]={80,0x11FBE,0xA}, ["arcade.streakFlags"]={84,0x1BA4,0x7},
  ["arcade.roundFlags"]={84,0x1C3C,0x20}, ["scratch.prizes"]={87,0x2A58,0x30},
  ["house.default"]={25,0x4DC,0x180},
  -- Pokeathlon
  ["pokeathlon.natures"]={"arm9",0xFF6B6,0x7D}, ["pokeathlon.records"]={"arm9",0xFF7B4,0x3DC},
  ["pokeathlon.juices"]={"arm9",0xF6902,0x28}, ["pokeathlon.flavors"]={"arm9",0xF68DE,0x23},
  ["pokeathlon.events"]={96,0x35034,0x28}, ["pokeathlon.eventSets"]={96,0x3505C,0x28},
  ["pokeathlon.targets"]={96,0x34F94,0x14}, ["pokeathlon.rankPoints"]={96,0x3809C,0x4},
  ["pokeathlon.rivals"]={96,0x358D4,0x7E8}, ["pokeathlon.medalScores"]={98,0xC38,0x28},
  ["pokeathlon.trophies"]={98,0xC60,0x28},
  -- Pokegear: phone, radio, map
  ["phone.calls"]={2,0xE104,0x4E}, ["phone.messages"]={"arm9",0x10847C,0x96},
  ["phone.scripts"]={101,0x1143C,0xAB0}, ["phone.greetings"]={101,0x11EEC,0x60},
  ["phone.generic"]={101,0x11F4C,0x1C20}, ["phone.friend"]={101,0x11020,0x49},
  ["phone.rematches"]={26,0x20C,0x2F4}, ["mom.berries"]={"arm9",0x108340,0x33},
  ["mom.gifts"]={"arm9",0x108374,0x36}, ["swarm.maps"]={"arm9",0x108F4C,0x50},
  ["radio.adverts"]={101,0x11390,0x6C}, ["radio.landmarks"]={101,0x11420,0x1C},
  ["gear.fly"]={101,0x10274,0x17A}, ["gear.places"]={101,0xFC32,0x640},
  -- Credits, cinematics and dungeon title cards
  ["credits.pages"]={76,0x16E8,0xAC}, ["credits.lines"]={76,0x1A34,0x7D8},
  ["credits.flips"]={76,0x15D4,0x14}, ["cinematic.arceus"]={106,0x17E0,0x1554},
  ["preview.cards"]={"arm9",0x10FAE8,0x5DC},
  -- Field
  ["field.maps"]={"arm9",0xF6BE0,0x32A0}, ["field.spawns"]={"arm9",0xF9E80,0x21C},
  ["field.hidden"]={"arm9",0xFA558,0x738}, ["field.music"]={"arm9",0xFE454,0x4E},
  ["field.trash"]={"arm9",0xFE82C,0x78}, ["field.boulders"]={1,0x21114,0x28},
  ["field.tutors"]={1,0x23AE0,0xD0}, ["field.fuchsiaWalls"]={4,0x384C,0x4B0},
  ["field.fossils"]={21,0x130,0x1C}, ["field.sizes"]={20,0x3B4,0x60},
  ["field.prizes"]={"arm9",0xFC1D8,0x4C}, ["field.archives"]={"arm9",0x10F210,0x42C},
  -- Items, seals and ribbons
  ["item.machines"]={"arm9",0x1000CC,0xC8}, ["item.archives"]={"arm9",0x100194,0x10C8},
  ["seal.data"]={"arm9",0x105F04,0x144}, ["seal.gifts"]={2,0xE1D4,0x27},
  ["ribbon.data"]={"arm9",0x105028,0x3C0},
  -- Battle
  ["ai.script"]={10,0x4C8C,0xA5BC}, ["ai.weights"]={10,0xF248,0x18}, ["ai.altPower"]={10,0xF260,0x18},
  ["ai.noDamage"]={10,0xF278,0x1C}, ["battle.types"]={12,0x353BC,0x150},
  ["battle.prizes"]={12,0x34C04,0x204}, ["battle.pickup"]={12,0x34B44,0x24},
  ["battle.pickupRare"]={12,0x34A4C,0x18}, ["battle.pickupOdds"]={12,0x3518C,0xC},
  ["battle.honeyOdds"]={12,0x35198,0xC}, ["battle.typeItems"]={12,0x3537A,0x42},
  ["battle.naturePower"]={12,0x34AF4,0x1A}, ["battle.camouflage"]={12,0x351A4,0xD},
  ["battle.moonBall"]={12,0x34B28,0x1C}, ["battle.ranges"]={12,0x36D8C,0xC0},
  ["battle.natures"]={"arm9",0xFF639,0x7D}, ["battle.flavors"]={"arm9",0xFF5BC,0x7D},
  ["battle.friendship"]={"arm9",0xFF524,0x1E},
  -- Wi-Fi Plaza
  ["plaza.phases"]={45,0x2AB48,0x14}, ["plaza.floats"]={45,0x2AB5C,0x24},
  ["plaza.looks"]={45,0x2ABA4,0x40}, ["plaza.types"]={45,0x2ACD4,0x14},
  ["plaza.persons"]={49,0x10E78,0x20}, ["plaza.cards"]={49,0x1108C,0x90},
  ["plaza.shifts"]={49,0x11274,0x8}, ["plaza.fronts"]={49,0x1127C,0xC},
  ["plaza.movers"]={49,0x11288,0x24}, ["plaza.props"]={49,0x112AC,0x8C},
  ["plaza.toys"]={49,0x11E10,0x6C}, ["plaza.neon"]={49,0x11FD8,0x8},
  ["plaza.lights"]={49,0x11FE0,0x3C}, ["plaza.alternate"]={49,0x1203C,0xE},
  ["plaza.finale"]={49,0x12064,0x18}, ["plaza.groups"]={49,0x12094,0x20},
  ["plaza.shown"]={49,0x120B4,0x11}, ["plaza.marks"]={49,0x120C8,0x3}, ["plaza.sets"]={49,0x1201C,0x1E},
  ["plaza.sounds"]={49,0x120DC,0x3C},
}

local members, loose = {}, {}
for i, path in ipairs(Tables.files) do loose[path] = i-1 end
for i, block in ipairs(Tables.blocks) do members[block[1]] = #Tables.files+i-1 end
Tables.count = #Tables.files+#Tables.blocks

-- Which member holds a loose file, or nil.
function Tables.file(path) return loose[path] end

local function block(overlay, version)
  local member = assert(members[overlay], "Not an imported overlay")
  return member, Tables.blocksFor(version)[member-#Tables.files+1]
end

-- Which member holds these bytes of an overlay, and where in it they start.
function Tables.locate(overlay, offset, size, version)
  local member, row = block(overlay, version)
  local from = offset-row[3]
  assert(from >= 0 and size >= 0 and from+size <= row[4], "Outside the imported tables")
  return member, from
end

-- The offset a pointer in a table stands for, for Cart:tableAt.
function Tables.offset(overlay, pointer, version)
  local _, row = block(overlay, version)
  local offset = pointer-row[2]
  assert(offset >= row[3] and offset < row[3]+row[4], "Pointer outside the imported tables")
  return offset
end

-- The last bytes of a program file, from offset `from`. It is packed with
-- Nintendo's backwards LZ (see Overlay.unpack), which starts at the end, so
-- only the part that is wanted has to be unpacked. `out` counts backwards from
-- the end of the file.
function Tables.tail(data, from)
  local r = Binary.reader(data)
  assert(r.size >= 8 and r.size <= limit, "Invalid program size")
  local growth, info = r.u32(r.size-4), r.u32(r.size-8)
  if growth == 0 then return r.sub(from, r.size-from) end
  local packed, footer = info%0x1000000, math.floor(info/0x1000000)
  local total, first = r.size+growth, r.size-packed
  assert(footer >= 8 and footer <= packed and first >= 0 and total <= limit
    and from >= first and from <= total, "Invalid program footer")
  local source, out, count, wanted = r.size-footer, {}, 0, total-from
  while count < wanted do
    source = source-1
    assert(source >= first, "Truncated program")
    local flags = data:byte(source+1)
    for _ = 1, 8 do
      if count >= wanted then break end
      if flags >= 128 then
        source = source-2
        assert(source >= first, "Truncated program")
        local low, high = data:byte(source+1, source+2)
        local offset = low+high%16*256+3
        assert(offset <= count, "Invalid program reference")
        for _ = 1, math.floor(high/16)+3 do
          count = count+1
          out[count] = out[count-offset]
        end
      else
        source, count = source-1, count+1
        assert(source >= first, "Truncated program")
        out[count] = data:sub(source+1, source+1)
      end
      flags = flags*2%256
    end
  end
  for i = count, wanted+1, -1 do out[i] = nil end
  for i = 1, math.floor(wanted/2) do out[i], out[wanted+1-i] = out[wanted+1-i], out[i] end
  return table.concat(out)
end

-- One block from the cartridge.
local function read(r, block)
  local id, base, from, size = block[1], block[2], block[3], block[4]
  if id == "arm9" then
    assert(r.u32(0x28) == base, "Invalid main program")
    -- Code for the fast memory follows the data, so stop before it.
    return Tables.tail(r.sub(r.u32(0x20), r.u32(0x2C)), from):sub(1, size)
  end
  local files, filesSize, list, listSize = r.u32(0x48), r.u32(0x4C), r.u32(0x50), r.u32(0x54)
  local row = list+id*32
  assert(id*32+32 <= listSize and r.u32(row) == id and r.u32(row+4) == base
    and r.u32(row+8) == from+size, "Unexpected overlay "..id)
  local file = r.u32(row+24)
  assert(file*8+8 <= filesSize, "Invalid overlay "..id)
  local first, last = r.u32(files+file*8), r.u32(files+file*8+4)
  local bytes = r.sub(first, last-first)
  return r.u8(row+31)%2 == 1 and Tables.tail(bytes, from) or bytes:sub(from+1)
end

local function word(n)
  return string.char(n%256, math.floor(n/256)%256, math.floor(n/65536)%256, math.floor(n/16777216))
end

-- The Nitro archive layout Narc.lua reads.
local function archive(list)
  local fat, at = {}, 0
  for i, bytes in ipairs(list) do
    fat[i] = word(at)..word(at+#bytes)
    at = at+#bytes
  end
  local sections = "BTAF"..word(12+#list*8)..word(#list)..table.concat(fat)
    .."BTNF"..word(16)..("\0"):rep(8).."GMIF"..word(8+at)..table.concat(list)
  return "NARC\254\255\0\1"..word(16+#sections).."\16\0\3\0"..sections
end

-- Everything above as one archive. `file` reads a cartridge file by its path.
function Tables.extract(rom, file, version)
  local r, list = Binary.reader(rom), {}
  for i, path in ipairs(Tables.files) do list[i] = (file(path)) end
  for _, block in ipairs(Tables.blocksFor(version)) do
    local bytes = read(r, block)
    assert(#bytes == block[4], "Invalid tables of "..block[1])
    list[#list+1] = bytes
  end
  return archive(list)
end

return Tables
