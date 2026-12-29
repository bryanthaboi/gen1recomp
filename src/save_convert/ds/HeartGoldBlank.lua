local Crypt = require("src.save_convert.ds.Crypt")
local Cart = require("src.import.gen4.Cart")
local HeartGoldImage = require("src.save_convert.ds.HeartGoldImage")
local Letters = require("src.save_convert.ds.HeartGoldMail")
local Mon = require("src.save_convert.ds.Mon")
local HeartGoldBlank = {}

local EOS, NONE = 0xFFFF, 0xFFFFFFFF
local ENGLISH = 2
local EPOCH = 946684800

local function names(v, at, count, stride)
  for i = 0, count - 1 do v:put16(at + i * stride, EOS) end
end

local mons = {}
function HeartGoldBlank.mon(size)
  mons[size] = mons[size] or Mon.pack(("\0"):rep(size))
  return mons[size]
end

function HeartGoldBlank.mail(v, at, cart) v:set(at, Letters.blank(cart)) end

-- src/math_util.c:76
local function scramble(seed)
  local low = seed % 65536
  return (((seed - low) / 65536 * 0x8965 + low * 0x6C07) % 65536 * 65536 + low * 0x8965 + 1) % 4294967296
end

local fill = {}

-- src/sav_system_info.c:15
function fill.SYSINFO(v, p, now)
  local date = os.date("!*t", now)
  v:put32(0x10, 1)
  for i, value in ipairs({ date.year - 2000, date.month, date.day, date.wday - 1, date.hour, date.min, date.sec,
    math.floor((now - EPOCH) / 86400) }) do v:put32(0x10 + i * 4, value) end
  v:put32(0x34, now - EPOCH)
end

-- src/player_data.c:9
function fill.PLAYERDATA(v, p, now, cart)
  v:put16(0, 1)
  names(v, 4, 1, 16)
  v:put8(0x1D, ENGLISH)
  v:put8(0x20, Cart.gameVersionId(cart))
end

-- src/party.c:29
function fill.PARTY(v)
  v:put32(0, 6)
  for i = 0, 5 do v:set(8 + i * 236, HeartGoldBlank.mon(236)) end
end

-- src/save_local_field_data.c:46
function fill.FIELD(v)
  v:put16(0x68, 1)
  v:put8(0x6A, 4)
end

-- src/pokedex.c:517
function fill.POKEDEX(v)
  v:put32(0, 0xBEEFCAFE)
  v:put8(0x43, 0xFF)
  v:put8(0x83, 0xFF)
  v:fill(0x108, 4 + 56, 0xFF)
  v:fill(0x338, 7, 0xFF)
end

-- src/daycare.c:9
function fill.DAYCARE(v)
  for i = 0, 1 do v:set(i * 0xEC, HeartGoldBlank.mon(136)) end
end

-- src/save_misc.c:29
function fill.MISC(v, p, now)
  local date = os.date("!*t", now)
  for i = 0, 127 do v:put16(i * 4, 0x0101) end
  for i, value in ipairs({ date.year - 2000, date.month, date.day, date.wday - 1, date.hour, date.min, date.sec }) do
    v:put32(0x22C + i * 4, value)
  end
  v:fill(0x270, 8, 0xFF)
  v:fill(0x280, 8, 0xFF)
  v:put16(0x2A0, 4)
  v:put16(0x2A4, 0x0501)
  v:put16(0x2A6, EOS)
  v:fill(0x2A8, 40, 0xFF)
end

-- src/save_fashion.c:227
function fill.DRESSUP(v)
  for i = 0, 10 do v:put32(i * 0x74, 0x1234) end
  for i = 0, 4 do v:put32(0x4FC + i * 0x98, 0x1234) end
  v:fill(0x81C, 18, 18)
end

-- src/mail.c:275
function fill.MAILBOX(v, p, now, cart) for i = 0, 19 do HeartGoldBlank.mail(v, i * 0x38, cart) end end

-- src/friend_group.c:21
function fill.FRIENDGROUP(v, p, now)
  names(v, 0, 6, 0x2C)
  names(v, 0x10, 6, 0x2C)
  v:put32(0x50, now)
  v:put32(0x54, scramble(now))
end

-- src/save_trainer_card.c:9
function fill.TRAINERCARD(v) for i = 0, 7 do v:put32(i * 4, 0x8C) end end

-- src/game_stats.c:221
function fill.GAMESTATS(v) v:set(8, Crypt.stream(v:sub(8, 436), 0)) end

-- src/frontier_save.c:14
function fill.FRONTIER(v, p, now)
  v:put32(0x958, now)
  v:put8(0x957, 1)
  for i, line in ipairs({ { 0, 0, 0x459 }, { 1, 0, 0x473 }, { 2, 0, 0x57B }, { 1, 4, 0x453 } }) do
    local at = 0xABC + (i - 1) * 8
    for j = 1, 3 do v:put16(at + (j - 1) * 2, line[j]) end
    v:put16(at + 6, EOS)
  end
end

-- src/roamer.c:13
function fill.ROAMER(v, p, now)
  v:put32(0, now)
  v:put32(4, now)
end

-- src/save_rankings.c:95
function fill.RANKINGS(v) for i = 0, 155 do v:fill(8 + i * 24, 16, 0xFF) end end

-- src/friend_roster.c:41
function fill.FRIENDROSTER(v)
  for i = 0, 31 do
    v:put16(0x1C0 + i * 0x38, EOS)
    v:put16(0x1D0 + i * 0x38, EOS)
    v:put8(0x1EE + i * 0x38, 2)
  end
end

-- src/easy_chat.c:176
function fill.EASYCHAT(v) v:put8(0, 2) end

-- src/save_wii_message.c:14
function fill.WII(v) v:put8(0x34, 1) end

-- src/save_plaza_survey.c:17
function fill.PLAZA(v) v:put32(0, NONE) end

-- src/save_pokegear.c:30
function fill.POKEGEAR(v)
  v:put8(0, 3)
  v:put8(2, 128)
  v:put8(3, 128)
  for i = 0, 74 do v:put8(0x4B8 + i * 4, 4) end
  v:put8(0x5FE, 7)
  v:fill(0x60C, 75, 0xFF)
end

-- src/save_palpad.c:15
function fill.PALPAD(v) names(v, 0, 16, 0x88) end

-- src/safari_zone.c:11
local areas = { [0] = { 0, 7, 1, 5, 3, 6 }, { 1, 8, 5, 6, 3, 7 }, { 5, 9, 6, 7, 3, 8 }, { 6, 10, 7, 8, 3, 9 },
  { 7, 2, 8, 9, 3, 10 }, { 8, 0, 9, 10, 3, 2 }, { 9, 1, 10, 2, 3, 0 }, { 10, 5, 2, 0, 3, 1 },
  { 2, 6, 0, 1, 3, 5 }, { 0, 2, 5, 7, 3, 9 } }
function fill.SAFARI(v, p, now, cart)
  for i, area in ipairs(areas[(p.trainerId or 0) % 10]) do v:put8((i - 1) * 0x7A, area) end
  v:put8(0x5E2, 2)
  v:put8(0x5E3, Cart.gameVersionId(cart))
  v:fill(0x5E8, 16, 0xFF)
end

-- src/photo_album.c:17
function fill.PHOTO(v) for i = 0, 35 do v:fill(0xC + i * 0x84, 40, 0xFF) end end

-- src/pokeathlon/pokeathlon_save.c:7
function fill.POKEATHLON(v)
  for i = 0, 9 do
    for j = 0, 4 do
      v:put16(0x2CC + i * 0x2C + j * 8, EOS)
      v:put16(0x484 + i * 0xA4 + j * 8, EOS)
    end
  end
end

-- src/apricorn_box.c:86
function fill.APRICORN(v) for i = 0, 2 do v:fill(0x28 + i * 0x20, 16, 0xFF) end end

-- src/pokewalker.c:15
function fill.POKEWALKER(v) v:put32(0x130, 3) end

-- src/save_trainer_house.c:17
function fill.TRAINERHOUSE(v)
  for i = 0, 9 do
    v:fill(i * 0x180 + 8, 16, 0xFF)
    for j = 0, 5 do v:fill(i * 0x180 + 0x54 + j * 0x38, 20, 0xFF) end
  end
end

-- src/pokemon_storage_system.c:15
function fill.PC(v)
  for box = 0, 17 do
    for slot = 0, 29 do v:set(box * 0x1000 + slot * 136, HeartGoldBlank.mon(136)) end
  end
end

function HeartGoldBlank.new(p, now, cart)
  local image = HeartGoldImage.new()
  for name, run in pairs(fill) do run(image:chunk(name), p, now, cart or p) end
  return image
end

return HeartGoldBlank
