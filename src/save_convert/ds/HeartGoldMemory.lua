local HeartGoldMemory = {}
local floor, min = math.floor, math.min
local EPOCH, NONE, WORD = 946684800, 0xFF, 0xFFFF

local function stamp(v, at)
  local year, month = v:u32(at), v:u32(at + 4)
  if year > 99 or month < 1 or month > 12 then return end
  return os.time({ year = 2000 + year, month = month, day = v:u32(at + 8), hour = v:u32(at + 16),
    min = v:u32(at + 20), sec = v:u32(at + 24) })
end

local function putStamp(v, at, time)
  if stamp(v, at) == time then return end
  local date = os.date("*t", time)
  for i, value in ipairs({ date.year - 2000, date.month, date.day, date.wday - 1, date.hour, date.min, date.sec }) do
    v:put32(at + i * 4 - 4, value)
  end
  return date
end

-- src/sav_system_info.c:15
local function sinceEpoch(date)
  return os.time({ year = date.year, month = date.month, day = date.day, hour = 12 })
end
local FIRST = os.time({ year = 2000, month = 1, day = 1, hour = 12 })

-- include/sav_system_info.h:8
HeartGoldMemory.SYSINFO = {
  read = function(v, p)
    local now = v:u32(0x10) ~= 0 and stamp(v, 0x14)
    if now then p.clock, p.day = now, os.date("%Y%m%d", now) end
    if v:u32(0x3C) > 0 then p.debut = os.date("!%Y-%m-%d %H:%M", EPOCH + v:u32(0x3C)) end
  end,
  write = function(v, p)
    local date = putStamp(v, 0x14, p.clock or os.time())
    if date then v:put32(0x30, floor((sinceEpoch(date) - FIRST) / 86400 + 0.5)) end
    local year, month, day, hour, minute = tostring(p.debut):match("^(%d+)-(%d+)-(%d+) (%d+):(%d+)$")
    if year and p.debut ~= os.date("!%Y-%m-%d %H:%M", EPOCH + v:u32(0x3C)) then
      local noon = sinceEpoch({ year = tonumber(year), month = tonumber(month), day = tonumber(day) })
      local days = floor((noon - FIRST) / 86400 + 0.5)
      v:put32(0x3C, days * 86400 + tonumber(hour) * 3600 + tonumber(minute) * 60)
      v:put32(0x40, 0)
    end
  end,
}

local POT = { berry = 0, stage = 1, regrown = 8, water = 9, health = 10, mulch = 11 }
local POT16 = { minutes = 2, drain = 4, yield = 6 }
local TOP = { berry = 64, stage = 5, water = 100, health = 5, mulch = 4 }
local CALLERS = { [0] = { 0, 4 }, { 4, 2 }, { 6, 2 } }
local ECRUTEAK, VERMILION, VIOLET, AZALEA, BLACKTHORN, CIANWOOD = 1, 3, 4, 5, 6, 2

local gyms = {
  [ECRUTEAK] = { map = 80,
    read = function(v, p)
      p.ecruteakGym = { out = {} }
      for i = 1, 4 do p.ecruteakGym.out[i] = v:u8(0x24F + i) ~= 0 end
    end,
    write = function(v, p)
      for i = 1, 4 do v:put8(0x24F + i, p.ecruteakGym and p.ecruteakGym.out[i] and 1 or 0) end
    end },
  [CIANWOOD] = { map = 139,
    read = function(v, p) p.vars[tostring(0x4000)] = v:u32(0x250) ~= 0 and 1 or 0 end,
    write = function(v, p) v:put32(0x250, p.vars[tostring(0x4000)] == 1 and 1 or 0) end },
  [VERMILION] = { map = 365,
    read = function(v, p)
      p.vermilionGym = { first = min(14, v:u8(0x250)), second = min(14, v:u8(0x251)),
        open = min(1, v:u8(0x252)) + min(1, v:u8(0x253)) }
    end,
    write = function(v, p)
      local gym = p.vermilionGym
      if not gym then return end
      v:put8(0x250, gym.first)
      v:put8(0x251, gym.second)
      v:put8(0x252, gym.open > 0 and 1 or 0)
      v:put8(0x253, gym.open > 1 and 1 or 0)
    end,
    fresh = function(p)
      local gym = p.vermilionGym
      return not gym or gym.open == 0 or require("src.core.game4.Profile").hasBadge(p, 10)
    end },
  [VIOLET] = { map = 135,
    read = function(v, p) p.liftUp = v:u32(0x250) ~= 0 end,
    write = function(v, p) v:put32(0x250, p.liftUp and 1 or 0) end,
    fresh = function(p) return not p.liftUp end },
  [AZALEA] = { map = 180,
    read = function(v, p)
      p.azaleaGym = { spiders = {}, switches = v:u32(0x254) }
      for i = 1, 4 do p.azaleaGym.spiders[i] = v:u8(0x24F + i) end
    end,
    write = function(v, p)
      local gym = p.azaleaGym
      if not gym then return end
      for i = 1, 4 do v:put8(0x24F + i, gym.spiders[i]) end
      v:put32(0x254, gym.switches)
    end,
    fresh = function(p)
      local gym = p.azaleaGym
      return not gym or gym.switches == 0 and table.concat(gym.spiders, ",") == "0,1,2,7"
    end },
  [BLACKTHORN] = { map = 141,
    read = function(v, p)
      p.blackthornGym = {}
      for i = 1, 3 do
        p.blackthornGym[i] = { x = v:u16(0x24E + i * 2), z = v:u16(0x254 + i * 2), turn = v:u8(0x25B + i) }
      end
    end,
    write = function(v, p)
      for i, at in ipairs(p.blackthornGym or {}) do
        v:put16(0x24E + i * 2, at.x)
        v:put16(0x254 + i * 2, at.z)
        v:put8(0x25B + i, at.turn)
      end
    end,
    fresh = function(p)
      local gym = p.blackthornGym
      if not gym then return true end
      for i, at in ipairs({ { 13, 75, 0 }, { 9, 58, 1 }, { 14, 32, 0 } }) do
        if gym[i].x ~= at[1] or gym[i].z ~= at[2] or gym[i].turn ~= at[3] then return false end
      end
      return true
    end },
}

function HeartGoldMemory.stranded(p)
  for _, gym in pairs(gyms) do if gym.map == p.map and gym.fresh and not gym.fresh(p) then return true end end
  return false
end

-- include/save_misc_data.h:40
HeartGoldMemory.MISC = {
  read = function(v, p, ctx)
    p.trees = {}
    for key, index in pairs(ctx.trees()) do if v:u8(index * 4) == 0 then p.trees[key] = p.day end end
    local pots = {}
    for i = 1, 4 do
      local at, pot = 0x1F4 + i * 12, {}
      for name, offset in pairs(POT) do pot[name] = min(TOP[name] or 255, v:u8(at + offset)) end
      for name, offset in pairs(POT16) do pot[name] = v:u16(at + offset) end
      if pot.stage > 0 or pot.mulch > 0 then
        pot.berry = math.max(1, pot.berry)
        pots[tostring(i)] = pot
      end
    end
    if next(pots) then p.berryPots = { pots = pots, time = stamp(v, 0x230) } end
    local gym = gyms[v:u32(0x24C)]
    if gym and gym.map == p.map then gym.read(v, p) end
    local recent = {}
    for group, part in pairs(CALLERS) do
      local list = {}
      for i = 0, part[2] - 1 do
        local id = v:u8(0x280 + part[1] + i)
        if id < 75 then list[#list + 1] = id end
      end
      if list[1] then recent[tostring(group)] = list end
    end
    if next(recent) then ctx.phone().recent = recent end
    if v:u16(0x298) > 0 then
      p.favourite = { species = min(493, v:u16(0x298)), form = v:u8(0x29A) % 128, egg = v:u8(0x29A) >= 128 }
    end
    p.recorder = { scheme = min(require("src.core.game4.recorder.Save").schemes - 1, floor(v:u8(0x29B) / 2) % 16) }
    if v:u16(0x2A0) <= 4 then
      p.greeting = { bank = v:u16(0x2A0), number = v:u16(0x2A2), words = { v:u16(0x2A4), v:u16(0x2A6) } }
    end
  end,
  write = function(v, p, ctx)
    for key, index in pairs(ctx.trees()) do
      local picked = p.trees and p.trees[key] ~= nil and p.trees[key] == p.day
      if picked ~= (v:u8(index * 4) == 0) then v:put16(index * 4, picked and 0 or 0x0101) end
    end
    local pots = p.berryPots and p.berryPots.pots or {}
    for i = 1, 4 do
      local at, pot = 0x1F4 + i * 12, pots[tostring(i)]
      if pot then
        for name, offset in pairs(POT) do
          local value = min(255, pot[name] or 0)
          if name ~= "berry" or (pot.stage or 0) > 0 then v:put8(at + offset, value) end
        end
        for name, offset in pairs(POT16) do v:put16(at + offset, min(65535, pot[name] or 0)) end
      elseif v:u8(at + 1) > 0 or v:u8(at + 11) > 0 then v:fill(at, 12) end
    end
    if p.berryPots and p.berryPots.time then putStamp(v, 0x230, p.berryPots.time) end
    if ctx.still then
      local gym = gyms[v:u32(0x24C)]
      if gym and gym.map == p.map then gym.write(v, p) end
    else v:fill(0x24C, 36) end
    local recent = p.phone and p.phone.recent or {}
    for group, part in pairs(CALLERS) do
      for i = 1, part[2] do v:put8(0x27F + part[1] + i, recent[tostring(group)] and recent[tostring(group)][i] or NONE) end
    end
    local favourite = p.favourite
    if favourite then
      v:put16(0x298, favourite.species)
      v:put8(0x29A, (favourite.form or 0) % 128 + (favourite.egg and 128 or 0))
    end
    local kept = v:u8(0x29B)
    v:put8(0x29B, kept - floor(kept / 2) % 16 * 2 + (p.recorder and p.recorder.scheme or 0) * 2)
    if p.greeting then
      v:put16(0x2A0, p.greeting.bank)
      v:put16(0x2A2, p.greeting.number)
      for i = 1, 2 do v:put16(0x2A2 + i * 2, p.greeting.words and p.greeting.words[i] or WORD) end
    end
  end,
}

-- include/easy_chat.h:16
HeartGoldMemory.EASYCHAT = {
  read = function(v, p)
    p.sayings = {}
    for i = 0, 31 do if v:flag(4, i) then p.sayings[#p.sayings + 1] = i end end
  end,
  write = function(v, p)
    local known = {}
    for _, saying in ipairs(p.sayings or {}) do known[saying] = true end
    for i = 0, 31 do v:putFlag(4, i, known[i] == true) end
  end,
}

-- include/save_pokegear.h:21
function HeartGoldMemory.readPhone(v, p, ctx)
  local seeking, gifts, given, queue, areas = {}, {}, {}, {}, {}
  for id = 0, 74 do
    local at = 0x4B8 + id * 4
    if v:flag(at, 0) then seeking[tostring(id)] = true end
    if v:flag(at, 1) and v:u16(at + 2) > 0 then gifts[tostring(id)] = v:u16(at + 2) end
  end
  for i = 0, 4 do
    if v:u16(0x5E6 + i * 4) > 0 then queue[#queue + 1] = { v:u16(0x5E4 + i * 4), v:u16(0x5E6 + i * 4) } end
  end
  for i = 0, 8 do if v:flag(0x5FC, i) then given[tostring(i)] = true end end
  for i = 0, min(6, v:u8(0x5FF)) - 1 do areas[i + 1] = min(11, v:u8(0x600 + i)) end
  local wait, active = v:u8(0x5FE) % 128, v:u8(0x5FE) >= 128
  if next(seeking) then ctx.phone().seeking = seeking end
  if next(gifts) then ctx.phone().gifts = gifts end
  if next(given) or queue[1] then ctx.phone().mom = { given = given, queue = queue } end
  if areas[1] then ctx.phone().areas = areas end
  if wait ~= 7 or active then ctx.phone().kenji = { wait = wait, active = active or nil } end
  p.mapMarks = {}
  for i = 0, 99 do
    local at = 8 + i * 12
    local map, entry = v:u16(at), { icons = {}, words = {} }
    for slot = 1, 4 do
      local icon, word = v:bits(at + 2, slot * 4 - 4, 4), v:u16(at + 2 + slot * 2)
      if icon < 8 then entry.icons[tostring(slot)] = icon end
      if word < WORD then entry.words[tostring(slot)] = word end
    end
    if map > 0 and (next(entry.icons) or next(entry.words)) then p.mapMarks[tostring(map)] = entry end
  end
end

local function putMark(v, at, map, entry)
  v:put16(at, map)
  for slot = 1, 4 do
    v:putBits(at + 2, slot * 4 - 4, 4, entry and entry.icons[tostring(slot)] or 15)
    v:put16(at + 2 + slot * 2, entry and entry.words[tostring(slot)] or WORD)
  end
end

function HeartGoldMemory.writePhone(v, p)
  local phone = p.phone or {}
  for id = 0, 74 do
    local at, gift = 0x4B8 + id * 4, phone.gifts and phone.gifts[tostring(id)]
    v:putFlag(at, 0, phone.seeking ~= nil and phone.seeking[tostring(id)] == true)
    if gift or v:flag(at, 1) then
      v:putFlag(at, 1, gift ~= nil)
      v:put16(at + 2, gift or 0)
    end
  end
  local mom, kenji, areas = phone.mom or {}, phone.kenji or {}, phone.areas or {}
  for i = 0, 4 do
    local parcel = mom.queue and mom.queue[i + 1]
    v:put16(0x5E4 + i * 4, parcel and parcel[1] or 0)
    v:put16(0x5E6 + i * 4, parcel and parcel[2] or 0)
  end
  for i = 0, 8 do v:putFlag(0x5FC, i, mom.given ~= nil and mom.given[tostring(i)] == true) end
  v:put8(0x5FE, min(127, kenji.wait or 7) + (kenji.active and 128 or 0))
  if #areas > 0 or v:u8(0x5FF) > 0 then
    v:put8(0x5FF, min(6, #areas))
    for i = 1, min(6, #areas) do v:put8(0x5FF + i, areas[i]) end
  end
  local kept, free = {}, {}
  for i = 0, 99 do
    local at = 8 + i * 12
    local map = v:u16(at)
    local entry = map > 0 and not kept[map] and p.mapMarks and p.mapMarks[tostring(map)]
    if entry then
      kept[map] = true
      putMark(v, at, map, entry)
    else
      if map > 0 then putMark(v, at, 0) end
      free[#free + 1] = at
    end
  end
  local rest = {}
  for map in pairs(p.mapMarks or {}) do if not kept[tonumber(map)] then rest[#rest + 1] = tonumber(map) end end
  table.sort(rest)
  for i, map in ipairs(rest) do if free[i] then putMark(v, free[i], map, p.mapMarks[tostring(map)]) end end
end

-- include/apricorn_internal.h:55
function HeartGoldMemory.readJuice(v, p)
  local queue, flavors = {}, {}
  for i = 0, 4 do
    local color = v:bits(10, i * 3, 3)
    if color > 0 then queue[#queue + 1] = color - 1 end
  end
  for i = 1, 5 do flavors[i] = min(63, v:u8(14 + i)) end
  local servings, word = min(3, v:u8(9)), v:u32(28)
  if servings == 0 and not queue[1] and word == 0 then return end
  p.aprijuice = { servings = servings, queue = queue, since = min(999999999, v:u32(20)), aged = min(999999999, v:u32(24)),
    progress = min(999999999, word % 2 ^ 30), news = floor(word / 2 ^ 30), mildness = v:u8(14), flavors = flavors }
end

function HeartGoldMemory.writeJuice(v, p)
  local juice = p.aprijuice
  if not juice then return end
  v:put8(9, juice.servings)
  for i = 0, 4 do v:putBits(10, i * 3, 3, juice.queue[i + 1] and juice.queue[i + 1] + 1 or 0) end
  v:putBits(10, 15, 1, juice.queue[1] and 1 or 0)
  v:put8(14, juice.mildness)
  for i = 1, 5 do v:put8(14 + i, juice.flavors[i]) end
  v:put32(20, juice.since)
  v:put32(24, juice.aged)
  v:put32(28, juice.progress % 2 ^ 30 + juice.news * 2 ^ 30)
end

return HeartGoldMemory
