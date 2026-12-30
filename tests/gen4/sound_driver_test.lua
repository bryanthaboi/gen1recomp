-- The instructions of a sequence, played the way the DS sound driver does.
local Sequence = require("src.core.game4.audio.Sequence")
local S = require("tests.harness").suite("HeartGold sound driver")

local kinds
local function player(code, channels)
  local archive = {}
  function archive.sequence() return code, 0, 127, 64, channels end
  function archive.instrument(_, _, program, key)
    return {kind = kinds and kinds[program], wave = {[0]=1, 1, 1, 1, 1, size=4, loop=0, timer=4096},
      root = 60, pan = 0, attack = 127, decay = 127, sustain = 1, release = 127, key = key}
  end
  return Sequence.new(archive, 0)
end
-- Runs a number of ticks. At 120 beats a minute one takes two control steps.
local STEP = Sequence.rate / Sequence.control
local at
local function run(seq, steps, each)
  local l, r = {}, {}
  at = at or 0
  for _ = 1, steps do
    local count = math.floor((at + 1) * STEP) - math.floor(at * STEP)
    at = at + 1
    for i = 1, count do l[i], r[i] = 0, 0 end
    local more = seq:render(l, r, count)
    if each then each(seq, more) end
    if not more then return false end
  end
  return true
end
local function start(...) at = 0; return player(string.char(...)) end
-- The pitch of a voice in 64ths of a semitone above its instrument's own.
local function pitch(v) return math.floor(768 * math.log(v.increment * 8) / math.log(2) + 0.5) end
local function keys(code, ticks, channels)
  local out, last = {}, nil
  at = 0
  run(player(string.char(unpack(code)), channels), ticks * 2, function(seq)
    for _, v in ipairs(seq.voices) do
      if v.track and v ~= last then last = v; out[#out + 1] = v.key end
    end
  end)
  return out
end

-- Loops: 0xd4 marks the start, 0xfc goes back.
S.same(keys({0xc7,1, 0xd4,3, 60,127,2, 62,127,2, 0xfc, 64,127,2, 0xff}, 40), {60,62,60,62,60,62,64},
  "a passage plays three times")
S.same(keys({0xc7,1, 0xd4,2, 60,127,2, 0xd4,2, 62,127,2, 0xfc, 0xfc, 64,127,2, 0xff}, 40),
  {60,62,62,60,62,62,64}, "a loop within a loop")
local forever = start(0xc7,1, 0xd4,0, 60,127,2, 0xfc, 0xff)
S.check(run(forever, 200) and forever.looped and #forever.tracks[1].stack == 1, "no number: it never ends")
S.same(keys({0xc7,1, 0xfc, 0xfd, 60,127,2, 0xff}, 10), {60}, "an end without a start does nothing")

-- Portamento slides from the last key. 0xc9 sets that key and turns it on.
local slide = start(0xc7,1, 0xc9,72, 60,127,8, 0xff)
local heard = {}
run(slide, 16, function(seq) if seq.voices[1] then heard[#heard + 1] = pitch(seq.voices[1]) end end)
S.eq(heard[1], 768, "starts an octave higher")
S.eq(heard[9], 384, "half way after half of the note")
S.eq(heard[2], heard[1], "moves with the beat when it has no time of its own")
slide, heard = start(0xc7,1, 0xce,1, 0xcf,4, 60,127,48, 72,127,48, 0xff), {}
run(slide, 130, function(seq) heard[#heard + 1] = pitch(seq.voices[#seq.voices]) end)
S.eq(heard[1], 0, "the first note follows key 60")
S.eq(heard[97], 0, "the next one starts at its pitch")
S.eq(heard[97 + 3], 384, "and gets there in (4*4*768)/2048 steps")
S.eq(heard[97 + 6], 768, "whatever the length of the note")
S.same({keys({0xc7,1, 0xce,1, 60,127,2, 0xce,0, 72,127,2, 0xff}, 8), slide.tracks[1].lastKey}, {{60,72}, 72},
  "0xce turns it off again")
local bent = start(0xc7,1, 0xe3,128,0, 60,127,8, 0xff)
run(bent, 1)
S.eq(pitch(bent.voices[1]), 128, "0xe3 bends the start of every note")

-- Vibrato: 127 steps of the sine are nearly one semitone for a depth of 127.
local wobble, high = start(0xca,127, 0xcb,64, 60,127,96, 0xff), 0
run(wobble, 8, function(seq) high = math.max(high, pitch(seq.voices[1])) end)
S.eq(high, 63, "depth of the vibrato")

-- Tie: one voice takes the following notes without a new attack.
local tie = start(0xc7,1, 0xc8,1, 60,127,4, 67,127,4, 0xc8,0, 72,127,4, 0xff)
run(tie, 1)
local first = tie.voices[1]
run(tie, 9)
S.check(tie.voices[1] == first and first.key == 67 and #tie.voices == 1, "a tied note keeps its voice")
run(tie, 8)
S.check(tie.voices[#tie.voices].key == 72 and tie.voices[#tie.voices] ~= first, "until the tie ends")

-- The end of a track releases what still sounds.
local cut = start(0xc7,0, 60,127,96, 0x80,4, 0xff)
S.check(run(cut, 8) and #cut.voices == 1, "a long note")
S.check(not run(cut, 4), "stops with its track")
-- A note without a length waits for its sample to end.
local whole = start(0xc7,1, 60,127,0, 62,127,2, 0xff)
run(whole, 60)
S.check(#whole.voices == 1 and whole.voices[1].key == 60, "a note without a length holds its track")
whole.voices[1].inst.wave.loop = nil
run(whole, 3)
S.eq(whole.tracks[1].lastKey, 62, "and the next follows when it is over")

-- Variables, conditions and random numbers.
S.same(keys({0xc7,1, 0xb0,1,5,0, 0xb1,1,2,0, 0xb8,1,7,0, 0xa2,60,127,2, 0xb9,1,8,0, 0xa2,62,127,2, 64,127,2, 0xff}, 10),
  {60,64}, "a note under a condition")
local setting = start(0xb0,3,45,0, 0xa1,0xc1,3, 0xa1,0x81,9, 60,127,2, 0xff)
run(setting, 1)
S.same({setting.tracks[1].volume, setting.tracks[1].program}, {45, 65535}, "values from variables, -1 at first")
local spread = {}
at = 0
run(player(string.char(0xc7,1, 0xd4,0, 0xa0,60,127,2,0,5,0, 0xfc)), 400, function(seq)
  spread[seq.tracks[1].wait] = true
end)
S.check(spread[5] and not spread[6], "a random length keeps its limits")

-- Channels: the player's own, by instrument and importance.
local chord = {0xc7,0}
for i = 1, 6 do for _, b in ipairs({59 + i, 127, 10}) do chord[#chord + 1] = b end end
chord[#chord + 1], chord[#chord + 2], chord[#chord + 3] = 0x80, 20, 0xff
local few = player(string.char(unpack(chord)), 0xd800)
at = 0
run(few, 1)
S.eq(#few.voices, 4, "a sound effect has four channels")
kinds = {[1] = 2, [2] = 3}
local noise = player(string.char(0xc7,0, 0x81,2, 60,127,10, 61,127,10, 0x80,20, 0xff), 0xa7fe)
run(noise, 1)
S.check(#noise.voices == 1 and noise.voices[1].channel == 15 and noise.voices[1].key == 61, "music has one for noise")
noise = player(string.char(0xc7,0, 0x81,2, 0xc6,80, 60,127,10, 0xc6,20, 61,127,10, 0x80,20, 0xff), 0xa7fe)
run(noise, 1)
S.eq(noise.voices[1].key, 60, "a less important note stays silent")
local square = player(string.char(0xc7,0, 0x81,1, 60,127,10, 0x80,20, 0xff), 0x00ff)
run(square, 1)
S.eq(#square.voices, 0, "a square wave needs one of channels 8 to 13")
kinds = nil

local path = os.getenv("HEARTGOLD_ROM")
if path and path ~= "" then
  local f = assert(io.open(path, "rb"))
  local cart = require("src.import.gen4.Cart").open(f:read("*a"))
  f:close()
  local archive = require("src.core.game4.audio.Archive").new(cart:readSound())
  local l, r = {}, {}
  local function play(id, seconds)
    local seq = Sequence.new(archive, id)
    for _ = 1, seconds * 32 do
      for i = 1, 1000 do l[i], r[i] = 0, 0 end
      if not seq:render(l, r, 1000) then break end
    end
    return seq
  end
  local safari = play(1353, 75)
  S.check(safari.looped and #safari.voices > 0, "the Safari Zone's other song goes round")
  -- What the original writes to the sound chip in Cherrygrove City after five
  -- seconds: channel, volume, divider, place and timer of the notes that begin.
  local city = Sequence.new(archive, 1019)
  at = 0
  run(city, 978)
  local notes = {}
  for _, v in ipairs(city.voices) do
    if v.age == 1 then
      local place = v.right / (v.left + v.right) * 128
      notes[#notes + 1] = table.concat({v.channel, v.loud, math.floor(place + 0.5), 65536 - 512 / v.increment}, " ")
    end
  end
  table.sort(notes)
  S.same(notes, {"13 432 103 64969", "15 840 56 64821", "4 404 40 64968", "5 512 64 64829", "7 656 13 64968",
    "9 95 82 41548"}, "the notes of a chord")
  local bad = {}
  for id = 1000, 2377 do
    if pcall(archive.sequence, archive, id) and not pcall(play, id, id < 1361 and 4 or 1) then bad[#bad + 1] = id end
  end
  S.same(bad, {}, "every sequence of the cartridge plays")
  local _, _, _, priority, channels = archive:sequence(1799)
  S.same({priority, channels}, {104, 0xd800}, "importance and channels of a battle sound")
end
S.finish()
