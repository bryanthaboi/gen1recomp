local Species = require("src.core.game5.Species")
local DSContent = require("src.mods.DSContent")
local DSMaps = require("src.mods.DSMaps")
local Records = require("src.world.game5.Records")
local Merge = require("src.mods.Merge")
local Content = {}
local refuse, whole = DSContent.refuse, DSContent.whole

local personal, moves, items = "a/0/1/6", "a/0/2/1", "a/0/2/4"

local function words(ctx, bank, index)
  local text = ctx.game.text
  return (text:get(bank, index):gsub("{.-}", ""))
end

local function taught(ctx)
  local data, out = ctx:edit("menu_tables", 1), {}
  for index = 0, 100 do out[index] = data:u16(index * 2) end
  return out
end
local function machines(ctx)
  local list, out = taught(ctx), {}
  for index = 0, 100 do out[index < 92 and index or index < 98 and index + 3 or index - 6] = list[index] end
  return out
end

local at = { count = 649, hatch = 19, gender = 18, growth = 21, friendship = 20, groups = 22,
  machines = 40, machineCount = 101 }
local species = DSContent.species(personal, machines, at)
Content.pokemon = species

function species.read(ctx, number)
  local out, data = DSContent.readSpecies(ctx, number, personal, machines, at)
  out.name, out.baseExp = select(2, Records.lookup(ctx.game, "species", number)), data:u16(34)
  out.dex = Species.national(number)
  out.native.abilities = { data:u8(24), data:u8(25), data:u8(26) }
  out.abilities, out.eggGroups = { data:u8(24), data:u8(25), data:u8(26) }, { data:u8(at.groups), data:u8(at.groups + 1) }
  out.friendship = data:u8(at.friendship)
  local learn, rows = ctx:edit("a/0/1/8", number), {}
  for offset = 0, #learn - 4, 4 do
    if learn:u16(offset) == 65535 then break end
    rows[#rows + 1] = { move = ctx:id("move", learn:u16(offset)), level = learn:u16(offset + 2) }
  end
  out.level1Moves, out.learnset = DSContent.level1(rows)
  out.evolutions = DSContent.evolutions(ctx, ctx:edit("a/0/1/9", number))
  local eggs = ctx:edit("a/1/2/3", number)
  for i = 1, #eggs > 1 and eggs:u16(0) or 0 do out.eggMoves[i] = ctx:id("move", eggs:u16(i * 2)) end
  local height, weight = data:u16(36), data:u16(38)
  out.dexEntry = { kind = words(ctx, 260, number), height = height, weight = weight,
    heightM = height / 10, weightKg = weight / 10,
    text = words(ctx, 236, number) }
  return out
end

-- A species of a mod's own. `index` is its number in saves, and `base` is the
-- cartridge's species that lends it all that the record leaves out.
function species.add(ctx, id, value)
  local game, out = ctx.game, Merge.deepCopy(value)
  local base, number = ctx:number("species", value.base), whole(value.index, Species.FIRST, Species.MAX, "index")
  DSContent.expect(not Species.added(base), "base must be a species of the cartridge")
  DSContent.expect(not Species.added(number), "index " .. number .. " belongs to " .. tostring((ctx:id("species", number))))
  Species.add(number, base, game.cart)
  Records.set(game, number, id)
  out.base, out.index = nil, nil
  return out
end
-- Takes one back, or all that have no record in `kept`.
function species.drop(ctx, id, kept)
  for _, number in ipairs(Species.list()) do
    local name = ctx:id("species", number)
    if name == id or kept and not kept[name] then
      Records.set(ctx.game, number, nil)
      Species.add(number, nil)
      if ctx.records.pokemon then ctx.records.pokemon[name] = nil end
    end
  end
end
function species.ids(ctx)
  local out = {}
  for number = 1, species.count do out[number] = ctx:id("species", number) end
  for _, number in ipairs(Species.list()) do out[#out + 1] = ctx:id("species", number) end
  return out
end

species.write.name = DSContent.text(70)
function species.write.dex(ctx, number, value, _, old)
  if value == old.dex then return end
  if not Species.added(number) then refuse("pokemon.dex of the cartridge's species") end
  ctx:set("speciesDex", number, whole(value, 1, 65535, "dex"))
  Species.changed()
end
table.insert(species.order, 1, "dex")
species.write.friendship = DSContent.byte(personal, at.friendship, 0, 255, "friendship")
-- One number is for all places. A second or third ability of 0 is none.
local function several(offset, count, max, name, rest)
  return function(ctx, number, value)
    DSContent.expect(type(value) == "table" and #value >= 1 and #value <= count, name .. " must have 1 to " .. count .. " numbers")
    local data = ctx:edit(personal, number)
    for i = 1, count do data:put8(offset + i - 1, whole(value[i] or rest or value[1], i > 1 and rest or 1, max, name)) end
    ctx:put(personal, number, data)
  end
end
species.write.abilities = several(24, 3, 164, "abilities", 0)
species.write.eggGroups = several(at.groups, 2, 15, "eggGroups")
for _, name in ipairs({ "friendship", "abilities", "eggGroups" }) do species.order[#species.order + 1] = name end
function species.write.baseExp(ctx, number, value)
  local data = ctx:edit(personal, number)
  data:put16(34, whole(value, 0, 65535, "baseExp"))
  ctx:put(personal, number, data)
end
function species.write.learnset(ctx, number, _, new)
  local rows, data = DSContent.learned(ctx, new), DSContent.bytes("")
  for i, row in ipairs(rows) do
    data:put16(i * 4 - 4, row[2])
    data:put16(i * 4 - 2, row[1])
  end
  data:put16(#rows * 4, 65535)
  data:put16(#rows * 4 + 2, 65535)
  ctx:put("a/0/1/8", number, data)
end
species.write.level1Moves = species.write.learnset
function species.write.evolutions(ctx, number, rows) DSContent.putEvolutions(ctx, "a/0/1/9", number, rows) end
function species.write.eggMoves(ctx, number, list)
  local data = DSContent.bytes("")
  data:put16(0, #list)
  for i, move in ipairs(list) do data:put16(i * 2, ctx:number("move", move)) end
  ctx:put("a/1/2/3", number, data)
end
-- The Pokédex has its own words for both, in feet and pounds.
local function feet(height)
  local inches = math.floor(height * 3.93701 + 0.5)
  return ("%d'%02d\""):format(math.floor(inches / 12), inches % 12)
end
local function pounds(weight) return ("%.1f lbs."):format(math.floor(weight * 2.204585 + 0.5) / 10) end
function species.write.dexEntry(ctx, number, value, _, old)
  local data = ctx:edit(personal, number)
  for key, part in pairs(value) do
    if part ~= old.dexEntry[key] then
      if key == "height" then
        data:put16(36, whole(part, 1, 65535, "height"))
        ctx:word(245, number, feet(part))
      elseif key == "weight" then
        data:put16(38, whole(part, 1, 65535, "weight"))
        ctx:word(268, number, pounds(part))
      elseif key == "kind" then ctx:word(260, number, part)
      elseif key == "text" then ctx:word(236, number, part)
      else refuse("pokemon.dexEntry." .. tostring(key)) end
    end
  end
  ctx:put(personal, number, data)
end

local categories = { [0] = "status", "physical", "special" }
local numbers = { status = 0, physical = 1, special = 2 }

local function chanceAt(data)
  if data:u16(8) ~= 0 then return 10 end
  if data:u8(15) ~= 0 then return 15 end
  for i = 0, 2 do if data:u8(21 + i) ~= 0 then return 27 + i end end
end

local function donors(ctx)
  local root = ctx.shared or ctx
  if not root.donors then
    root.donors = {}
    for id = 1, 559 do
      local data = root:vanilla(moves, id)
      local effect, status = data:u16(16), data:u8(2) == 0
      root.donors[effect] = root.donors[effect] or {}
      root.donors[effect][status] = root.donors[effect][status] or id
    end
  end
  return root.donors
end

Content.moves = { count = 559, lists = {},
  order = { "name", "description", "type", "power", "accuracy", "pp", "category", "effect", "secondaryChance", "priority" },
  required = { "name", "type", "power", "accuracy", "pp" },
  read = function(ctx, number)
    local data = ctx:edit(moves, number)
    local where, priority = chanceAt(data), data:u8(6)
    local chance = where and data:u8(where) or 0
    return { id = ctx:id("move", number), index = number, name = words(ctx, 203, number),
      description = words(ctx, 202, number), type = Records.types[data:u8(0)], power = data:u8(3),
      accuracy = data:u8(4) <= 100 and data:u8(4) or 0, pp = data:u8(5),
      effect = DSContent.effect(ctx, data:u16(16), chance), secondaryChance = chance,
      category = categories[data:u8(2)], priority = priority >= 128 and priority - 256 or priority,
      native = { target = data:u8(20) } }
  end,
  write = { name = DSContent.text(203), description = DSContent.text(202),
    power = DSContent.byte(moves, 3, 0, 255, "power"), pp = DSContent.byte(moves, 5, 1, 64, "pp"),
    priority = DSContent.byte(moves, 6, -7, 7, "priority"),
    accuracy = function(ctx, number, value)
      local data = ctx:edit(moves, number)
      value = whole(value, 0, 100, "accuracy")
      data:put8(4, value == 0 and 101 or value)
      ctx:put(moves, number, data)
    end,
    type = function(ctx, number, value)
      local data = ctx:edit(moves, number)
      data:put8(0, DSContent.typeNumber(ctx, value))
      ctx:put(moves, number, data)
    end,
    category = function(ctx, number, value, new, old)
      if not numbers[value] then refuse("move category " .. tostring(value)) end
      if (value == "status") ~= (old.category == "status") and new.effect == old.effect then
        refuse("a move needs another effect to become or stop being a status move")
      end
      local data = ctx:edit(moves, number)
      data:put8(2, numbers[value])
      ctx:put(moves, number, data)
    end,
    effect = function(ctx, number, value, new, old)
      local own, effect, chance = DSContent.moveEffect(ctx, number, value), 0, nil
      if not own then effect, chance = DSContent.effectNumber(ctx, value, donors(ctx)) end
      local donor = donors(ctx)[effect][not own and new.category == "status"]
      if not donor then refuse("no " .. (new.category == "status" and "status" or "damaging") .. " move here has the effect " .. value) end
      local data, source = ctx:edit(moves, number), ctx:vanilla(moves, donor)
      data:put8(1, source:u8(1))
      for offset = 7, 19 do data:put8(offset, source:u8(offset)) end
      for offset = 21, 29 do data:put8(offset, source:u8(offset)) end
      local where = chanceAt(data)
      if where and chance and new.secondaryChance == old.secondaryChance then data:put8(where, chance) end
      ctx:put(moves, number, data)
    end,
    secondaryChance = function(ctx, number, value)
      local data = ctx:edit(moves, number)
      local where = chanceAt(data)
      if not where then refuse("this move has no extra effect") end
      data:put8(where, whole(value, 0, 100, "secondaryChance"))
      if where >= 27 then
        for i = where - 26, 2 do if data:u8(21 + i) ~= 0 then data:put8(27 + i, value) end end
      end
      ctx:put(moves, number, data)
    end } }

Content.items = { count = 626, lists = {}, order = { "name", "description", "price", "effect" },
  clear = { effect = false }, required = { "name", "price" },
  read = function(ctx, number)
    local id = ctx:id("item", number)
    if not id then return nil end
    local data = ctx:edit(items, number)
    local pocket = math.floor(data:u16(8) / 128) % 8
    local out = { id = id, index = number, name = words(ctx, 54, number), description = words(ctx, 53, number),
      price = data:u16(0) * 10, native = { pocket = pocket, holdEffect = data:u8(2), holdEffectParam = data:u8(3) } }
    if pocket == 2 then
      local index = number >= 618 and number - 520 or number - 328
      local hidden = index >= 92 and index < 98
      out.machine = { kind = hidden and "HM" or "TM", move = ctx:id("move", taught(ctx)[index]),
        number = hidden and index - 91 or index < 92 and index + 1 or index - 5 }
    end
    return out
  end,
  write = { name = DSContent.text(54), description = DSContent.text(53), effect = DSContent.itemEffect,
    price = function(ctx, number, value)
      whole(value, 0, 655350, "price")
      if value % 10 ~= 0 then refuse("Black and White count prices in tens") end
      local data = ctx:edit(items, number)
      data:put16(0, value / 10)
      ctx:put(items, number, data)
    end } }

local info = "a/0/9/2"
Content.trainers = DSContent.trainers({ path = info, teams = "a/0/9/3", names = 190, header = 8,
  name = function(ctx, number) return words(ctx, 190, number) end,
  class = function(ctx, class) return words(ctx, 191, class) end,
  double = function(data) return data:u8(2) ~= 0 end,
  money = function(_, _, data) return data:u8(17) end,
  pay = function(ctx, number, value)
    local data = ctx:edit(info, number)
    data:put8(17, whole(value, 0, 255, "baseMoney"))
    ctx:put(info, number, data)
  end })

local wild = "a/1/2/6"
local land, water, rod = { 20, 20, 10, 10, 10, 10, 5, 5, 4, 4, 1, 1 }, { 60, 30, 5, 4, 1 }, { 40, 40, 15, 4, 1 }
local areas = { grass = { 0, 8, land }, darkGrass = { 1, 56, land }, rustlingGrass = { 2, 104, land },
  water = { 3, 152, water }, ripplingWater = { 4, 172, water },
  fishing = { 5, 192, rod }, ripplingFishing = { 6, 212, rod } }
local areaNames = { "grass", "darkGrass", "rustlingGrass", "water", "ripplingWater", "fishing", "ripplingFishing" }

local function bank(ctx, zone)
  local number = ctx:edit("a/0/1/2", 0):u16(zone * 48 + 20)
  return number ~= 65535 and number or nil
end

local function writeArea(name)
  local rateAt, first = areas[name][1], areas[name][2]
  return function(ctx, zone, value, _, old)
    local number = bank(ctx, zone)
    local data, rate = ctx:edit(wild, number), DSContent.area(value, old[name], name)
    if value.times ~= nil then refuse("times of day") end
    local slots = DSContent.slots(ctx, value.slots, old[name].slots, name)
    for base = 0, #data - 232, 232 do
      if rate ~= old[name].rate then data:put8(base + rateAt, rate) end
      for i, slot in ipairs(slots) do
        local place = base + first + (i - 1) * 4
        if slot.species then data:put16(place, slot.species) end
        if slot.changed then
          data:put8(place + 2, slot.low)
          data:put8(place + 3, slot.high)
        end
        DSContent.expect(data:u8(base + rateAt) == 0 or data:u16(place) % 2048 > 0 and data:u8(place + 2) > 0,
          name .. " needs a species and level in every slot")
      end
    end
    ctx:put(wild, number, data)
  end
end

Content.encounters = { lists = {}, required = {}, order = areaNames,
  number = function(ctx, id)
    local zone = type(id) == "string" and tonumber(id:match("^ZONE_(%d+)$"))
    if not zone or "ZONE_" .. zone ~= id or (zone + 1) * 48 > #ctx:member("a/0/1/2", 0) then return nil end
    return bank(ctx, zone) and zone or nil
  end,
  ids = function(ctx)
    local out, headers = {}, ctx:edit("a/0/1/2", 0)
    for zone = 0, #headers / 48 - 1 do
      if headers:u16(zone * 48 + 20) ~= 65535 then out[#out + 1] = "ZONE_" .. zone end
    end
    return out
  end,
  read = function(ctx, zone)
    local number = bank(ctx, zone)
    local data = ctx:edit(wild, number)
    local out = { id = "ZONE_" .. zone, native = { bank = number, seasons = #data / 232 } }
    for name, area in pairs(areas) do
      local slots = {}
      for i, chance in ipairs(area[3]) do
        local place = area[2] + (i - 1) * 4
        slots[i] = { species = ctx:id("species", data:u16(place) % 2048), minLevel = data:u8(place + 2),
          maxLevel = data:u8(place + 3), chance = chance }
      end
      out[name] = { rate = data:u8(area[1]), slots = slots }
    end
    return out
  end,
  merge = function(out) for _, name in ipairs(areaNames) do DSContent.levels(out[name]) end end,
  write = {} }
for _, name in ipairs(areaNames) do Content.encounters.write[name] = writeArea(name) end

Content.battle_anims = { count = 559, open = true, lists = {}, required = { "base" }, order = { "base" },
  read = function(ctx, number) return { base = ctx:id("move", number) } end,
  write = { base = function(ctx, number, value) ctx:set("moveAnims", number, ctx:number("move", value)) end } }
Content.type_chart = DSContent.typeChart(function(number) return number >= 9 and number + 1 or number end)
Content.growth_rates = DSContent.growthRates("a/0/1/7")
Content.map_songs = { value = true, lists = {}, open = true,
  number = function(ctx, id)
    local zone = tonumber(id:match("^ZONE_(%d+)$"))
    return zone and "ZONE_" .. zone == id and (zone + 1) * 48 <= #ctx:member("a/0/1/2", 0) and zone or nil
  end,
  ids = function(ctx)
    local out = {}
    for zone = 0, #ctx:member("a/0/1/2", 0) / 48 - 1 do out[#out + 1] = "ZONE_" .. zone end
    return out
  end,
  read = function(ctx, zone) return ctx:edit("a/0/1/2", 0):u16(zone * 48 + 12) end,
  write = function(ctx, zone, value) return DSContent.song(1000, ctx.game.cart.soundProfile.lastSong)(ctx, zone, value) end }
function Content.mapName(ctx, zone) return (zone + 1) * 48 <= #ctx:member("a/0/1/2", 0) and "ZONE_" .. zone or nil end
local function header(offset)
  return function(ctx, zone) return ctx:edit("a/0/1/2", 0):u16(zone * 48 + offset) end
end
Content.maps = DSMaps.codec(DSMaps.gen5(header(22), function(ctx, zone) return header(28)(ctx, zone) % 64 end), Content.map_songs)
Content.icons = { value = true, lists = {}, open = true, count = 649, write = DSContent.icons,
  read = function(ctx, number) return ctx.game.cart.version .. "/icons/" .. ctx:id("species", number) end }

local archives = { [""] = "a/0/0/2", ["story:"] = "a/0/0/3" }
local function messages(ctx, story, bank)
  if bank >= ctx.game.cart:archive(archives[story]).count then return 0 end
  return ctx:edit(archives[story], bank):u16(2)
end
Content.text = DSContent.messages(function(ctx, id)
  local story, bank, index = id:match("^(s?t?o?r?y?:?)(%d+):(%d+)$")
  bank, index = tonumber(bank), tonumber(index)
  if archives[story] and story .. bank .. ":" .. index == id and index < messages(ctx, story, bank) then
    return story == "" and bank or story .. bank, index
  end
end)
function Content.text.read(ctx, at)
  local bank = tonumber(at.bank)
  return ctx.game.text:get(bank or tonumber(at.bank:match("%d+")), at.index, not bank)
end
function Content.text.ids(ctx)
  local out = {}
  for _, story in ipairs({ "", "story:" }) do
    for bank = 0, ctx.game.cart:archive(archives[story]).count - 1 do
      for index = 0, messages(ctx, story, bank) - 1 do out[#out + 1] = story .. bank .. ":" .. index end
    end
  end
  return out
end

Content.landmarks = DSContent.landmarks(89, function(ctx) return messages(ctx, "", 89) end)

function Content.isBall(number) return require("src.core.game5.battle.Balls").valid(number) end
function Content.refresh(game)
  game.cart.items = nil
  if game.field and game.field.zones then game.field.zones, game.field.names = {}, nil end
  local data = game.battle.data
  for _, name in ipairs({ "species", "moves", "items", "areas" }) do
    for id in pairs(data[name]) do data[name][id] = nil end
  end
end

return Content
