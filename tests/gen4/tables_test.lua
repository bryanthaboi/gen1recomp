-- The tables beside the program's code: the packed form, and with the
-- player's own ROM what they hold.
-- HEARTGOLD_ROM=/path/to/your.nds luajit tests/gen4/tables_test.lua
package.path = "./?.lua;./?/init.lua;" .. package.path
local T = require("tests.harness").suite("HeartGold program tables")
local Cart = require("src.import.gen4.Cart")
local Tables = require("src.import.gen4.Tables")
local TrainerAI = require("src.import.gen4.TrainerAI")
local Overlay = require("src.import.gen4.Overlay")
local Binary = require("src.import.gen5.Binary")

local function word(n)
  return string.char(n%256, math.floor(n/256)%256, math.floor(n/65536)%256, math.floor(n/16777216)%256)
end

-- An invented packed file. Its packed part is read from the end: a byte whose
-- bits say what follows, five plain bytes, then a copy of eighteen bytes from
-- three bytes further on.
local stream = string.char(0, 0xF0).."cdxyz"..string.char(4)
local file = "ab"..stream..word(#stream+8+8*0x1000000)..word(7)
local whole = Overlay.unpack(file)
T.eq(whole, "ab"..("cdx"):rep(6).."cdxyz", "the invented file unpacks")
for from = 2, #whole do
  T.eq(Tables.tail(file, from), whole:sub(from+1), "its bytes from "..from)
end
T.raises(function() Tables.tail(file, #whole+1) end, "Invalid", "past the end")
T.raises(function() Tables.tail(file, 1) end, "Invalid", "in the part that is not packed")
T.raises(function() Tables.tail(("x"):rep(8)..word(100)..word(1), 0) end, "Invalid", "a damaged footer")
T.eq(Tables.tail("plain"..word(0)..word(0), 2), "ain"..word(0)..word(0), "a file that is not packed")

-- Every name lies in a block, and no block is listed twice.
local ids = {}
for _, block in ipairs(Tables.blocks) do
  T.check(not ids[block[1]] and block[4] > 0, "block "..block[1])
  ids[block[1]] = true
end
for name, row in pairs(Tables.names) do
  T.check(pcall(Tables.locate, row[1], row[2], row[3]), name.." is imported")
end
T.raises(function() Tables.locate(0, 0, 1) end, "Not an imported", "an overlay that is left out")
T.raises(function() Tables.locate(122, 0, 1) end, "Outside", "code")
T.raises(function() Tables.offset(122, 0) end, "Pointer", "a foreign pointer")
T.raises(function() TrainerAI.parse("short") end, "Invalid", "a short AI script")
T.raises(function() TrainerAI.parse(("\0"):rep(TrainerAI.count*4)) end, "Invalid", "an AI entry of zero")

local path = os.getenv("HEARTGOLD_ROM")
if not path or path == "" then T.finish() return end
local handle = assert(io.open(path, "rb"))
local rom = handle:read("*a")
handle:close()
local cart = Cart.open(rom)
T.eq(cart:archive(Cart.tables).count, Tables.count, "one member per file and block")

-- The short way to unpack gives what the full one does.
for _, block in ipairs(Tables.blocks) do
  if block[1] ~= "arm9" then
    local whole, base = Overlay.read(rom, block[1])
    T.eq(base, block[2], "address of overlay "..block[1])
    T.check(cart:tableAt(block[1], block[3], block[4]) == whole:sub(block[3]+1), "data of overlay "..block[1])
  end
end

local function reader(name) return Binary.reader(cart:table(name)) end
local r = reader("safari.areaSets")
for set = 0, 9 do
  local used, count = {}, 0
  for i = 0, 5 do
    local area = r.u8(set*6+i)
    if area < 12 and not used[area] then used[area], count = true, count+1 end
  end
  T.eq(count, 6, "six different Safari areas in set "..set)
end
r = reader("safari.objects")
for i = 0, 23 do T.check(r.u8(i*3) > 0 and r.u8(i*3+2) <= 4, "Safari object "..i) end
r = reader("safari.catchStages")
for i = 0, 12 do T.check(r.u8(i*2) >= 10 and r.u8(i*2+1) >= 10, "Safari catch stage "..i) end
r = reader("voltorb.boards")
for i = 0, 79 do
  local voltorbs, twos, threes = r.u8(i*4), r.u8(i*4+1), r.u8(i*4+2)
  T.check(voltorbs >= 6 and voltorbs <= 13 and twos+threes > 0 and voltorbs+twos+threes <= 25, "Voltorb Flip board "..i)
end
r = reader("voltorb.boardOdds")
-- Rising percentages, from the row of level 8 down to that of level 1.
for row = 0, 7 do T.eq(r.u8(row*80+79-row*10), 100, "the ten boards of level "..8-row) end
r = reader("credits.lines")
local last = 0
for i = 0, 250 do
  local page = r.u16(i*8)
  T.check(page >= last and page < 43 and r.u8(i*8+3) < 192, "credits line "..i)
  last = page
end
r = reader("credits.pages")
last = 0
for i = 0, 42 do
  T.check(r.u16(i*4) >= last, "credits page "..i.." comes after the one before")
  last = r.u16(i*4)
end
r = reader("mom.gifts")
for i = 0, 8 do T.check(r.u16(i*6) > 0 and r.u16(i*6) < 537 and r.u16(i*6+4) > 0, "gift from Mom "..i) end
r = reader("phone.messages")
T.eq(r.u16(0), 664, "Mom's phone messages")
for i = 0, 74 do T.check(r.u16(i*2) < cart:archive("a/0/2/7").count, "phone messages of contact "..i) end
r = reader("item.archives")
for i = 1, 536 do T.check(r.u16(i*8) < cart:archive("a/0/1/7").count and r.u16(i*8+2) < cart:archive("a/0/1/8").count,
  "archive members of item "..i) end
r = reader("field.maps")
for id = 0, 539 do
  T.check(r.u8(id*24+1) < cart:archive("a/0/4/2").count and r.u16(id*24+4) < cart:archive("a/0/4/1").count
    and r.u16(id*24+16) < cart:archive("a/0/3/2").count, "map header "..id)
end
r = reader("preview.cards")
for i = 0, 24 do
  for k = 0, 11 do T.check(r.u32(i*60+8+k*4) < cart:archive("a/1/5/0").count, "title card "..i) end
end
r = reader("hall.species")
for i = 0, 476 do T.check(r.u16(i*2) >= 1 and r.u16(i*2) <= 493, "Battle Hall species "..i) end
r = reader("house.default")
T.eq(r.size, 0x180, "the Trainer House's default team")
-- Pointers lead back into the same block.
r = reader("field.archives")
for i = 0, 266 do
  local at = Tables.offset("arm9", r.u32(i*4))
  local name = cart:tableAt("arm9", at, 20):match("^[^%z]+")
  T.check(name:match("^a/%d/%d/%d$") or name:match("^pbr/%w+%.narc$") or name:match("^pbr/dp_height"), "archive name "..name)
end

local ai = cart:trainerAI()
T.eq(#ai.words+1, 10607, "words of the trainer AI script")
T.eq(ai.entries[0], 32, "the first part follows the list")
T.eq(ai, cart:trainerAI(), "parsed once")
local commands = 0
for flag = 0, 31 do if ai.words[ai.entries[flag]] < 109 then commands = commands+1 end end
T.eq(commands, 32, "every part starts with a command")
T.finish()
