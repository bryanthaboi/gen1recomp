local bit = require("bit")
local Blank = require("src.save_convert.ds.BlackBlank")
local BlackImage = require("src.save_convert.ds.BlackImage")
local BlackMon = require("src.save_convert.ds.BlackMon")
local BlackPlaces = require("src.save_convert.ds.BlackPlaces")
local Feats = require("src.save_convert.ds.BlackRecords")
local Inventory = require("src.core.game5.Inventory")
local Letters = require("src.save_convert.ds.BlackMail")
local Mon = require("src.save_convert.ds.Mon")
local Text = require("src.save_convert.ds.Text")
local BlackSave = {}

local floor, min, max = math.floor, math.min, math.max
local STARTERS = { [0] = 495, 498, 501 }
local FLAGS, FLAG_COUNT, VARS, FIRST_VAR = 0x27C, 0xB60, 0x13E, 0x4000
local TRAINERS, TRAINER_COUNT = 0x58C, 615
local POTION_GIFT, GAME_CLEAR, CONTINUE = 0x84, 0x960, 0x966
local MAP, PHONES = 442, { boy = 621, girl = 626 }
local COUNTERS = { [4] = "balls", [17] = "potions" }
-- Each pocket's number in the item records, its place and its slots.
local POCKETS = { { 0, 0, 310 }, { 4, 0x4D8, 83 }, { 2, 0x624, 109 }, { 1, 0x7D8, 48 }, { 3, 0x898, 64 } }
-- ARM9 0x0209de4c: the species whose forms the Pokédex counts.
local FORMS = { { 201, 28 }, { 386, 4 }, { 492, 2 }, { 487, 2 }, { 479, 6 }, { 422, 2 }, { 423, 2 }, { 412, 3 }, { 413, 3 },
  { 351, 4 }, { 421, 2 }, { 585, 4 }, { 586, 4 }, { 648, 2 }, { 555, 2 }, { 550, 2 } }

local function stop(section, field, detail)
  error({ section = section, field = field, detail = detail }, 0)
end

local function alike(a, b)
  if type(a) ~= "table" or type(b) ~= "table" then return a == b end
  for key, value in pairs(a) do if not alike(value, b[key]) then return false end end
  for key in pairs(b) do if a[key] == nil then return false end end
  return true
end

local function name(v, at, count, section, field)
  local units = {}
  for i = 0, count - 1 do
    local unit = v:u16(at + i * 2)
    if unit == 0xFFFF then break end
    units[#units + 1] = unit
  end
  local text, bad = Text.read(units, 5)
  if not text then stop(section, field, bad) end
  return text
end

local function putName(v, at, count, text, section, field)
  if v:u16(at) ~= 0 and name(v, at, count, section, field) == text then return end
  local units, bad = Text.write(text, 5, count - 1)
  if not units then stop(section, field, bad) end
  v:fill(at, count * 2)
  for i, unit in ipairs(units) do v:put16(at + i * 2 - 2, unit) end
  v:put16(at + #units * 2, 0xFFFF)
end

local function readMon(v, at, size, ctx, section)
  local plain, ok = Mon.unpack(v:sub(at, size), true)
  if not ok then stop(section, "checksum", at) end
  if not plain:find("[^%z]") then return nil end
  local raw = Mon.decode(plain, 5)
  if raw.species == 0 then return nil end
  local record, field, detail = BlackMon.fromRaw(ctx.data, ctx.p, raw)
  if not record then stop(section, field, detail) end
  return record, raw
end

local function putMon(v, at, size, record, ctx, section)
  if not record then
    v:set(at, size == Mon.BOX and Blank.EMPTY_BOX or Blank.EMPTY_PARTY)
    return
  end
  local ok, before = pcall(readMon, v, at, size, ctx, section)
  if ok and before and alike(before, record) then return end
  local bytes, field, detail = BlackMon.pack(ctx.data, ctx.p, record, size ~= Mon.BOX)
  if not bytes then stop(section, field, detail) end
  v:set(at, bytes)
end

local sections = { PLACE = BlackPlaces, BLOCK66 = require("src.save_convert.ds.BlackFame"),
  CARD = require("src.save_convert.ds.BlackCard") }
for section, codec in pairs(Feats) do sections[section] = codec end

local function saved(v)
  local low, high = v:u16(0x28), v:u16(0x2A)
  local date = { year = 2000 + low % 128, month = floor(low / 128) % 16, day = floor(low / 2048), hour = high % 32,
    min = floor(high / 32) % 64 }
  return date.month >= 1 and date.month <= 12 and date.day >= 1 and date or nil
end

-- Overlay 10 0x02168f60: the last time the game looked at the clock, which its daily events count from.
local FIRST = os.time({ year = 2000, month = 1, day = 1, hour = 12 })
local function looked(v, date)
  for i, value in ipairs({ date.year - 2000, date.month, date.day, date.wday - 1, date.hour, date.min, date.sec }) do
    v:put32(0x10 + i * 4, value)
  end
  local noon = os.time({ year = date.year, month = date.month, day = date.day, hour = 12 })
  v:put32(0x30, max(0, floor((noon - FIRST) / 86400 + 0.5)))
end

sections.TRAINER = {
  read = function(v, p, ctx)
    p.name = name(v, 4, 8, "TRAINER", "name")
    p.trainerId, p.secretId = v:u16(0x14), v:u16(0x16)
    p.gender = v:u8(0x21) == 1 and "girl" or "boy"
    p.speed = min(2, v:bits(0, 0, 4)) + 1
    p.mono = v:bits(0, 4, 2) == 1
    p.setStyle, p.noScene = v:bits(0, 6, 1) == 1 or nil, v:bits(0, 7, 1) == 1 or nil
    p.noIrSave = v:bits(0, 9, 1) == 0 or nil
    p.playtime = v:u16(0x24) * 3600 + v:u8(0x26) * 60 + v:u8(0x27)
    local date = saved(v)
    if date then
      local last = os.time(date)
      if last and last <= os.time() then
        local day = os.date("*t", last)
        p.clock.last = last
        ctx.services.day, ctx.services.month = day.year * 1000 + day.yday, day.year * 12 + day.month
      end
    end
  end,
  write = function(v, p, ctx)
    putName(v, 4, 8, p.name, "TRAINER", "name")
    v:put16(0x14, p.trainerId)
    v:put16(0x16, p.secretId or 0)
    v:put8(0x21, p.gender == "girl" and 1 or 0)
    v:putBits(0, 0, 4, p.speed - 1)
    v:putBits(0, 4, 2, p.mono and 1 or 0)
    v:putBits(0, 6, 1, p.setStyle and 1 or 0)
    v:putBits(0, 7, 1, p.noScene and 1 or 0)
    v:putBits(0, 9, 1, p.noIrSave and 0 or 1)
    local seconds = floor(min(p.playtime, 999 * 3600 + 3599))
    v:put16(0x24, floor(seconds / 3600))
    v:put8(0x26, floor(seconds / 60) % 60)
    v:put8(0x27, seconds % 60)
    if ctx.still then return end
    local last = p.clock.last > 0 and p.clock.last or os.time()
    local date, was = os.date("*t", last), saved(v)
    if ctx.image.fresh or not was or os.time(was) ~= last then looked(ctx.image:chunk("STARTED"), date) end
    v:put16(0x28, min(99, max(0, date.year - 2000)) + date.month * 128 + date.day * 2048)
    v:put16(0x2A, v:u16(0x2A) - v:u16(0x2A) % 2048 + date.hour + date.min * 32)
  end,
}

sections.BOXES = {
  read = function(v, p)
    p.activeBox = v:u8(0) < 24 and v:u8(0) + 1 or 1
    p.boxNames, p.boxWallpapers = {}, {}
    for box = 1, 24 do
      local text = name(v, 4 + (box - 1) * 0x28, 20, "BOXES", "name")
      if text ~= "" and text ~= "BOX " .. box then
        p.boxNames[tostring(box)] = select(2, text:gsub("[^\128-\191]", "")) <= 8 and text
          or require("src.core.TextClip").clip and text:sub(1, 8) or text
      end
      local paper = v:u8(0x3C3 + box)
      if paper ~= (box - 1) % 16 and paper < 24 then p.boxWallpapers[tostring(box)] = paper end
    end
    p.boxThemes = v:u8(0x3DC) % 4
    local count = v:u8(0x3DD)
    p.boxCount = (count == 8 or count == 16) and count or 24
  end,
  write = function(v, p)
    v:put8(0, (p.activeBox or 1) - 1)
    for box = 1, 24 do
      local key = tostring(box)
      putName(v, 4 + (box - 1) * 0x28, 20, p.boxNames and p.boxNames[key] or "BOX " .. box, "BOXES", "name")
      v:put8(0x3C3 + box, p.boxWallpapers and p.boxWallpapers[key] or (box - 1) % 16)
    end
    v:put8(0x3DC, p.boxThemes or 0)
    local count = p.boxCount or 24
    for box, mons in pairs(p.boxes) do
      if next(mons) and box > count then count = box > 16 and 24 or 16 end
    end
    v:put8(0x3DD, count)
  end,
}

for box = 1, 24 do
  local section = "BOX" .. box
  sections[section] = {
    read = function(v, p, ctx)
      for slot = 1, 30 do
        local mon = readMon(v, (slot - 1) * Mon.BOX, Mon.BOX, ctx, section)
        if mon then
          p.boxes[box] = p.boxes[box] or {}
          p.boxes[box][slot] = mon
        end
      end
    end,
    write = function(v, p, ctx)
      for slot = 1, 30 do
        putMon(v, (slot - 1) * Mon.BOX, Mon.BOX, p.boxes[box] and p.boxes[box][slot], ctx, section)
      end
    end,
  }
end

sections.PARTY = {
  read = function(v, p, ctx)
    for i = 0, min(6, v:u32(4)) - 1 do
      p.party[#p.party + 1] = readMon(v, 8 + i * Mon.PARTY[5], Mon.PARTY[5], ctx, "PARTY")
    end
  end,
  write = function(v, p, ctx)
    v:put32(4, #p.party)
    for i = 0, 5 do putMon(v, 8 + i * Mon.PARTY[5], Mon.PARTY[5], p.party[i + 1], ctx, "PARTY") end
    if #p.party > 0 then v:put32(0x530, 1) end
  end,
}

local function held(p)
  local list = {}
  for id, count in pairs(p.inventory) do list[id] = count end
  for id, key in pairs(COUNTERS) do if p[key] > 0 then list[id] = p[key] end end
  if p.townMap then list[MAP] = 1 end
  if p.stage >= 2 then list[PHONES[p.gender]] = 1 end
  return list
end

sections.BAG = {
  read = function(v, p)
    p.bagOrder = {}
    for _, pocket in ipairs(POCKETS) do
      for i = 0, pocket[3] - 1 do
        local id, count = v:u16(pocket[2] + i * 4), min(999, v:u16(pocket[2] + i * 4 + 2))
        if id >= 1 and id <= 626 and count > 0 then
          p.bagOrder[#p.bagOrder + 1] = id
          if COUNTERS[id] then p[COUNTERS[id]] = min(999, p[COUNTERS[id]] + count)
          elseif id == MAP then p.townMap = true
          elseif not (id == PHONES[p.gender] and p.stage >= 2) then
            p.inventory[id] = min(999, (p.inventory[id] or 0) + count)
          end
        end
      end
    end
    if p.balls > 0 and p.stage == 4 then p.stage = 5 end
  end,
  write = function(v, p, ctx)
    local list = held(p)
    for _, pocket in ipairs(POCKETS) do
      local order, mine = {}, {}
      for _, id in ipairs(p.bagOrder or {}) do
        if list[id] and not mine[id] and Inventory.info(ctx.cart, id).pocket == pocket[1] then
          order[#order + 1], mine[id] = id, true
        end
      end
      for i = 0, pocket[3] - 1 do
        local id = v:u16(pocket[2] + i * 4)
        if list[id] and not mine[id] then order[#order + 1], mine[id] = id, true end
      end
      local fresh = {}
      for id in pairs(list) do
        if not mine[id] and Inventory.info(ctx.cart, id).pocket == pocket[1] then fresh[#fresh + 1] = id end
      end
      table.sort(fresh)
      for _, id in ipairs(fresh) do order[#order + 1] = id end
      if #order > pocket[3] then stop("BAG", "slots", #order) end
      for i = 0, pocket[3] - 1 do
        local id = order[i + 1]
        v:put16(pocket[2] + i * 4, id or 0)
        v:put16(pocket[2] + i * 4 + 2, id and list[id] or 0)
      end
    end
  end,
}

-- The staged opening and the event numbers it stands for: script/Opening.lua.
local function stage(p)
  local vars = p.vars
  if (vars[0x4081] or 0) < 2 then return 0 end
  for _, row in ipairs({ { 5, 0x407C }, { 4, 0x4079 }, { 3, 0x4078 }, { 2, 0x4085 } }) do
    if (vars[row[2]] or 0) >= 1 then return row[1] end
  end
  return 1
end
function BlackSave.progress(p)
  local at = stage(p)
  return at, at > 0 and STARTERS[p.vars[0x4030] or 0] or nil
end

sections.EVENTS = {
  read = function(v, p, ctx)
    for i = 0, VARS - 1 do
      local value = v:u16(i * 2)
      if value ~= 0 then p.vars[FIRST_VAR + i] = value end
    end
    p.vars[0x4037] = p.vars[0x4037] or 0
    for id = 0, FLAG_COUNT - 1 do
      if v:flag(FLAGS, id) and id ~= CONTINUE then
        if id > TRAINERS and id <= TRAINERS + TRAINER_COUNT then p.defeatedTrainers[id - TRAINERS] = true
        else p.flags[id] = true end
      end
    end
    p.stage = stage(p)
    if p.stage > 0 then
      p.starter = STARTERS[p.vars[0x4030] or 0]
      if not p.starter then stop("EVENTS", "starter", p.vars[0x4030]) end
    end
    p.potionGift = p.flags[POTION_GIFT]
    p.postgame = p.flags[GAME_CLEAR] == true
    p.credits = p.postgame and 1 or 0
    for _, place in ipairs(ctx.places()) do
      if place.flag and p.flags[place.flag] then ctx.services.visited[place.zone] = true end
    end
  end,
  write = function(v, p, ctx)
    for i = 0, VARS - 1 do v:put16(i * 2, p.vars[FIRST_VAR + i] or 0) end
    for id = 0, FLAG_COUNT - 1 do
      local trainer = id > TRAINERS and id <= TRAINERS + TRAINER_COUNT and p.defeatedTrainers
        and p.defeatedTrainers[id - TRAINERS]
      v:putFlag(FLAGS, id, p.flags[id] == true or trainer == true)
    end
    if p.potionGift then v:putFlag(FLAGS, POTION_GIFT, true) end
    if p.postgame then v:putFlag(FLAGS, GAME_CLEAR, true) end
    for _, place in ipairs(ctx.places()) do
      if place.flag and ctx.services.visited[place.zone] then v:putFlag(FLAGS, place.flag, true) end
    end
    v:putFlag(FLAGS, CONTINUE, not ctx.still)
  end,
}

-- Overlay 10 0x02172508
local TICKETS = { capsule = { 0xB8, 20100325 }, liberty = { 0xBC, 20100406 } }
local function ticket(p, key)
  return bit.bxor(bit.tobit(key), bit.tobit(p.trainerId + (p.secretId or 0) * 65536)) % 4294967296
end

sections.MISC = {
  read = function(v, p, ctx)
    p.money = min(9999999, v:u32(0))
    for i = 1, 8 do if v:flag(4, i - 1) then p.badges[i] = true end end
    for key, row in pairs(TICKETS) do
      if v:u32(row[1]) == ticket(p, row[2]) then
        ctx.services.tickets = ctx.services.tickets or {}
        ctx.services.tickets[key] = true
      end
    end
  end,
  write = function(v, p, ctx)
    v:put32(0, p.money)
    for i = 1, 8 do v:putFlag(4, i - 1, p.badges[i] == true) end
    local tickets = ctx.services.tickets or {}
    for key, row in pairs(TICKETS) do
      if tickets[key] then v:put32(row[1], ticket(p, row[2]))
      elseif v:u32(row[1]) == ticket(p, row[2]) then v:put32(row[1], 0) end
    end
  end,
}

local LOOKS = { { 1, 0x5C, 0x1AC }, { 2, 0xB0, 0x200 }, { 4, 0x104, 0x254 }, { 8, 0x158, 0x2A8 } }
local SEEN, SHINY, SHOWN, SHINY_SHOWN, LANGUAGES = 0x2FC, 0x305, 0x30E, 0x317, 0x320
local formAt = {}
do
  local at = 0
  for _, row in ipairs(FORMS) do formAt[row[1]], at = { at, row[2] }, at + row[2] end
end

local function usual(data, id) return data:personal(id).genderRatio == 254 and 2 or 1 end

sections.POKEDEX = {
  read = function(v, p, ctx)
    p.nationalDex, p.dexUpgrade = v:flag(4, 0) or nil, v:bits(4, 1, 10) > 0 or nil
    p.seenForms, p.seenLooks, p.seenShinyForms, p.dexShown, p.dexLanguages = {}, {}, {}, {}, {}
    for id = 1, 649 do
      local key, looks, shown = tostring(id), 0, nil
      for _, look in ipairs(LOOKS) do
        if v:flag(look[2], id - 1) then looks = looks + look[1] end
        if v:flag(look[3], id - 1) then shown = shown or look[1] end
      end
      local caught = v:flag(8, id - 1)
      if caught then p.caught[key] = true end
      if looks > 0 or caught then
        p.seen[key] = true
        if looks > 0 then p.seenLooks[key] = looks end
        local forms, count = formAt[id], ctx.data:personal(id).forms or 1
        local seen, shiny, form = 0, 0, 0
        for i = 0, forms and min(count, forms[2]) - 1 or -1 do
          if v:flag(SEEN, forms[1] + i) then seen = seen + 2 ^ i end
          if v:flag(SHINY, forms[1] + i) then shiny = shiny + 2 ^ i end
          if v:flag(shown and shown > 2 and SHINY_SHOWN or SHOWN, forms[1] + i) then form = i end
        end
        if not forms and looks >= 4 then shiny = 1 end
        if seen == 0 and (shiny == 0 or not forms) then seen = 1 end
        if seen > 0 then p.seenForms[key] = seen end
        if shiny > 0 then p.seenShinyForms[key] = shiny end
        if shown then p.dexShown[key] = { form = form, look = shown } end
        local spoken = 0
        for i = 0, id <= 493 and 6 or -1 do
          if v:flag(LANGUAGES, 7 * (id - 1) + i) then spoken = spoken + 2 ^ i end
        end
        if spoken > 0 then p.dexLanguages[key] = spoken end
      end
    end
  end,
  write = function(v, p, ctx)
    v:putFlag(4, 0, p.nationalDex == true)
    if p.dexUpgrade then
      if v:bits(4, 1, 10) == 0 then v:putBits(4, 1, 10, 1) end
    else v:putBits(4, 1, 10, 0) end
    for id = 1, 649 do
      local key = tostring(id)
      local seen, caught = p.seen[key] == true or p.caught[key] == true, p.caught[key] == true
      local looks = seen and (p.seenLooks and p.seenLooks[key] or usual(ctx.data, id)) or 0
      local shown = seen and p.dexShown and p.dexShown[key] or nil
      if seen and not shown then
        for _, look in ipairs(LOOKS) do
          if not shown and looks % (look[1] * 2) >= look[1] then shown = { form = 0, look = look[1] } end
        end
      end
      v:putFlag(8, id - 1, caught)
      for _, look in ipairs(LOOKS) do
        v:putFlag(look[2], id - 1, looks % (look[1] * 2) >= look[1])
        v:putFlag(look[3], id - 1, shown ~= nil and shown.look == look[1])
      end
      local forms = formAt[id]
      if forms then
        local shiny = seen and p.seenShinyForms and p.seenShinyForms[key] or 0
        local plain = seen and (p.seenForms and p.seenForms[key] or shiny == 0 and 1) or 0
        for i = 0, forms[2] - 1 do
          local mine = shown ~= nil and shown.form == i
          v:putFlag(SEEN, forms[1] + i, floor(plain / 2 ^ i) % 2 == 1)
          v:putFlag(SHINY, forms[1] + i, floor(shiny / 2 ^ i) % 2 == 1)
          v:putFlag(SHOWN, forms[1] + i, mine and shown.look <= 2)
          v:putFlag(SHINY_SHOWN, forms[1] + i, mine and shown.look > 2)
        end
      end
      local spoken = caught and (p.dexLanguages and p.dexLanguages[key] or 2) or 0
      for i = 0, id <= 493 and 6 or -1 do
        v:putFlag(LANGUAGES, 7 * (id - 1) + i, floor(spoken / 2 ^ i) % 2 == 1)
      end
    end
  end,
}

local function learn(data, mon, from)
  for _, entry in ipairs(data:personal(mon.id, mon.form).learn) do
    if entry.level > from and entry.level <= mon.level then
      local known
      for _, move in ipairs(mon.moves) do known = known or move.id == entry.id end
      if not known then
        if #mon.moves == 4 then table.remove(mon.moves, 1) end
        mon.moves[#mon.moves + 1] = { id = entry.id, pp = data:move(entry.id).pp }
      end
    end
  end
end

local function atLevel(data, mon, level, experience)
  local out = {}
  for key, value in pairs(mon) do out[key] = value end
  out.level, out.exp = level, experience
  out.maxHp = data:stat(out, 1)
  out.hp = mon.hp == mon.maxHp and out.maxHp or min(mon.hp, out.maxHp)
  return out
end

-- A Pokémon as it was left, then the experience it gained.
local STAY = 0xE4
sections.DAYCARE = {
  read = function(v, p, ctx)
    for i = 0, 1 do
      if v:u32(i * STAY) == 1 then
        local mon = readMon(v, i * STAY + 4, Mon.PARTY[5], ctx, "DAYCARE")
        if mon then
          local curve, left = ctx.data:personal(mon.id, mon.form).exp, mon.level
          local total = min(curve[100], mon.exp + v:u32(i * STAY + 0xE0))
          local level = left
          while level < 100 and curve[level + 1] <= total do level = level + 1 end
          mon = atLevel(ctx.data, mon, level, total)
          learn(ctx.data, mon, left)
          ctx.services.care[#ctx.services.care + 1] = { mon = mon, level = left }
        end
      end
    end
    ctx.services.eggWaiting = #ctx.services.care == 2 and v:u32(0x1C8) % 2 == 1 or nil
  end,
  write = function(v, p, ctx)
    local before = { services = { care = {} } }
    before.stays = before.services.care
    local same = pcall(sections.DAYCARE.read, v, before,
      { data = ctx.data, p = p, services = before.services }) and alike(before.stays, ctx.services.care)
    for i = 0, same and -1 or 1 do
      local stay = ctx.services.care[i + 1]
      v:put32(i * STAY, stay and 1 or 0)
      local gained = 0
      if stay then
        local start = ctx.data:personal(stay.mon.id, stay.mon.form).exp[stay.level]
        gained = stay.mon.exp - start
        if stay.level == stay.mon.level then start, gained = stay.mon.exp, 0 end
        putMon(v, i * STAY + 4, Mon.PARTY[5], atLevel(ctx.data, stay.mon, stay.level, start), ctx, "DAYCARE")
      else v:fill(i * STAY + 4, Mon.PARTY[5]) end
      v:put32(i * STAY + 0xE0, gained)
    end
    v:putFlag(0x1C8, 0, ctx.services.eggWaiting == true)
  end,
}

sections.BATTLEBOX = {
  read = function(v, p, ctx)
    local mons = {}
    for i = 0, 5 do mons[#mons + 1] = readMon(v, i * Mon.BOX, Mon.BOX, ctx, "BATTLEBOX") end
    if #mons > 0 then p.battleBox = { mons = mons, locked = v:u8(0x358) ~= 0 or nil } end
  end,
  write = function(v, p, ctx)
    local team = p.battleBox or { mons = {} }
    for i = 0, 5 do putMon(v, i * Mon.BOX, Mon.BOX, team.mons[i + 1], ctx, "BATTLEBOX") end
    if (v:u8(0x358) ~= 0) ~= (team.locked == true) then v:put8(0x358, team.locked and 1 or 0) end
  end,
}

sections.MAIL = {
  read = function(v, p)
    p.mailbox = {}
    for i = 0, 19 do
      local letter, bad = Letters.read(v, i * Letters.SIZE)
      if bad then stop("MAIL", "author", bad) end
      p.mailbox[#p.mailbox + 1] = letter
    end
  end,
  write = function(v, p)
    for i = 0, 19 do
      local letter = p.mailbox and p.mailbox[i + 1]
      local ok, bad = Letters.write(v, i * Letters.SIZE, letter,
        letter and letter.trainer == p.trainerId and letter.author == p.name and p.secretId or 0,
        BlackImage.number(p.version))
      if not ok then stop("MAIL", "author", bad) end
    end
  end,
}

-- Overlay 21 0x021c4f7c
sections.READY = {
  read = function(v, p)
    local list, seen = {}, {}
    for i = 0, 24 do
      local id = v:u8(i)
      if id < 25 and not seen[id] then list[#list + 1], seen[id] = id, true end
    end
    p.ready = list[1] and list or nil
  end,
  write = function(v, p) for i = 0, 24 do v:put8(i, p.ready and p.ready[i + 1] or 25) end end,
}

-- Overlay 20 0x021860d4: which city it is, ten residents, ten guests, ten found items, then wins and the next goal.
-- Overlay 10 0x02161f14: a forest has the expected find and species in their place.
local PEOPLE, PERSON, FINDS, HERE = 4, 0x18, 0x1E8, 0x11
local function people(v, first, p)
  local list = {}
  for i = first, first + 9 do
    local at = PEOPLE + i * PERSON
    if v:u8(at + 4) ~= 0 then
      local from = name(v, at + 8, 8, "CITY", "name")
      list[#list + 1] = { id = v:u8(at + 5), stay = min(100, v:u8(at + 6)), flags = v:u8(at + 7) % 8,
        from = from ~= p.name and from ~= "" and from or nil }
    end
  end
  return list
end

local function kind(p) return p.version == "white" and 0x10001 or 1 end

local function readCity(v, p)
  local city = { seed = p.trainerId, wins = 0, goal = 10, residents = people(v, 0, p), visitors = people(v, 10, p) }
  if p.version == "white" then
    city.forest, city.finds = true, {}
    if city.residents[1] and v:u16(0x1FE) > 0 then city.species = v:u16(0x1FE) end
    for i = 1, 10 do
      local find = v:u16(FINDS + i * 2 - 2)
      if find >= 7051 and find <= 7080 then city.finds[i] = find end
    end
  else city.wins, city.goal = v:u16(0x1FC), max(10, v:u16(0x1FE)) end
  return city
end

local function expected(cart, city)
  for _, resident in ipairs(city.residents) do
    local entry = require("src.core.game5.field.BlackCity").person(cart, resident.id)
    for _, id in ipairs(entry.wild) do if id == city.species then return entry.find end end
  end
  return 0
end

sections.CITY = {
  read = function(v, p, ctx)
    if v:u32(0) ~= kind(p) then return end
    local city = readCity(v, p)
    local BlackCity = require("src.core.game5.field.BlackCity")
    local date = saved(ctx.image:chunk("TRAINER"))
    city.day = date and floor(os.time({ year = date.year, month = date.month, day = date.day, hour = 12 }) / 86400) or 0
    if BlackCity.valid(city, p.version) then ctx.services.city = city end
  end,
  write = function(v, p, ctx)
    local city = ctx.services.city
    if not city then
      if not ctx.image.fresh then return end
      city = require("src.core.game5.field.BlackCity").new(ctx.cart, p.trainerId, floor(os.time() / 86400))
    end
    local before = v:u32(0) == kind(p) and readCity(v, p) or {}
    before.seed, before.day = city.seed, city.day
    if city.forest then before.wins, before.goal = city.wins, city.goal end
    if alike(before, city) then return end
    v:put32(0, kind(p))
    v:put16(0x1FC, city.forest and expected(ctx.cart, city) or city.wins)
    v:put16(0x1FE, city.forest and (city.species or 10) or city.goal)
    for i = 1, 10 do v:put16(FINDS + i * 2 - 2, city.finds and city.finds[i] or 0xFFFF) end
    for i = 0, 19 do
      local at = PEOPLE + i * PERSON
      local resident = (i < 10 and city.residents or city.visitors)[i % 10 + 1]
      v:fill(at, PERSON)
      if resident then
        v:put16(at, resident.from and 0 or p.trainerId)
        v:put16(at + 2, resident.from and 0 or p.secretId or 0)
        v:put8(at + 4, HERE)
        v:put8(at + 5, resident.id)
        v:put8(at + 6, resident.stay)
        v:put8(at + 7, resident.flags)
        putName(v, at + 8, 8, resident.from or p.name, "CITY", "name")
      end
    end
  end,
}

sections.CGEAR = {
  read = function(v, p)
    if v:u8(0x27) == 1 then p.cgear, p.cgearActive = true, true end
  end,
  write = function(v, p) if p.cgear then v:put8(0x27, 1) elseif v:u8(0x27) == 1 then v:put8(0x27, 0) end end,
}

sections.TOWER = {
  read = function(v, _, ctx) if v:u8(0x347) <= 4 then ctx.services.personality = v:u8(0x347) end end,
  write = function(v, _, ctx) v:put8(0x347, ctx.services.personality or 0) end,
}

local ORDER = { "TRAINER", "EVENTS", "MISC", "PARTY", "BAG", "BOXES" }
for box = 1, 24 do ORDER[#ORDER + 1] = "BOX" .. box end
for _, section in ipairs({ "BATTLEBOX", "DAYCARE", "MAIL", "POKEDEX", "READY", "CGEAR", "TOWER", "GIFTS", "RECORDS",
  "INSTITUTE", "MUSICAL", "SUBWAY", "ROAMERS", "PHRASES", "SURVEY", "CITY", "PLACE", "BLOCK66", "BLOCK68", "CARD" }) do ORDER[#ORDER + 1] = section end

local readers = setmetatable({}, { __mode = "k" })
local function games(cart)
  if not readers[cart] then
    local battle = require("src.core.game5.Battle").new(cart)
    readers[cart] = { battle = battle, data = battle.data, field = require("src.core.game5.Field").new(cart) }
  end
  return readers[cart]
end
BlackSave.games = games

local function context(cart, p, image)
  local game = games(cart)
  p.services = p.services or { visited = {}, claimed = {}, care = {}, objects = {} }
  return { cart = cart, p = p, image = image, battle = game.battle, data = game.data, field = game.field,
    services = p.services, stop = stop, alike = alike, name = name, putName = putName,
    places = function() return require("src.core.game5.menu.TownMap").places(cart) end }
end

local function guarded(run)
  local ok, result = pcall(run)
  if ok then return result end
  if type(result) == "table" and result.section then return nil, result end
  return nil, { section = "internal", field = "error", detail = tostring(result) }
end

local function new(version)
  return { engine = "game5", version = version, schema = require("src.core.game5.Profile").schema, money = 0, speed = 2,
    mono = false, stage = 0, gender = "boy", party = {}, balls = 0, potions = 0, seen = {}, caught = {}, playtime = 0,
    flags = {}, vars = {}, badges = {}, inventory = {}, boxes = {}, defeatedTrainers = {}, postgame = false, credits = 0,
    clock = { offset = 0, last = 0 } }
end

function BlackSave.read(cart, data)
  local image, why = BlackImage.open(data)
  if not image then return nil, { section = "file", field = why } end
  if image:version() ~= cart.version then return nil, { section = "file", field = "unknown" } end
  return guarded(function()
    local p = new(cart.version)
    local ctx = context(cart, p, image)
    for _, section in ipairs(ORDER) do sections[section].read(image:chunk(section), p, ctx) end
    return p
  end)
end

local function unmoved(ctx)
  if ctx.image.fresh or not BlackPlaces.still(ctx.image, ctx.p, ctx) then return false end
  local v = ctx.image:chunk("EVENTS")
  local size = BlackImage.chunks.EVENTS[2]
  local before = v:sub(0, size)
  ctx.still = true
  sections.EVENTS.write(v, ctx.p, ctx)
  local still = v:sub(0, size) == before
  v:set(0, before)
  return still
end

function BlackSave.belongs(image, p)
  local v = image:chunk("TRAINER")
  local ok, text = pcall(name, v, 4, 8, "TRAINER", "name")
  local was = p.cartOwner or p
  return ok and image:version() == (p.version or "black") and text == was.name and v:u16(0x14) == was.trainerId
    and v:u16(0x16) == (was.secretId or 0)
end

function BlackSave.write(cart, p, template)
  local image, why
  if template then
    image, why = BlackImage.open(template)
    if not image then return nil, { section = "file", field = why } end
    if image:version() ~= cart.version then return nil, { section = "file", field = "unknown" } end
  else image = Blank.new(p, os.time() - floor(p.playtime or 0)) end
  return guarded(function()
    local ctx = context(cart, p, image)
    ctx.still = unmoved(ctx)
    for _, section in ipairs(ORDER) do sections[section].write(image:chunk(section), p, ctx) end
    return image:data()
  end)
end

return BlackSave
