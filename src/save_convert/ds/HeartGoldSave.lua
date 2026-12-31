local ffi = require("ffi")
local Actors = require("src.core.game4.Actors")
local Avatar = require("src.core.game4.field.Avatar")
local Binary = require("src.import.gen5.Binary")
local Album = require("src.save_convert.ds.HeartGoldAlbum")
local Blank = require("src.save_convert.ds.HeartGoldBlank")
local Crypt = require("src.save_convert.ds.Crypt")
local HeartGoldImage = require("src.save_convert.ds.HeartGoldImage")
local HeartGoldMon = require("src.save_convert.ds.HeartGoldMon")
local Inventory = require("src.core.game4.Inventory")
local Language = require("src.core.game4.dex.Language")
local Letters = require("src.save_convert.ds.HeartGoldMail")
local Maps = require("src.core.game4.Maps")
local Memory = require("src.save_convert.ds.HeartGoldMemory")
local Mon = require("src.save_convert.ds.Mon")
local Profile = require("src.core.game4.Profile")
local Records = require("src.core.game4.Records")
local Roamer = require("src.core.game4.field.Roamer")
local Rules = require("src.core.game4.battle.Rules")
local Feats = require("src.save_convert.ds.HeartGoldRecords")
local Text = require("src.save_convert.ds.Text")
local HeartGoldSave = {}

local floor, min = math.floor, math.min
local DIRS = { [0] = "up", "down", "left", "right" }
local HEADING = { up = 0, down = 1, left = 2, right = 3 }
local GAME_CLEAR, WAKE, SAFARI = 2404, 2406, 2407
local TRAINERS, TRAINER_COUNT, FLAGS, VARS = 0x550, 738, 2911, 0x170
local STARTER_VAR, TOGEPI = 0x4030, 175
local NAMED = { [0x6B] = "dex", [0x9C] = "gear", [0x11B] = "bag", [0x11C] = "trainerCard", [0x11D] = "canSave",
  [0x11E] = "optionsButton", [0x76] = "towerCleared", [0x986] = "saveMoney" }
local POCKETS = { { 1, 0, 165 }, { 8, 0x294, 50 }, { 4, 0x35C, 101 }, { 6, 0x4F0, 12 }, { 2, 0x520, 40 },
  { 5, 0x5C0, 64 }, { 3, 0x6C0, 24 }, { 7, 0x720, 30 } }
local REGISTERED = 0x798
local EPOCH = 946684800

local function stop(section, field, detail)
  error({ section = section, field = field, detail = detail }, 0)
end

local function name(v, at, count, section, field)
  local text, bad = Text.field(v, at, count)
  if not text then stop(section, field, bad) end
  return text
end

local function putName(v, at, count, text, section, field)
  local ok, bad = Text.putField(v, at, count, text)
  if not ok then stop(section, field, bad) end
end

local function place(v, at)
  return { map = v:u32(at), warp = v:u32(at + 4), x = v:u32(at + 8), z = v:u32(at + 12), dir = v:u32(at + 16) }
end

local function putPlace(v, at, to)
  v:put32(at, to.map)
  v:put32(at + 4, to.warp == nil and 0xFFFFFFFF or to.warp == 0xFFFF and 0xFFFFFFFF or to.warp)
  v:put32(at + 8, to.x or 0)
  v:put32(at + 12, to.z or 0)
  v:put32(at + 16, type(to.dir) == "number" and to.dir or HEADING[to.dir] or 1)
end

local events = setmetatable({}, { __mode = "k" })
local function zone(cart, map)
  local known = events[cart] or {}
  events[cart] = known
  if known[map] then return known[map] end
  local data = { objects = {}, warps = {} }
  known[map] = data
  if not Maps.all[map] then return data end
  local r = Binary.reader(cart:member("a/0/3/2", Maps.all[map].events))
  local at = 4 + r.u32(0) * 20
  for i = 1, r.u32(at) do
    local pos = at + 4 + (i - 1) * 32
    data.objects[r.u16(pos)] = { sprite = r.u16(pos + 2), flag = r.u16(pos + 8), param0 = r.u16(pos + 14) }
  end
  at = at + 4 + r.u32(at) * 32
  for i = 0, r.u32(at) - 1 do
    local pos = at + 4 + i * 12
    data.warps[i] = { x = r.u16(pos), z = r.u16(pos + 2), map = r.u16(pos + 4), anchor = r.u16(pos + 6) }
  end
  return data
end

local function lift(cart, map)
  for _, warp in pairs(zone(cart, map).warps) do if warp.anchor == 256 then return true end end
end

-- src/apricorn_tree_sys.c:8
local orchards = setmetatable({}, { __mode = "k" })
local function trees(cart)
  if orchards[cart] then return orchards[cart] end
  local list, bare = {}, require("src.core.game4.field.Trees").bare
  for map in pairs(Maps.all) do
    for id, object in pairs(zone(cart, map).objects) do
      if object.sprite == bare then list[map .. ":" .. id] = object.param0 end
    end
  end
  orchards[cart] = list
  return list
end

local sections = { SYSINFO = Memory.SYSINFO, EASYCHAT = Memory.EASYCHAT }

-- include/player_data.h:27
sections.PLAYERDATA = {
  read = function(v, p)
    p.settings = { min(2, v:bits(0, 0, 4)), v:bits(0, 7, 1), v:bits(0, 6, 1), min(1, v:bits(0, 4, 2)),
      min(1, v:bits(0, 8, 2)), min(19, v:bits(0, 10, 5)) }
    p.name = name(v, 4, 8, "PLAYERDATA", "name")
    p.trainerId, p.secretId = v:u16(0x14), v:u16(0x16)
    p.money, p.coins = min(999999, v:u32(0x18)), min(50000, v:u16(0x24))
    p.sprite = v:u8(0x1C) == 1 and Actors.female or Actors.male
    p.friendName = p.sprite == Actors.male and "Lyra" or "Ethan"
    for i, sprite in ipairs(Avatar.sprites) do
      if sprite == v:u8(0x1F) then p.avatarClass = Avatar.classes[i] end
    end
    p.badgeSet, p.badges = {}, 0
    for i = 0, 15 do
      if v:flag(i < 8 and 0x1E or 0x23, i % 8) then Profile.giveBadge(p, i) end
    end
    p.playtime = v:u16(0x26) * 3600 + v:u8(0x28) * 60 + v:u8(0x29)
  end,
  write = function(v, p)
    local set = p.settings
    for _, row in ipairs({ { 1, 0, 4 }, { 2, 7, 1 }, { 3, 6, 1 }, { 4, 4, 2 }, { 5, 8, 2 }, { 6, 10, 5 } }) do
      v:putBits(0, row[2], row[3], set[row[1]] or row[1] == 1 and 1 or 0)
    end
    putName(v, 4, 8, p.name, "PLAYERDATA", "name")
    v:put16(0x14, p.trainerId or 0)
    v:put16(0x16, p.secretId or 0)
    v:put32(0x18, p.money or 0)
    v:put8(0x1C, p.sprite == Actors.female and 1 or 0)
    for i = 0, 15 do v:putFlag(i < 8 and 0x1E or 0x23, i % 8, Profile.hasBadge(p, i)) end
    v:put8(0x1F, Avatar.sprites[Avatar.type(p) + 1])
    v:putFlag(0x21, 0, p.flags[tostring(GAME_CLEAR)] == true)
    v:putFlag(0x21, 1, p.nationalDex == true)
    v:put16(0x24, p.coins or 0)
    local seconds = floor(min(p.playtime or 0, 999 * 3600 + 3599))
    v:put16(0x26, floor(seconds / 3600))
    v:put8(0x28, floor(seconds / 60) % 60)
    v:put8(0x29, seconds % 60)
  end,
}

local function mon(ctx, v, at, size, where, slot)
  local plain = Mon.unpack(v:sub(at, size), true)
  if not plain then stop(where, "checksum", slot) end
  local raw = Mon.decode(plain, 4)
  if raw.species == 0 then return end
  local record, field, detail = HeartGoldMon.fromRaw(ctx.cart, ctx.p, raw)
  if not record then stop(where, field, slot .. ": " .. tostring(detail)) end
  if raw.mail and Letters.item(record.item) and Letters.kind(raw.mail) then record.mail = Letters.read(raw.mail, ctx.cart) end
  return record, raw
end

local function putMon(ctx, v, at, size, record, where, slot)
  local party = size == 236
  local old = Mon.unpack(v:sub(at, size), true)
  local before = old and Mon.decode(old, 4)
  if before and before.species ~= 0 and before.pid == record.pid then
    local same = HeartGoldMon.fromRaw(ctx.cart, ctx.p, before)
    if same and HeartGoldSave.equal(ctx, same, record, party) then return end
  end
  local raw, field, detail = HeartGoldMon.toRaw(ctx.cart, ctx.p, record, party)
  if not raw then stop(where, field, slot .. ": " .. tostring(detail)) end
  if party then
    raw.mail = Letters.write(ctx.cart, record.mail)
    raw.seals = record.capsule and HeartGoldSave.capsule(ctx.p, record.capsule) or nil
  end
  v:set(at, Mon.pack(Mon.encode(raw, party)))
end

function HeartGoldSave.equal(ctx, a, b, party)
  local function same(x, y)
    if type(x) ~= "table" or type(y) ~= "table" then return x == y end
    for key, value in pairs(x) do if not same(value, y[key]) then return false end end
    for key in pairs(y) do if x[key] == nil then return false end end
    return true
  end
  local one = HeartGoldMon.toRaw(ctx.cart, ctx.p, a, party)
  local two = HeartGoldMon.toRaw(ctx.cart, ctx.p, b, party)
  if not one or not two then return false end
  if party and not same(a.mail, b.mail) then return false end
  return same(one, two)
end

-- src/seal_case.c:9
function HeartGoldSave.capsule(p, number)
  local out = ffi.new("uint8_t[24]")
  for i, seal in ipairs(p.seals and p.seals.capsules and p.seals.capsules[tostring(number)] or {}) do
    out[i * 3 - 3], out[i * 3 - 2], out[i * 3 - 1] = seal.id, seal.x, seal.y
  end
  return ffi.string(out, 24)
end

sections.PARTY = {
  read = function(v, p, ctx)
    p.party = {}
    for i = 0, min(6, v:u32(4)) - 1 do p.party[#p.party + 1] = mon(ctx, v, 8 + i * 236, 236, "PARTY", i + 1) end
  end,
  write = function(v, p, ctx)
    v:put32(0, 6)
    v:put32(4, #p.party)
    for i = 0, 5 do
      if p.party[i + 1] then putMon(ctx, v, 8 + i * 236, 236, p.party[i + 1], "PARTY", i + 1)
      else
        local plain = Mon.unpack(v:sub(8 + i * 236, 236), true)
        if not plain or Mon.decode(plain, 4).species ~= 0 then v:set(8 + i * 236, Blank.mon(236)) end
      end
    end
  end,
}

-- include/bag_types_def.h:36
sections.BAG = {
  read = function(v, p)
    p.inventory, p.bagOrder = {}, {}
    for _, pocket in ipairs(POCKETS) do
      for i = 0, pocket[3] - 1 do
        local id, count = v:u16(pocket[2] + i * 4), v:u16(pocket[2] + i * 4 + 2)
        local key = tostring(id)
        if id ~= 0 and count > 0 and Inventory.pocket(id) and not p.inventory[key] then
          p.inventory[key] = min(count, Inventory.space({}, id))
          p.bagOrder[#p.bagOrder + 1] = id
        end
      end
    end
    p.registered = {}
    for i = 0, 1 do
      local id = v:u16(REGISTERED + i * 2)
      if id ~= 0 then p.registered[#p.registered + 1] = id end
    end
  end,
  write = function(v, p)
    for _, pocket in ipairs(POCKETS) do
      local list = Inventory.list(p, pocket[1])
      if #list > pocket[3] then stop("BAG", "pocket", pocket[1]) end
      for i = 0, pocket[3] - 1 do
        local id = list[i + 1]
        if id and id > 536 then stop("BAG", "item", id) end
        v:put16(pocket[2] + i * 4, id or 0)
        v:put16(pocket[2] + i * 4 + 2, id and Inventory.count(p, id) or 0)
      end
    end
    for i = 0, 1 do v:put16(REGISTERED + i * 2, p.registered and p.registered[i + 1] or 0) end
  end,
}

-- include/save_vars_flags.h:9
sections.FLAGS = {
  read = function(v, p)
    p.vars, p.flags, p.trainers = {}, {}, {}
    for i = 0, VARS - 1 do
      local value = v:u16(i * 2)
      if value ~= 0 then p.vars[tostring(0x4000 + i)] = value end
    end
    for id = 1, FLAGS do
      if v:flag(VARS * 2, id) then
        if id >= TRAINERS and id < TRAINERS + TRAINER_COUNT then p.trainers[tostring(id - TRAINERS)] = true
        else p.flags[tostring(id)] = true end
        if NAMED[id] then p[NAMED[id]] = true end
      end
    end
    p.eggReturned = (p.vars[tostring(0x4108)] or 0) >= 4 or nil
  end,
  write = function(v, p, ctx)
    for i = 0, VARS - 1 do v:put16(i * 2, p.vars[tostring(0x4000 + i)] or 0) end
    for id = 1, FLAGS do
      local on = p.flags[tostring(id)]
      if id >= TRAINERS and id < TRAINERS + TRAINER_COUNT then on = p.trainers[tostring(id - TRAINERS)] end
      v:putFlag(VARS * 2, id, on == true)
    end
    for id, key in pairs(NAMED) do if p[key] then v:putFlag(VARS * 2, id, true) end end
    if p.starter then v:put16((STARTER_VAR - 0x4000) * 2, p.starter) end
    for key in pairs(p.taken or {}) do
      local map, id = key:match("^(%d+):(%d+)$")
      local object = map and zone(ctx.cart, tonumber(map)).objects[tonumber(id)]
      if object and object.flag > 0 and object.flag <= FLAGS then v:putFlag(VARS * 2, object.flag, true) end
    end
  end,
}

local function player(image)
  local v = image:chunk("MAPOBJ")
  for i = 0, 63 do
    local at = i * 80
    if v:u32(at) % 2 == 1 and v:u8(at + 9) == 1 then
      return { x = v:u16(at + 0x26), z = v:u16(at + 0x2A), dir = DIRS[v:s8(at + 13)], y = v:u16(at + 0x28) }
    end
  end
end

local function where(ctx, image)
  local v, flags = image:chunk("FIELD"), image:chunk("FLAGS")
  if flags:flag(VARS * 2, WAKE) then
    local to = place(v, 60)
    local warp = to.warp ~= 0xFFFFFFFF and zone(ctx.cart, to.map).warps[to.warp]
    if warp then to.x, to.z = warp.x, warp.z end
    return { map = to.map, x = to.x, z = to.z, dir = DIRS[to.dir] or "down" }, nil, true
  end
  local at, person = place(v, 0), player(image)
  return { map = at.map, x = person and person.x or at.x, z = person and person.z or at.z,
    dir = person and person.dir or DIRS[at.dir] or "down" }, v:u32(0x70)
end

-- src/save_local_field_data.c:13
sections.FIELD = {
  read = function(v, p, ctx)
    local at, state, waking = where(ctx, ctx.image)
    p.map, p.x, p.z, p.dir = at.map, at.x, at.z, at.dir
    if waking then p.flags[tostring(WAKE)] = nil
    elseif state == 1 then p.travel = "bike"
    elseif state == 2 then p.travel = "surf" end
    local exit, back = place(v, 80), place(v, 60)
    if exit.map ~= 0 then p.ropeExit = { map = exit.map, x = exit.x, z = exit.z } end
    if back.map ~= 0 and not waking then
      p.dynamicWarp = { map = back.map, warp = min(0xFFFF, back.warp), x = back.x, z = back.z,
        dir = DIRS[back.dir] or "down" }
    end
    p.previousMap = v:u32(40)
    p.spawn = v:u16(0x68)
    p.shoes = v:u16(0x6C) ~= 0 or nil
    p.poisonSteps = v:u16(0x74) % 4
  end,
  write = function(v, p, ctx)
    v:put16(0x68, p.spawn or 1)
    v:put16(0x6C, p.shoes and 1 or 0)
    v:put16(0x74, p.poisonSteps or 0)
    if p.ropeExit then
      putPlace(v, 80, { map = p.ropeExit.map, x = p.ropeExit.x, z = p.ropeExit.z, dir = "down" })
    end
    if ctx.still then return end
    if ctx.image.fresh then putPlace(v, 20, { map = p.map, x = p.x, z = p.z, dir = p.dir }) end
    if p.contest or p.flags[tostring(SAFARI)] or p.frontier and p.frontier.challenge or p.travel == "surf"
        or p.flags[tostring(WAKE)] or lift(ctx.cart, p.map) or Memory.stranded(p) then stop("FIELD", "place", p.map) end
    v:put32(40, p.previousMap or 0)
    putPlace(v, 0, { map = p.map, x = p.x, z = p.z, dir = p.dir })
    local desk = p.map == 300 and p.x == 3 and p.z == 15 or p.map ~= 300 and p.x == 6 and p.z == 6
    if desk then v:put32(12, p.z + 1) end
    putPlace(v, 60, { map = p.map, x = p.x, z = p.z, dir = p.dir })
    v:fill(0x6E, 6)
    ctx.image:chunk("FLAGS"):putFlag(VARS * 2, WAKE, true)
    ctx.image:chunk("MAPOBJ"):fill(0, 0x1400)
  end,
}

local PAIRS = { [422] = 0x108, [423] = 0x109, [492] = 0x33C, [487] = 0x33D }
local TRIPLES = { [412] = 0x10A, [413] = 0x10B, [172] = 0x33E }

local function forms(v, species)
  local out = {}
  if PAIRS[species] then
    local value = v:u8(PAIRS[species])
    out[1] = value % 2
    if floor(value / 2) % 2 ~= out[1] then out[2] = floor(value / 2) % 2 end
  elseif TRIPLES[species] then
    for i = 0, 2 do
      local form = floor(v:u8(TRIPLES[species]) / 4 ^ i) % 4
      if form == 3 then break end
      out[#out + 1] = form
    end
  elseif species == 386 then
    for i = 0, 3 do
      local form = floor(v:u8((i < 2 and 0x43 or 0x83)) / 16 ^ (i % 2)) % 16
      if form == 15 then break end
      out[#out + 1] = form
    end
  elseif species == 479 then
    for i = 0, 5 do
      local form = floor(v:u32(0x338) / 8 ^ i) % 8
      if form == 7 then break end
      out[#out + 1] = form
    end
  end
  return out
end

local function putForms(v, species, list)
  if PAIRS[species] then
    v:put8(PAIRS[species], 0xFC + list[1] + (list[2] or list[1]) * 2)
  elseif TRIPLES[species] then
    local value = 0xC0
    for i = 0, 2 do value = value + (list[i + 1] or 3) * 4 ^ i end
    v:put8(TRIPLES[species], value)
  elseif species == 386 then
    v:put8(0x43, (list[1] or 15) + (list[2] or 15) * 16)
    v:put8(0x83, (list[3] or 15) + (list[4] or 15) * 16)
  elseif species == 479 then
    local value = floor(v:u32(0x338) / 8 ^ 6) * 8 ^ 6
    for i = 0, 5 do value = value + (list[i + 1] or 7) * 8 ^ i end
    v:put32(0x338, value)
  end
end

local function same(a, b)
  if #a ~= #b then return false end
  for i, value in ipairs(a) do if b[i] ~= value then return false end end
  return true
end

-- include/pokedex.h:21
sections.POKEDEX = {
  read = function(v, p)
    p.seen, p.caught, p.seenGenders, p.seenForms, p.caughtForms, p.dexLanguages = {}, {}, {}, {}, {}, {}
    for species = 1, 493 do
      local key = tostring(species)
      if v:flag(4, species - 1) then p.caught[key] = true end
      if v:flag(0x44, species - 1) then
        p.seen[key] = true
        local first, second = v:flag(0x84, species - 1) and 1 or 0, v:flag(0xC4, species - 1) and 1 or 0
        p.seenGenders[key] = second ~= first and { first, second } or { first }
        local list = forms(v, species)
        if list[1] then p.seenForms[key] = list end
      end
      for flag = 0, 5 do
        if flag ~= Language.english and v:flag(0x144 + species, flag) then
          p.dexLanguages[key] = p.dexLanguages[key] or {}
          table.insert(p.dexLanguages[key], flag)
        end
      end
    end
    for at, field in pairs({ [0x10C] = "seenForms", [0x128] = "caughtForms" }) do
      local list = {}
      for i = 0, 27 do
        local letter = v:u8(at + i)
        if letter > 27 then break end
        list[#list + 1] = letter
      end
      if list[1] then p[field]["201"] = list end
    end
    if p.seen["327"] then p.spinda = v:u32(0x104) end
    p.dex = p.dex or v:u8(0x336) ~= 0 or nil
    p.nationalDex = v:u8(0x337) ~= 0 or nil
  end,
  write = function(v, p)
    for species = 1, 493 do
      local key = tostring(species)
      local seen, caught = p.seen[key] == true, p.caught[key] == true
      v:putFlag(4, species - 1, caught)
      v:putFlag(0x44, species - 1, seen or caught)
      local genders = p.seenGenders and p.seenGenders[key] or {}
      v:putFlag(0x84, species - 1, genders[1] == 1)
      v:putFlag(0xC4, species - 1, (genders[2] or genders[1]) == 1)
      local list = p.seenForms and p.seenForms[key]
      if (seen or caught) and (PAIRS[species] or TRIPLES[species] or species == 386 or species == 479) then
        list = list and list[1] and list or { 0 }
        if not same(list, forms(v, species)) then putForms(v, species, list) end
      end
      if caught and v:u8(0x144 + species) == 0 then v:putFlag(0x144 + species, Language.english, true) end
      for _, flag in ipairs(p.dexLanguages and p.dexLanguages[key] or {}) do v:putFlag(0x144 + species, flag, true) end
    end
    for at, field in pairs({ [0x10C] = "seenForms", [0x128] = "caughtForms" }) do
      local list = p[field] and p[field]["201"] or p[field == "seenForms" and "seen" or "caught"]["201"] and { 0 } or {}
      for i = 0, 27 do v:put8(at + i, list[i + 1] or 0xFF) end
    end
    if p.spinda then v:put32(0x104, p.spinda) end
    if Language.any(p) then v:put8(0x335, 1) end
    v:put8(0x336, p.dex and 1 or 0)
    v:put8(0x337, p.nationalDex and 1 or 0)
  end,
}

-- include/daycare.h:20
sections.DAYCARE = {
  read = function(v, p, ctx)
    p.daycare = { mons = {} }
    for i = 0, 1 do
      local at = i * 0xEC
      local record = mon(ctx, v, at, 136, "DAYCARE", i + 1)
      if record then
        record.boarded = v:u32(at + 0xE8)
        if Letters.item(record.item) and Letters.kind(v:sub(at + 0x88, 0x38)) then
          record.mail = Letters.read(v:sub(at + 0x88, 0x38), ctx.cart)
        end
        table.insert(p.daycare.mons, record)
      end
    end
    local egg = v:u32(0x1D8)
    p.daycare.egg = egg ~= 0 and egg or nil
    p.eggSteps = v:u8(0x1DC)
  end,
  write = function(v, p, ctx)
    local care = p.daycare or { mons = {} }
    for i = 0, 1 do
      local at, record = i * 0xEC, care.mons[i + 1]
      if record then
        putMon(ctx, v, at, 136, record, "DAYCARE", i + 1)
        v:set(at + 0x88, record.mail and Letters.write(ctx.cart, record.mail) or ("\0"):rep(56))
        v:put32(at + 0xE8, record.boarded or 0)
      elseif Mon.decode(Mon.unpack(v:sub(at, 136), true) or ("\0"):rep(136), 4).species ~= 0 then
        v:fill(at, 0xEC)
        v:set(at, Blank.mon(136))
      end
    end
    v:put32(0x1D8, care.egg or 0)
    v:put8(0x1DC, p.eggSteps or 0)
  end,
}

-- include/save_misc_data.h:40
sections.MISC = {
  read = function(v, p, ctx)
    local rival = name(v, 0x270, 8, "MISC", "rivalName")
    if rival ~= "" then p.rivalName = rival end
    Memory.MISC.read(v, p, ctx)
  end,
  write = function(v, p, ctx)
    if p.rivalName then putName(v, 0x270, 8, p.rivalName, "MISC", "rivalName") end
    Memory.MISC.write(v, p, ctx)
  end,
}

sections.MAILBOX = {
  read = function(v, p, ctx)
    p.mailbox = {}
    for i = 0, 19 do
      local data = v:sub(i * 0x38, 0x38)
      if Letters.kind(data) then
        local letter = Letters.read(data, ctx.cart)
        letter.slot = i
        p.mailbox[#p.mailbox + 1] = letter
      end
    end
  end,
  write = function(v, p, ctx)
    local slots = {}
    for i = 0, 19 do slots[i] = require("src.core.game4.Mail").at(ctx.cart, p, i) end
    for i = 0, 19 do
      local old = v:sub(i * 0x38, 0x38)
      local kept = Letters.kind(old) and Letters.read(old, ctx.cart)
      if not slots[i] then
        if kept then Blank.mail(v, i * 0x38, ctx.cart) end
      elseif not kept or kept.authorGame ~= slots[i].authorGame or not require("src.core.game4.Mail").same(kept, slots[i]) then
        v:set(i * 0x38, Letters.write(ctx.cart, slots[i]))
      end
    end
  end,
}

-- src/game_stats.c:239
sections.GAMESTATS = {
  read = function(v, p)
    local secret = v:u16(444) + v:u16(446) * 65536
    local plain = v:sub(0, 8) .. Crypt.stream(v:sub(8, 436), secret)
    if Crypt.sum(plain:sub(9)) ~= v:u16(444) then stop("GAMESTATS", "checksum") end
    local r = Binary.reader(plain)
    p.records = {}
    for id = 0, 148 do
      local value = id < 72 and r.u32(id * 4) or id >= 72 and r.u16(288 + (id - 72) * 2)
      if value > 0 then p.records[tostring(id)] = min(value, Records.limit(id)) end
    end
  end,
  write = function(v, p)
    local secret = v:u16(444) + v:u16(446) * 65536
    v:set(8, Crypt.stream(v:sub(8, 436), secret))
    for id = 0, 148 do
      local value = Records.get(p, id)
      if id < 72 then v:put32(id * 4, value) else v:put16(288 + (id - 72) * 2, value) end
    end
    local plain = v:sub(8, 436)
    v:put16(444, Crypt.sum(plain))
    v:set(8, Crypt.stream(plain, v:u16(444) + v:u16(446) * 65536))
  end,
}

-- src/seal_case.c:9
sections.SEALCASE = {
  read = function(v, p)
    p.seals = { owned = {}, capsules = {} }
    for i = 0, 11 do
      local list = {}
      for j = 0, 7 do
        local at = i * 24 + j * 3
        if v:u8(at) > 0 then list[#list + 1] = { id = v:u8(at), x = v:u8(at + 1), y = v:u8(at + 2) } end
      end
      if list[1] then p.seals.capsules[tostring(i + 1)] = list end
    end
    for id = 1, 80 do
      local count = v:u8(0x120 + id - 1)
      if count > 0 then p.seals.owned[tostring(id)] = min(99, count) end
    end
  end,
  write = function(v, p)
    for i = 0, 11 do v:set(i * 24, HeartGoldSave.capsule(p, i + 1)) end
    for id = 1, 80 do v:put8(0x120 + id - 1, p.seals and p.seals.owned[tostring(id)] or 0) end
  end,
}

local STATUS = { { "toxic", 128 }, { "paralyze", 64 }, { "freeze", 32 }, { "burn", 16 }, { "poison", 8 } }

-- include/roamer.h:31
sections.ROAMER = {
  read = function(v, p, ctx)
    p.roamers = {}
    for id = 0, 3 do
      local at = 16 + id * 20
      if v:u8(at + 18) == 1 then
        local bits, ivs = v:u32(at + 4), {}
        for i = 1, 6 do ivs[i] = floor(bits / 32 ^ (i - 1)) % 32 end
        local slot = { species = v:u16(at + 12), level = v:u8(at + 16), pid = v:u32(at + 8), ivs = ivs,
          hp = v:u16(at + 14), active = true, loc = v:u8(96 + id) + 1 }
        slot.map = Roamer.ROUTES[slot.loc]
        local status = v:u8(at + 17)
        if status % 8 > 0 then slot.status, slot.sleep = "sleep", status % 8 end
        for _, row in ipairs(STATUS) do if floor(status / row[2]) % 2 == 1 then slot.status = row[1] break end end
        p.roamers[tostring(id)] = slot
      end
    end
    if v:u32(8) ~= 0 then
      p.roamers.history = { v:u32(8), v:u32(12) ~= 0 and v:u32(12) or nil }
    end
    Roamer.prepare(ctx.cart, p)
    p.swarm = { on = v:u8(100) ~= 0 or nil, seed = v:u32(0) }
    p.repel = v:u8(101) > 0 and min(250, v:u8(101)) or nil
    p.flute = v:u8(103) > 0 and min(2, v:u8(103)) or nil
  end,
  write = function(v, p)
    for id = 0, 3 do
      local at, slot = 16 + id * 20, p.roamers and p.roamers[tostring(id)]
      if slot and slot.active then
        local bits, status = 0, 0
        for i = 1, 6 do bits = bits + slot.ivs[i] * 32 ^ (i - 1) end
        if slot.status == "sleep" then status = math.max(1, min(7, slot.sleep or 1)) end
        for _, row in ipairs(STATUS) do if slot.status == row[1] then status = row[2] end end
        v:put32(at + 4, bits)
        v:put32(at + 8, slot.pid)
        v:put16(at + 12, slot.species)
        v:put16(at + 14, slot.hp)
        v:put8(at + 16, slot.level)
        v:put8(at + 17, status)
        v:put8(at + 18, 1)
        v:put8(96 + id, (slot.loc or 1) - 1)
      elseif v:u8(at + 18) == 1 then v:fill(at, 20) end
    end
    local history = p.roamers and p.roamers.history or {}
    v:put32(8, history[1] or 0)
    v:put32(12, history[2] or 0)
    if p.swarm and p.swarm.seed then v:put32(0, p.swarm.seed % 4294967296) end
    v:put8(100, p.swarm and p.swarm.on and 1 or 0)
    v:put8(101, p.repel or 0)
    v:put8(103, p.flute or 0)
  end,
}

-- include/save_pokegear.h:41
sections.POKEGEAR = {
  read = function(v, p, ctx)
    p.gearCard = min(3, v:u8(0))
    p.radioX, p.radioY = v:u8(2), v:u8(3)
    p.gearSkin = min(5, v:bits(6, 2, 7))
    p.mapCard, p.radioCard = v:bits(6, 9, 1) == 1 or nil, v:bits(6, 10, 1) == 1 or nil
    p.mapUnlock = v:bits(6, 11, 2)
    p.contacts, p.phoneOrder = {}, {}
    for i = 0, 74 do
      local id = v:u8(0x60C + i)
      if id == 0xFF then break end
      if id < 75 and (id > 0 or p.gear) and not p.contacts[tostring(id)] then
        p.contacts[tostring(id)] = true
        p.phoneOrder[#p.phoneOrder + 1] = id
      end
    end
    p.calls = {}
    for i = 0, 12 do if v:flag(0x606, i) then p.calls[tostring(i)] = 1 end end
    p.savings = min(999999, v:u32(0x5F8))
    Memory.readPhone(v, p, ctx)
  end,
  write = function(v, p)
    v:put8(0, p.gearCard or 3)
    v:put8(2, floor(p.radioX or 128) % 256)
    v:put8(3, floor(p.radioY or 128) % 256)
    v:putBits(6, 2, 7, p.gearSkin or 0)
    v:putBits(6, 9, 1, p.mapCard and 1 or 0)
    v:putBits(6, 10, 1, p.radioCard and 1 or 0)
    v:putBits(6, 11, 2, min(2, p.mapUnlock or 0))
    local list, known = {}, {}
    local function add(id)
      if not known[id] and (p.contacts[tostring(id)] or id == 0) then known[id], list[#list + 1] = true, id end
    end
    for _, id in ipairs(p.phoneOrder or {}) do add(id) end
    for id = 0, 74 do add(id) end
    for i = 0, 74 do v:put8(0x60C + i, list[i + 1] or 0xFF) end
    for i = 0, 12 do v:putFlag(0x606, i, p.calls and p.calls[tostring(i)] ~= nil) end
    v:put32(0x5F8, p.savings or 0)
    Memory.writePhone(v, p)
  end,
}

-- include/apricorn_internal.h:55
sections.APRICORN = {
  read = function(v, p)
    p.apricorns = {}
    for i = 0, 6 do if v:u8(i) > 0 then p.apricorns[tostring(i)] = min(99, v:u8(i)) end end
    if v:u8(7) > 0 then p.kurt = { apricorn = min(6, v:u8(8)), quantity = min(99, v:u8(7)) } end
    Memory.readJuice(v, p)
  end,
  write = function(v, p)
    for i = 0, 6 do v:put8(i, min(99, p.apricorns and p.apricorns[tostring(i)] or 0)) end
    v:put8(7, p.kurt and p.kurt.quantity or 0)
    v:put8(8, p.kurt and p.kurt.apricorn or 0)
    Memory.writeJuice(v, p)
  end,
}

-- include/pokemon_storage_system.h:12
sections.PC = {
  read = function(v, p, ctx)
    p.box, p.boxNames, p.boxWallpapers, p.wallpapers = {}, {}, {}, {}
    p.activeBox = min(17, v:u32(0x12000)) + 1
    for box = 0, 17 do
      for slot = 0, 29 do
        local record = mon(ctx, v, box * 0x1000 + slot * 136, 136, "PC", box * 30 + slot + 1)
        if record then
          record.pcSlot = box * 30 + slot + 1
          p.box[#p.box + 1] = record
        end
      end
      local label, key = name(v, 0x12008 + box * 40, 20, "PC", "boxName"), tostring(box + 1)
      if label ~= Rules.message(ctx.cart, 24, 6 + box) and label:find("%S") then p.boxNames[key] = label end
      local paper = v:u8(0x122D8 + box)
      if paper ~= box % 16 then p.boxWallpapers[key] = min(23, paper) end
    end
    for i = 0, 7 do if v:flag(0x122EA, i) then p.wallpapers[tostring(i)] = true end end
  end,
  write = function(v, p, ctx)
    local slots = require("src.core.game4.battle.Roster").boxSlots(p)
    v:put32(0x12000, (p.activeBox or 1) - 1)
    for box = 0, 17 do
      for slot = 0, 29 do
        local at, record = box * 0x1000 + slot * 136, slots[box * 30 + slot + 1]
        if record then putMon(ctx, v, at, 136, record, "PC", box * 30 + slot + 1)
        else
          local plain = Mon.unpack(v:sub(at, 136), true)
          if not plain or Mon.decode(plain, 4).species ~= 0 then v:set(at, Blank.mon(136)) end
        end
      end
      local key = tostring(box + 1)
      putName(v, 0x12008 + box * 40, 20, p.boxNames and p.boxNames[key] or Rules.message(ctx.cart, 24, 6 + box),
        "PC", "boxName")
      v:put8(0x122D8 + box, p.boxWallpapers and p.boxWallpapers[key] or box % 16)
    end
    for i = 0, 7 do v:putFlag(0x122EA, i, p.wallpapers and p.wallpapers[tostring(i)] == true) end
  end,
}

-- include/safari_zone.h:39
sections.SAFARI = {
  read = function(v, p)
    local state = { sets = {}, levels = {}, unlock = min(4, v:bits(0x5F8, 8, 6)), passed = v:u8(0x5F8),
      told = v:u16(0x5FA) > 0 and v:u16(0x5FA) or nil }
    for i = 0, 1 do
      local set, laid = {}, false
      for j = 0, 5 do
        local at = i * 0x2E8 + j * 0x7A
        local place = { area = min(11, v:u8(at)), objects = {} }
        for k = 0, min(30, v:u8(at + 1)) - 1 do
          local spot = at + 2 + k * 4
          place.objects[k + 1] = { id = min(23, v:u8(spot)), x = v:u8(spot + 1), y = v:u8(spot + 2), z = v:u8(spot + 3) }
        end
        laid, set[j + 1] = laid or place.area > 0, place
      end
      if laid then state.sets[i + 1] = set end
    end
    for id = 0, 11 do
      if v:u8(0x2DC + id) > 0 then state.levels[tostring(id)] = v:u8(0x2DC + id) end
    end
    if v:bits(0x5F8, 14, 2) == 1 and state.sets[2] then state.active = 2 end
    if state.sets[1] then p.safari = state end
  end,
  write = function(v, p)
    local state = p.safari
    if not state or not state.sets then return end
    for i = 0, 1 do
      for j, place in ipairs(state.sets[i + 1] or {}) do
        local at = i * 0x2E8 + (j - 1) * 0x7A
        local objects = place.objects or {}
        for k = 1, math.max(#objects, v:u8(at + 1)) do
          local spot, object = at + 2 + (k - 1) * 4, objects[k] or { id = 0, x = 0, y = 0, z = 0 }
          v:put8(spot, object.id)
          v:put8(spot + 1, object.x)
          v:put8(spot + 2, object.y)
          v:put8(spot + 3, object.z)
        end
        v:put8(at, place.area)
        v:put8(at + 1, #objects)
      end
    end
    for id = 0, 11 do v:put8(0x2DC + id, state.levels and state.levels[tostring(id)] or 0) end
    v:put8(0x5F8, state.passed or 0)
    v:putBits(0x5F8, 8, 6, state.unlock or 0)
    v:putBits(0x5F8, 14, 2, state.active == 2 and 1 or 0)
    v:put16(0x5FA, (state.told or 0) % 65536)
  end,
}

local ORDER = { "SYSINFO", "PLAYERDATA", "FLAGS", "FIELD", "PARTY", "BAG", "POKEDEX", "DAYCARE", "MISC", "MAILBOX", "GAMESTATS",
  "SEALCASE", "ROAMER", "POKEGEAR", "APRICORN", "SAFARI", "EASYCHAT", "SPRIBBONS", "CHATOT", "TRAINERCARD", "PHOTO",
  "DRESSUP", "MYSTERYGIFT", "FRONTIER", "POKEATHLON", "PKATHFRIEND", "PC" }
for _, group in ipairs({ Album.sections, Feats.sections }) do
  for section, codec in pairs(group) do sections[section] = codec end
end

local function starter(p)
  local first = p.vars[tostring(STARTER_VAR)]
  if first ~= 152 and first ~= 155 and first ~= 158 then return end
  p.starter = first
  local lists = { p.party, p.box, p.daycare.mons }
  for _, list in ipairs(lists) do
    for _, record in ipairs(list) do
      if record.species >= first and record.species <= first + 2 and not record.otId and record.metLevel == 5
          and record.metLocation == 126 and record.ball == 4 then
        record.isStarter = true
        for _, key in ipairs({ "hp", "maxHp", "level", "experience", "pp" }) do p[key] = record[key] end
        return
      end
    end
  end
  p.level, p.experience, p.hp, p.maxHp, p.pp = 5, 135, 1, 1, {}
end

local function eachEgg(p, run)
  for _, list in ipairs({ p.party or {}, p.box or {} }) do
    for _, record in ipairs(list) do if record.egg then run(record) end end
  end
end

-- src/field/scrcmd_pokemon_misc.c:1075
local function elm(p, v)
  if v:u32(0x2D8) == 0 then return end
  eachEgg(p, function(record)
    if record.species == TOGEPI and record.pid == v:u32(0x2D8) then record.gift = "togepi" end
  end)
end

local function putElm(p, v)
  eachEgg(p, function(record)
    if record.gift == "togepi" then
      v:put32(0x2D8, record.pid)
      v:put8(0x2DC, record.gender or 0)
    end
  end)
end

local MONTHS = { Jan = 1, Feb = 2, Mar = 3, Apr = 4, May = 5, Jun = 6, Jul = 7, Aug = 8, Sep = 9, Oct = 10, Nov = 11,
  Dec = 12 }
local function started(p)
  local month, day, year = tostring(p.started):match("^(%a%a%a) (%d+), (%d+)$")
  if not MONTHS[month] then return os.time() end
  local days, y, m = 0, tonumber(year), MONTHS[month]
  for i = 1970, y - 1 do days = days + ((i % 4 == 0 and (i % 100 ~= 0 or i % 400 == 0)) and 366 or 365) end
  for i = 1, m - 1 do
    days = days + (i == 2 and ((y % 4 == 0 and (y % 100 ~= 0 or y % 400 == 0)) and 29 or 28)
      or (i == 4 or i == 6 or i == 9 or i == 11) and 30 or 31)
  end
  return (days + tonumber(day) - 1) * 86400
end

local function guarded(run)
  local ok, result = pcall(run)
  if ok then return result end
  if type(result) == "table" and result.section then return nil, result end
  return nil, { section = "internal", field = "error", detail = tostring(result) }
end

local function context(cart, p, image)
  return { cart = cart, p = p, image = image, trees = function() return trees(cart) end,
    phone = function()
      p.phone = p.phone or {}
      return p.phone
    end }
end

function HeartGoldSave.read(cart, data)
  local image, why = HeartGoldImage.open(data)
  if not image then return nil, { section = "file", field = why } end
  if image:version() ~= cart.version then return nil, { section = "file", field = "unknown" } end
  return guarded(function()
    local p = { engine = "game4", version = cart.version, schema = 1, fieldVersion = 2, wins = 0, taken = {}, dir = "down" }
    local ctx = context(cart, p, image)
    for _, section in ipairs(ORDER) do sections[section].read(image:chunk(section), p, ctx) end
    Album.readHall(image, p, ctx)
    starter(p)
    elm(p, image:chunk("MISC"))
    p.started = os.date("!%b %d, %Y", EPOCH + image:chunk("SYSINFO"):u32(0x34))
    return p
  end)
end

local function unmoved(ctx)
  if ctx.image.fresh then return false end
  local at, state, waking = where(ctx, ctx.image)
  local p = ctx.p
  if waking then return false end
  if at.map ~= p.map or at.x ~= p.x or at.z ~= p.z or at.dir ~= p.dir then return false end
  if (state == 1 and "bike" or state == 2 and "surf" or nil) ~= p.travel then return false end
  local v = ctx.image:chunk("FLAGS")
  local before = v:sub(0, 0x44C)
  sections.FLAGS.write(v, p, ctx)
  local still = v:sub(0, 0x44C) == before
  v:set(0, before)
  return still
end

function HeartGoldSave.belongs(image, p)
  local found, was = {}, p.cartOwner or p
  return image:version() == p.version and pcall(sections.PLAYERDATA.read, image:chunk("PLAYERDATA"), found)
    and found.name == was.name and found.trainerId == was.trainerId and found.secretId == (was.secretId or 0)
end

function HeartGoldSave.write(cart, p, template)
  if p.version and p.version ~= cart.version then return nil, { section = "file", field = "unknown" } end
  local image, why
  if template then
    image, why = HeartGoldImage.open(template)
    if not image then return nil, { section = "file", field = why } end
    if image:version() ~= cart.version then return nil, { section = "file", field = "unknown" } end
  else image = Blank.new(p, started(p), cart) end
  return guarded(function()
    local ctx = context(cart, p, image)
    ctx.still = unmoved(ctx)
    for _, section in ipairs(ORDER) do sections[section].write(image:chunk(section), p, ctx) end
    Album.writeHall(image, p, ctx)
    putElm(p, image:chunk("MISC"))
    return image:data()
  end)
end

return HeartGoldSave
