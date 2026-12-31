local bit = require("bit")
local Actors = require("src.core.game4.Actors")
local Identity = require("src.core.game4.Identity")
local Rules = require("src.core.game4.battle.Rules")
local Text = require("src.save_convert.ds.Text")
local Album = { sections = {} }

local sections = Album.sections
local floor, min = math.floor, math.min
local NAMES = 237

local function stop(section, field, detail) error({ section = section, field = field, detail = detail }, 0) end

local function text(v, at, count, section, field)
  local found, bad = Text.field(v, at, count)
  if not found then stop(section, field, bad) end
  return found
end

local function putText(v, at, count, value, section, field)
  local ok, bad = Text.putField(v, at, count, value)
  if not ok then stop(section, field, bad) end
end

local function alike(a, b)
  if type(a) ~= "table" or type(b) ~= "table" then return a == b end
  for key, value in pairs(a) do if not alike(value, b[key]) then return false end end
  for key in pairs(b) do if a[key] == nil then return false end end
  return true
end

local function unchanged(section, v, p, ctx, fields)
  local now, before = {}, {}
  sections[section].read(v, now, ctx)
  for _, field in ipairs(fields) do before[field] = p[field] end
  return alike(now, before)
end

-- include/save_special_ribbons.h:8
sections.SPRIBBONS = {
  read = function(v, p)
    local out = {}
    for i = 0, 13 do if v:u8(i) > 0 then out[tostring(i)] = v:u8(i) end end
    if next(out) then p.eventRibbons = out end
  end,
  write = function(v, p)
    for i = 0, 13 do v:put8(i, p.eventRibbons and p.eventRibbons[tostring(i)] or 0) end
  end,
}

-- include/sav_chatot.h:6
sections.CHATOT = {
  read = function(v, p)
    if v:u32(0) == 1 then p.chatot = v:sub(4, 1000):gsub(".", function(c) return ("%02x"):format(c:byte()) end) end
  end,
  write = function(v, p)
    v:put32(0, p.chatot and 1 or 0)
    if p.chatot then v:set(4, (p.chatot:gsub("%x%x", function(c) return string.char(tonumber(c, 16)) end))) end
  end,
}

-- src/application/trainer_card/overlay_trainer_card_main.c:937
local function tile(row, column) return 32 + (floor(row / 8) * 24 + column) * 8 + row % 8 end
sections.TRAINERCARD = {
  read = function(v, p)
    local out = {}
    for row = 0, 63 do
      for column = 0, 23 do
        local byte = v:u8(tile(row, column))
        out[#out + 1] = ("%x%x"):format(byte % 16, floor(byte / 16))
      end
    end
    local all = table.concat(out)
    if all:find("[^0]") then p.signature = all end
  end,
  write = function(v, p)
    for row = 0, 63 do
      for column = 0, 23 do
        local at = row * 48 + column * 2 + 1
        local low, high = (p.signature or ""):sub(at, at), (p.signature or ""):sub(at + 1, at + 1)
        v:put8(tile(row, column), (tonumber(low, 16) or 0) + (tonumber(high, 16) or 0) * 16)
      end
    end
  end,
}

local function weekday(year, month, day)
  return os.date("!*t", os.time({ year = year, month = month, day = day, hour = 12 })).wday - 1
end

-- src/field_take_photo.c:132
local CAMERA = { { 0, 2731713 }, { 4, 0xEE00 }, { 8, 0 }, { 12, 0x2300000 }, { 16, 0x96 }, { 20, 0x384 }, { 24, 66816 },
  { 28, 0 }, { 32, 4294967296 - 192512 } }

local function taken(ctx, photo)
  for id = 0, ctx.cart:archive("a/2/5/4").count - 1 do
    local place = ctx.cart:member("a/2/5/4", id)
    local function u16(at) return place:byte(at + 1) + place:byte(at + 2) * 256 end
    if u16(0) == photo.map and u16(4) == photo.x and u16(6) == photo.z then return place:byte(10) end
  end
  return 0
end

-- include/photo_album.h:25
sections.PHOTO = {
  read = function(v, p)
    local out = {}
    for i = 0, 35 do
      local at = 4 + i * 132
      local count = min(6, v:u8(at + 7))
      if count > 0 then
        local date = v:u32(at + 0x38)
        local photo = { map = v:u16(at + 0x32), x = v:u16(at + 0x34), z = v:u16(at + 0x36),
          icon = min(9, floor(v:u8(at + 4) / 2)), state = min(3, v:u8(at + 0x30)), subject = v:u16(at + 0x44),
          hide = { v:u16(at + 0x40), v:u16(at + 0x42) }, nick = text(v, at + 0x18, 11, "PHOTO", "nick"), mons = {},
          year = 2000 + floor(date / 0x1000000), month = floor(date / 65536) % 256, day = floor(date / 256) % 256,
          hour = min(23, v:u16(at + 0x3C)), min = min(59, v:u16(at + 0x3E)) }
        if photo.month < 1 or photo.month > 12 then photo.month = 1 end
        if photo.day < 1 or photo.day > 31 then photo.day = 1 end
        for j = 1, count do
          local mon = at + 0x68 + j * 4
          local species, looks = v:u16(mon), v:u8(mon + 3)
          photo.mons[j] = species > 0 and species < 494
            and { species = species, form = min(31, v:u8(mon + 2)), shiny = looks % 2 == 1, gender = floor(looks / 2) % 2 }
            or { species = 0 }
        end
        out[#out + 1] = photo
      end
    end
    if out[1] then p.photos = out end
  end,
  write = function(v, p, ctx)
    if unchanged("PHOTO", v, { photos = p.photos and p.photos[1] and p.photos or nil }, ctx, { "photos" }) then return end
    for i = 0, 35 do
      local at, photo = 4 + i * 132, (p.photos or {})[i + 1]
      v:fill(at, 132)
      v:fill(at + 8, 40, 0xFF)
      if photo and photo.mons and photo.mons[1] then
        local year, month, day = photo.year or 2000, photo.month or 1, photo.day or 1
        v:put8(at + 4, (p.sprite == Actors.female and 1 or 0) + (photo.icon or 0) * 2)
        v:put8(at + 7, #photo.mons)
        putText(v, at + 8, 8, p.name, "PHOTO", "name")
        putText(v, at + 0x18, 11, photo.nick or "", "PHOTO", "nick")
        v:put8(at + 0x30, photo.state or 0)
        v:put16(at + 0x32, photo.map)
        v:put16(at + 0x34, photo.x)
        v:put16(at + 0x36, photo.z)
        v:put32(at + 0x38, (year - 2000) % 256 * 0x1000000 + month * 65536 + day * 256 + weekday(year, month, day))
        v:put16(at + 0x3C, photo.hour or 0)
        v:put16(at + 0x3E, photo.min or 0)
        v:put16(at + 0x40, photo.hide and photo.hide[1] or 0)
        v:put16(at + 0x42, photo.hide and photo.hide[2] or 0)
        v:put16(at + 0x44, photo.subject or 0)
        v:put16(at + 0x46, taken(ctx, photo))
        for _, row in ipairs(CAMERA) do v:put32(at + 0x48 + row[1], row[2]) end
        for j, mon in ipairs(photo.mons) do
          v:put16(at + 0x68 + j * 4, mon.species)
          v:put8(at + 0x6A + j * 4, mon.form or 0)
          v:put8(at + 0x6B + j * 4, (mon.shiny and 1 or 0) + (mon.gender or 0) % 2 * 2)
        end
      end
    end
  end,
}

local EMPTY, SAVED, NONE, ACCESSORIES = 0x1234, 0x2345, 0xFFFF, 100
local CASE, SINGLES, ORDERS, STACKED = 0x7F4, 0x814, 0x81C, 61

local function shiny(pid, ot)
  local word = bit.bxor(pid % 65536, floor(pid / 65536), ot % 65536, floor(ot / 65536))
  return word < 8 or nil
end

-- src/save_fashion.c:21
local function picture(v, at, ctx)
  local species, form = v:u16(at + 12), v:u8(at + 0x37)
  if v:u32(at) ~= SAVED or species < 1 or species > 493 then return end
  local pid, ot, nick = v:u32(at + 4), v:u32(at + 8), text(v, at + 14, 11, "DRESSUP", "nick")
  local z, items, rank = v:s8(at + 0x34), {}, 0
  for i = 0, 9 do
    local spot = at + 0x48 + i * 4
    if v:flag(at + 0x3C, i) and v:u8(spot) < ACCESSORIES then
      items[#items + 1] = { id = v:u8(spot), x = v:u8(spot + 1), y = v:u8(spot + 2), z = v:s8(spot + 3), at = i }
    end
  end
  table.sort(items, function(a, b) return a.z > b.z or a.z == b.z and a.at < b.at end)
  for i, item in ipairs(items) do
    if item.z > z then rank = i end
    item.z, item.at = nil, nil
  end
  return { species = species, form = form > 0 and form or nil, pid = pid, otId = ot % 65536, otSecret = floor(ot / 65536),
    gender = Identity.gender(ctx.cart, species, pid), shiny = shiny(pid, ot),
    nickname = nick ~= Rules.message(ctx.cart, NAMES, species) and nick or nil,
    trainer = text(v, at + 0x24, 8, "DRESSUP", "trainer"), x = v:u8(at + 0x35), y = v:u8(at + 0x36),
    backdrop = min(17, v:u8(at + 0x70)), word = v:u16(at + 0x44), items = items, rank = rank }
end

local function putPicture(v, at, record, p, ctx)
  v:fill(at, 0x74)
  v:put32(at, SAVED)
  v:put32(at + 4, record.pid or 0)
  v:put32(at + 8, (record.otId or 0) + (record.otSecret or 0) * 65536)
  v:put16(at + 12, record.species)
  putText(v, at + 14, 11, record.nickname or Rules.message(ctx.cart, NAMES, record.species), "DRESSUP", "nick")
  putText(v, at + 0x24, 8, record.trainer or p.name, "DRESSUP", "trainer")
  v:put8(at + 0x34, 255 - (record.rank or 0))
  v:put8(at + 0x35, record.x or 0)
  v:put8(at + 0x36, record.y or 0)
  v:put8(at + 0x37, record.form or 0)
  v:put8(at + 0x38, p.sprite == Actors.female and 1 or 0)
  v:put16(at + 0x40, NONE)
  v:put16(at + 0x44, record.word or NONE)
  v:put16(at + 0x46, NONE)
  for i = 1, min(10, #(record.items or {})) do
    local item, spot = record.items[i], at + 0x44 + i * 4
    v:putFlag(at + 0x3C, i - 1, true)
    v:put8(spot, item.id)
    v:put8(spot + 1, item.x)
    v:put8(spot + 2, item.y)
    v:put8(spot + 3, 255 - (i - 1) - (i > (record.rank or 0) and 1 or 0))
  end
  v:put8(at + 0x70, record.backdrop or 0)
  v:put8(at + 0x71, 2)
end

sections.DRESSUP = {
  read = function(v, p, ctx)
    local owned, order, pictures = {}, {}, {}
    for id = 0, ACCESSORIES - 1 do
      local count = id < STACKED and floor(v:u8(CASE + floor(id / 2)) / 16 ^ (id % 2)) % 16
        or v:flag(SINGLES, id - STACKED) and 1 or 0
      if count > 0 then owned[tostring(id)] = min(9, count) end
    end
    for id = 0, 17 do if v:u8(ORDERS + id) < 18 then order[#order + 1] = id end end
    table.sort(order, function(a, b)
      local one, two = v:u8(ORDERS + a), v:u8(ORDERS + b)
      return one < two or one == two and a < b
    end)
    for i = 0, 10 do pictures[tostring(i + 1)] = picture(v, i * 0x74, ctx) end
    if next(owned) then p.accessories = owned end
    if order[1] or next(pictures) then p.fashion = { backdrops = order, pictures = pictures } end
  end,
  write = function(v, p, ctx)
    local fashion, place = p.fashion or { backdrops = {}, pictures = {} }, {}
    for id = 0, ACCESSORIES - 1 do
      local count = min(id < STACKED and 9 or 1, p.accessories and p.accessories[tostring(id)] or 0)
      if id < STACKED then
        local at, shift = CASE + floor(id / 2), 16 ^ (id % 2)
        v:put8(at, v:u8(at) + (count - floor(v:u8(at) / shift) % 16) * shift)
      else v:putFlag(SINGLES, id - STACKED, count > 0) end
    end
    for i, id in ipairs(fashion.backdrops) do place[id] = i - 1 end
    for id = 0, 17 do v:put8(ORDERS + id, place[id] or 18) end
    for i = 0, 10 do
      local record, at = fashion.pictures[tostring(i + 1)], i * 0x74
      if not alike(record, picture(v, at, ctx)) then
        if record then putPicture(v, at, record, p, ctx)
        else
          v:fill(at, 0x74)
          v:put32(at, EMPTY)
        end
      end
    end
  end,
}

-- include/hall_of_fame.h:9
local TEAM, TEAMS, HALL = 364, 30, 10928
local function teams(v, ctx)
  local total, following, out = min(9999, v:u32(HALL - 4)), v:u32(HALL - 8) % TEAMS, {}
  for i = min(TEAMS, total), 1, -1 do
    local at, team = (following - i) % TEAMS * TEAM, { mons = {} }
    for j = 0, 5 do
      local from = at + j * 60
      local species = v:u16(from)
      if species < 1 or species > 493 then break end
      local nick = text(v, from + 12, 11, "HALL", "nick")
      local mon = { species = species, level = math.max(1, min(100, v:u8(from + 2))), form = min(31, v:u8(from + 3)),
        pid = v:u32(from + 4), otId = v:u16(from + 8), otSecret = v:u16(from + 10),
        nickname = nick ~= Rules.message(ctx.cart, NAMES, species) and nick or nil,
        ot = text(v, from + 34, 8, "HALL", "ot"), moves = {} }
      for k = 0, 3 do
        local move = v:u16(from + 50 + k * 2)
        if move > 0 and move < 468 then mon.moves[#mon.moves + 1] = move end
      end
      team.mons[j + 1] = mon
    end
    team.date = ("%04d-%02d-%02d"):format(2000 + v:u16(at + 360), v:u8(at + 362), v:u8(at + 363))
    out[#out + 1] = team
  end
  return total > 0 and { total = total, teams = out } or nil
end

-- src/save_arrays.c:334
function Album.readHall(image, p, ctx)
  local v = image:extra(35, HALL, 0)
  if v then p.hallOfFame = teams(v, ctx) end
end

function Album.writeHall(image, p, ctx)
  local hall, v = p.hallOfFame, image:extra(35, HALL, 0)
  if hall and hall.total == 0 then hall = nil end
  if alike(hall, v and teams(v, ctx) or nil) then return end
  image:putExtra(35, HALL, 0, function(to)
    to:fill(0, HALL)
    if not hall then return end
    local first = hall.total - #hall.teams
    to:put32(HALL - 8, hall.total % TEAMS)
    to:put32(HALL - 4, hall.total)
    for i, team in ipairs(hall.teams) do
      local at = (first + i - 1) % TEAMS * TEAM
      for j, mon in ipairs(team.mons) do
        local from = at + (j - 1) * 60
        to:put16(from, mon.species)
        to:put8(from + 2, mon.level)
        to:put8(from + 3, mon.form or 0)
        to:put32(from + 4, mon.pid or 0)
        to:put16(from + 8, mon.otId or p.trainerId)
        to:put16(from + 10, mon.otSecret or 0)
        putText(to, from + 12, 11, mon.nickname or Rules.message(ctx.cart, NAMES, mon.species), "HALL", "nick")
        putText(to, from + 34, 8, mon.ot or p.name, "HALL", "ot")
        for k, move in ipairs(mon.moves or {}) do to:put16(from + 48 + k * 2, move < 468 and move or 0) end
      end
      local year, month, day = tostring(team.date):match("^(%d+)%-(%d+)%-(%d+)$")
      to:put16(at + 360, year and (tonumber(year) - 2000) % 65536 or 0)
      to:put8(at + 362, tonumber(month) or 1)
      to:put8(at + 363, tonumber(day) or 1)
    end
  end)
end

return Album
