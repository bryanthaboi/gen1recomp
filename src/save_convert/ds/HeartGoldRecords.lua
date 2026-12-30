local Counts = require("src.core.game4.pokeathlon.Save").counts
local Records = { sections = {} }

local sections = Records.sections
local floor, min = math.floor, math.min
local EMPTY = 0xFFFF

-- include/mystery_gift.h:91
sections.MYSTERYGIFT = {
  read = function(v, p)
    local received = {}
    for id = 0, 2047 do if v:flag(0, id) then received[tostring(id)] = true end end
    if next(received) then p.mysteryGift = { received = received, cards = {}, gifts = {} } end
  end,
  write = function(v, p)
    local received = p.mysteryGift and p.mysteryGift.received or {}
    for id = 0, 2047 do v:putFlag(0, id, received[tostring(id)] == true) end
  end,
}

-- include/save_frontier.h:150
local STREAKS = { [16] = 0x1618, [24] = 0x161C, [28] = 0x1620, [32] = 0x1624 }
local function bits(run)
  for i = 0, 15 do run(i, 0x95C, i) end
  for first, at in pairs(STREAKS) do for i = 0, first == 16 and 7 or 3 do run(first + i, at, i) end end
end
sections.FRONTIER = {
  read = function(v, p)
    local points = min(9999, v:u16(0x954))
    local out, any = { points = points, stats = {}, flags = {}, rounds = {} }, points > 0
    for id = 0, 99 do
      if v:u16(id * 2) > 0 then out.stats[tostring(id)], any = min(9999, v:u16(id * 2)), true end
    end
    bits(function(id, at, index) if v:flag(at, index) then out.flags[tostring(id)], any = true, true end end)
    for mode = 0, 5 do
      if v:u16(0x95E + mode * 2) > 0 then out.rounds[tostring(mode)], any = min(65534, v:u16(0x95E + mode * 2)), true end
    end
    if any then p.frontier = out end
  end,
  write = function(v, p)
    local from = p.frontier
    if not from then return end
    v:put16(0x954, from.points)
    for id = 0, 99 do v:put16(id * 2, from.stats and from.stats[tostring(id)] or 0) end
    bits(function(id, at, index) v:putFlag(at, index, from.flags ~= nil and from.flags[tostring(id)] == true) end)
    for mode = 0, 5 do v:put16(0x95E + mode * 2, from.rounds and from.rounds[tostring(mode)] or 0) end
  end,
}

local function today() return os.date("%Y%m%d") end

-- include/pokeathlon/pokeathlon_course_internal.h:416
local function course(v, at)
  local record = { total = min(999, v:u16(at + 6)), scores = {}, mons = {} }
  if record.total == 0 then return end
  for i = 1, 3 do
    local word = v:u32(at + 12 * i - 4)
    local species = word % 512
    if species < 1 or species > 493 then return end
    record.scores[i] = min(999, v:u16(at + i * 2 - 2))
    record.mons[i] = { species = species, form = floor(word / 512) % 32, gender = min(2, floor(word / 16384) % 4),
      shiny = floor(word / 65536) % 2 == 1, pid = v:u32(at + 12 * i) }
  end
  return record
end

local function putCourse(v, at, record)
  v:put16(at + 6, record.total)
  for i = 1, 3 do
    local mon = record.mons[i]
    v:put16(at + i * 2 - 2, record.scores[i])
    v:put32(at + 12 * i - 4, mon.species + (mon.form or 0) * 512 + (mon.gender or 0) * 16384 + (mon.shiny and 65536 or 0))
    v:put32(at + 12 * i, mon.pid or 0)
  end
end

local function top(v, at)
  local out = {}
  for i = 0, 4 do
    local from = at + i * 8
    local mons, good = { v:u16(from + 2), v:u16(from + 4), v:u16(from + 6) }, v:u16(from) ~= EMPTY
    for _, mon in ipairs(mons) do good = good and mon < 32768 and mon % 1024 >= 1 and mon % 1024 <= 493 end
    if not good then break end
    out[#out + 1] = { score = v:u16(from), mons = mons }
  end
  return out
end

-- include/pokeathlon/pokeathlon_save.h:56
sections.POKEATHLON = {
  read = function(v, p)
    local points = min(99999, v:u32(0xB74))
    local out, any = { points = points, medals = {}, courses = {}, events = {}, best = {}, counts = {}, cards = {} }, points > 0
    local function put(name, key, value) out[name][key], any = value, true end
    for species = 1, 493 do
      local medals = v:u8(0xDB + species) % 32
      if medals > 0 then put("medals", tostring(species), medals) end
    end
    for i = 0, 4 do
      local record = course(v, i * 44)
      if record then put("courses", tostring(i), record) end
    end
    for i = 0, 9 do
      local at = 0x2CC + i * 44
      local times, list = min(9999999, v:u32(at + 40)), top(v, at)
      if times > 0 or list[1] then put("events", tostring(i), { times = times, top = list }) end
      if v:u16(0xAEC + i * 2) > 0 then put("best", tostring(i), min(999, v:u16(0xAEC + i * 2))) end
    end
    for i, name in ipairs(Counts) do
      local count = v:u32(0xB00 + (i - 1) * 4)
      if count > 0 then put("counts", name, min(name == "fans" and 65535 or 9999999, count)) end
    end
    for i = 0, 26 do if v:flag(0xB78, i) then put("cards", tostring(i), true) end end
    if v:u16(0xB7C) > 0 then
      out.daily, any = { day = today(), bought = {} }, true
      for i = 0, 15 do if v:flag(0xB7C, i) then out.daily.bought[tostring(i)] = true end end
    end
    if any then p.pokeathlon = out end
  end,
  write = function(v, p)
    local from = p.pokeathlon
    if not from then return end
    local function of(name, key) return from[name] and from[name][tostring(key)] end
    v:put32(0xB74, from.points)
    for species = 1, 493 do v:put8(0xDB + species, of("medals", species) or 0) end
    for i = 0, 4 do if of("courses", i) then putCourse(v, i * 44, of("courses", i)) end end
    for i = 0, 9 do
      local at, event = 0x2CC + i * 44, of("events", i) or { times = 0, top = {} }
      v:put32(at + 40, event.times)
      for j = 0, 4 do
        local entry = event.top[j + 1] or { score = EMPTY, mons = { 0, 0, 0 } }
        v:put16(at + j * 8, entry.score)
        for k = 1, 3 do v:put16(at + j * 8 + k * 2, entry.mons[k]) end
      end
      v:put16(0xAEC + i * 2, of("best", i) or 0)
    end
    for i, name in ipairs(Counts) do v:put32(0xB00 + (i - 1) * 4, of("counts", name) or 0) end
    for i = 0, 26 do v:putFlag(0xB78, i, of("cards", i) == true) end
    local daily = from.daily and from.daily.day == today() and from.daily.bought or {}
    for i = 0, 15 do v:putFlag(0xB7C, i, daily[tostring(i)] == true) end
  end,
}

-- include/pokeathlon/pokeathlon_save.h:68
sections.PKATHFRIEND = {
  read = function(v, p)
    local list = {}
    for i = 0, 2 do
      local species = v:u16(i * 4)
      if species < 1 or species > 493 then return end
      list[i + 1] = { species = species, gender = min(2, v:u8(i * 4 + 2)), form = min(31, v:u8(i * 4 + 3)) }
    end
    p.pokeathlon = p.pokeathlon or { points = 0 }
    p.pokeathlon.statues = list
  end,
  write = function(v, p)
    for i, mon in ipairs(p.pokeathlon and p.pokeathlon.statues or {}) do
      v:put16(i * 4 - 4, mon.species)
      v:put8(i * 4 - 2, mon.gender or 0)
      v:put8(i * 4 - 1, mon.form or 0)
    end
  end,
}

return Records
