local DSContent = require("src.mods.DSContent")
local Cart = require("src.import.gen4.Cart")
local Language = require("src.core.game4.dex.Language")
local DSMaps = require("src.mods.DSMaps")
local MoveScript = require("src.core.game4.battle.MoveScript")
local Dialogue = require("src.core.game4.Dialogue")
local Inventory = require("src.core.game4.Inventory")
local Machines = require("src.core.game4.Machines")
local Maps = require("src.core.game4.Maps")
local Trainer = require("src.core.game4.battle.Trainer")
local Ids = require("src.mods.gen4.Ids")
local Merge = require("src.mods.Merge")
local DexData = require("src.core.game4.dex.Data")
local Species = require("src.core.game4.Species")
local MoveList = require("src.core.game4.MoveList")
local ItemList = require("src.core.game4.ItemList")
local Content = {}
local refuse, whole = DSContent.refuse, DSContent.whole

local personal, moves, items = "a/0/0/2", "a/0/1/1", "a/0/1/7"

local function words(ctx, bank, index)
  ctx.text = ctx.text or Dialogue.new(ctx.game.cart)
  return ctx.text:message(bank, index)
end

local function machines()
  local out = {}
  for i, move in ipairs(Machines) do out[i - 1] = move end
  return out
end

local at = { count = 493, hatch = 17, gender = 16, growth = 19, friendship = 18, groups = 20,
  machines = 28, machineCount = #Machines }
local species = DSContent.species(personal, machines, at)
Content.pokemon = species

function species.read(ctx, number)
  local out, data = DSContent.readSpecies(ctx, number, personal, machines, at)
  out.name, out.baseExp = words(ctx, 237, number), data:u8(9)
  out.dex = Species.national(ctx.game.cart, number)
  out.native.abilities = { data:u8(22), data:u8(23) }
  out.abilities, out.eggGroups = { data:u8(22), data:u8(23) }, { data:u8(at.groups), data:u8(at.groups + 1) }
  out.friendship = data:u8(at.friendship)
  local rows = {}
  for i, row in ipairs(MoveList.learned(ctx, number)) do rows[i] = { level = row[1], move = ctx:id("move", row[2]) } end
  out.level1Moves, out.learnset = DSContent.level1(rows)
  out.evolutions = DSContent.evolutions(ctx, ctx:edit("a/0/3/4", number))
  for i, move in ipairs(ctx.game.cart:eggMoves(number)) do out.eggMoves[i] = ctx:id("move", move) end
  ctx.dex = ctx.dex or DexData.new(ctx.game.cart, {})
  local dex = ctx.dex
  local height, weight = dex:measure("height", number), dex:measure("weight", number)
  out.dexEntry = { kind = words(ctx, 816, number), text = words(ctx, Language.words(Language.english, ctx.game.cart), number),
    height = height, weight = weight, heightM = height / 10, weightKg = weight / 10 }
  return out
end

-- A species of a mod's own. `index` is its number in saves, so the mod picks it
-- once; `base` is one of the cartridge's, for all that the record leaves out.
function species.add(ctx, id, value)
  local cart, out = ctx.game.cart, Merge.deepCopy(value)
  local ids = Ids.of(cart)
  local base, number = ctx:number("species", value.base), whole(value.index, Species.FIRST, Species.MAX, "index")
  DSContent.expect(not Species.added(base), "base must be a species of the cartridge")
  DSContent.expect(not Species.added(number), "index " .. number .. " belongs to " .. tostring(ids:name("species", number)))
  Species.add(number, base, cart)
  ids:set("species", number, id)
  out.base, out.index = nil, nil
  return out
end
-- Takes one back, or all that have no record in `kept`.
function species.drop(ctx, id, kept)
  local ids = Ids.of(ctx.game.cart)
  for _, number in ipairs(Species.list(ctx.game.cart)) do
    local name = ids:name("species", number)
    if name == id or kept and not kept[name] then
      Species.add(number, nil)
      ids:drop("species", number)
      if ctx.records.pokemon then ctx.records.pokemon[name] = nil end
    end
  end
end
function species.ids(ctx)
  local out = {}
  for number = 1, species.count do out[number] = ctx:id("species", number) end
  for _, number in ipairs(Species.list(ctx.game.cart)) do out[#out + 1] = ctx:id("species", number) end
  return out
end

species.write.name = DSContent.text(237)
function species.write.dex(ctx, number, value, _, old)
  if value == old.dex then return end
  if not Species.added(number) then refuse("pokemon.dex of the cartridge's species") end
  ctx:set("speciesDex", number, whole(value, 1, 65535, "dex"))
  Species.changed()
end
table.insert(species.order, 1, "dex")
species.write.baseExp = DSContent.byte(personal, 9, 0, 255, "baseExp")
species.write.friendship = DSContent.byte(personal, at.friendship, 0, 255, "friendship")
-- One number is for both places. A second ability of 0 means it has one.
local function pair(offset, max, name, second)
  return function(ctx, number, value)
    DSContent.expect(type(value) == "table" and (#value == 1 or #value == 2), name .. " must have one or two numbers")
    local data = ctx:edit(personal, number)
    data:put8(offset, whole(value[1], 1, max, name))
    data:put8(offset + 1, whole(value[2] or second or value[1], second or 1, max, name))
    ctx:put(personal, number, data)
  end
end
species.write.abilities = pair(22, 123, "abilities", 0)
species.write.eggGroups = pair(at.groups, 15, "eggGroups")
for _, name in ipairs({ "friendship", "abilities", "eggGroups" }) do species.order[#species.order + 1] = name end
function species.write.learnset(ctx, number, _, new)
  local rows = DSContent.learned(ctx, new)
  local data = DSContent.bytes("")
  for _, row in ipairs(rows) do -- MoveList.learned reads them
    data:put16(#data, row[1] * 512 + (row[2] < 512 and row[2] or 0))
    if row[2] >= 512 then data:put16(#data, row[2]) end
  end
  data:put16(#data, 65535)
  if #data % 4 ~= 0 then data:put16(#data, 0) end
  ctx:put("a/0/3/3", number, data)
end
species.write.level1Moves = species.write.learnset
function species.write.evolutions(ctx, number, rows) DSContent.putEvolutions(ctx, "a/0/3/4", number, rows) end
function species.write.eggMoves(ctx, number, list)
  local old, out, skipping, found = ctx:edit("a/2/2/9", 0), DSContent.bytes(""), false, false
  local function add(value) out:put16(#out, value) end
  local function own()
    add(20000 + number)
    for _, move in ipairs(list) do add(ctx:number("move", move)) end
  end
  for offset = 0, #old - 2, 2 do
    local value = old:u16(offset)
    if value > 20000 then
      skipping = value == 20000 + number
      if skipping then found = true own()
      elseif value == 65535 and not found and #list > 0 then found = true own() end
    end
    if not skipping then add(value) end
  end
  if not found and #list == 0 then return end
  if not found then own() end
  ctx:put("a/2/2/9", 0, out)
end
function species.write.dexEntry(ctx, number, value, _, old)
  for key, part in pairs(value) do
    if part ~= old.dexEntry[key] then
      if key == "kind" then ctx:word(816, number, part)
      elseif key == "text" then ctx:word(Language.words(Language.english, ctx.game.cart), number, part)
      else refuse("pokemon.dexEntry." .. tostring(key)) end
    end
  end
end

local categories = { [0] = "physical", "special", "status" }
local numbers = { physical = 0, special = 1, status = 2 }
local function donors(ctx)
  local root = ctx.shared or ctx
  if not root.donors then
    root.donors = {}
    for id = 1, 467 do
      local effect = root:vanilla(moves, id):u16(0)
      root.donors[effect] = root.donors[effect] or id
    end
  end
  return root.donors
end

Content.moves = { count = 467, lists = {},
  order = { "name", "description", "type", "power", "accuracy", "pp", "category", "effect", "secondaryChance", "priority" },
  required = { "name", "type", "power", "accuracy", "pp" },
  read = function(ctx, number)
    local data = ctx:edit(moves, number)
    local priority = data:u8(10)
    return { id = ctx:id("move", number), index = number, name = words(ctx, 750, number),
      description = words(ctx, 749, number), type = ctx.rules.types[data:u8(4)] or "MYSTERY", power = data:u8(3),
      accuracy = data:u8(5), pp = data:u8(6), effect = DSContent.effect(ctx, data:u16(0), data:u8(7)),
      secondaryChance = data:u8(7), category = categories[data:u8(2)],
      priority = priority >= 128 and priority - 256 or priority,
      native = { target = data:u16(8), flags = data:u8(11) } }
  end,
  write = { name = DSContent.text(750), description = DSContent.text(749),
    power = DSContent.byte(moves, 3, 0, 255, "power"), accuracy = DSContent.byte(moves, 5, 0, 100, "accuracy"),
    pp = DSContent.byte(moves, 6, 1, 64, "pp"), priority = DSContent.byte(moves, 10, -7, 7, "priority"),
    secondaryChance = DSContent.byte(moves, 7, 0, 100, "secondaryChance"),
    type = function(ctx, number, value)
      local data = ctx:edit(moves, number)
      data:put8(4, DSContent.typeNumber(ctx, value))
      ctx:put(moves, number, data)
    end,
    category = function(ctx, number, value)
      if not numbers[value] then refuse("move category " .. tostring(value)) end
      local data = ctx:edit(moves, number)
      data:put8(2, numbers[value])
      ctx:put(moves, number, data)
    end,
    effect = function(ctx, number, value, new, old)
      local effect, chance = 0, new.secondaryChance
      if not DSContent.moveEffect(ctx, number, value) then
        effect, chance = DSContent.effectNumber(ctx, value, donors(ctx))
      end
      local data = ctx:edit(moves, number)
      data:put16(0, effect)
      if new.secondaryChance == old.secondaryChance then
        data:put8(7, chance or ctx:vanilla(moves, donors(ctx)[effect]):u8(7))
      end
      ctx:put(moves, number, data)
    end } }

local member = ItemList.place
Content.items = { count = 536, lists = {}, order = { "name", "description", "price", "tossable", "effect" }, clear = { effect = false },
  required = { "name", "price" },
  read = function(ctx, number)
    if not Inventory.pocket(number) then return nil end
    local data = ctx:edit(items, member(number))
    local move, bag = Inventory.move(number), Inventory.pocket(number)
    return { id = ctx:id("item", number), index = number, name = words(ctx, 222, number),
      description = words(ctx, 221, number), price = data:u16(0), tossable = math.floor(data:u8(8) / 32) % 2 == 0,
      machine = move and { kind = number >= 420 and "HM" or "TM", move = ctx:id("move", move),
        number = number >= 420 and number - 419 or number - 327 } or nil,
      native = { pocket = bag, holdEffect = data:u8(2), holdEffectParam = data:u8(3) } }
  end,
  write = { description = DSContent.text(221), effect = DSContent.itemEffect,
    price = function(ctx, number, value)
      local data = ctx:edit(items, member(number))
      data:put16(0, whole(value, 0, 65535, "price"))
      ctx:put(items, member(number), data)
    end,
    tossable = function(ctx, number, value)
      DSContent.expect(type(value) == "boolean", "tossable must be true or false")
      local data = ctx:edit(items, member(number))
      local stays = math.floor(data:u8(8) / 32) % 2 == 1
      if stays == value then data:put8(8, data:u8(8) + (value and -32 or 32)) end
      ctx:put(items, member(number), data)
    end } }

local info, teams = "a/0/5/5", "a/0/5/6"
Content.trainers = DSContent.trainers({ path = info, teams = teams, names = 729, header = 6, packed = true,
  name = function(ctx, number) return words(ctx, 729, number) or "" end,
  class = function(ctx, class) return words(ctx, 730, class) end,
  double = function(data) return data:u16(16) == 2 end,
  money = function(ctx, number, data) return Trainer.baseMoney(ctx.game.cart, number, data:u8(1)) end,
  pay = function(ctx, number, value) ctx:set("baseMoney", number, whole(value, 0, 255, "baseMoney")) end })

local grassChances = { 20, 20, 10, 10, 10, 10, 5, 5, 4, 4, 1, 1 }
local waterChances = { 60, 30, 5, 4, 1 }
local rodChances = { 40, 30, 15, 10, 5 }
local times = { "MORN", "DAY", "NITE" }
local areas = { water = { rates = { 1 }, tables = { { 100, waterChances } } },
  rocks = { rates = { 2 }, tables = { { 0x78, { 90, 10 } } } },
  fishing = { rates = { 3, 4, 5 }, tables = { { 0x80, rodChances }, { 0x94, rodChances }, { 0xA8, rodChances } } } }

local function each(area, visit)
  local i = 0
  for _, row in ipairs(area.tables) do
    for slot, chance in ipairs(row[2]) do
      i = i + 1
      visit(i, row[1] + (slot - 1) * 4, chance)
    end
  end
end

Content.encounters = { lists = {}, required = {}, order = { "grass", "water", "rocks", "fishing" },
  number = function(_, id)
    local map = Ids.mapNumber(id)
    return map and Maps.all[map] and Maps.all[map].land and map or nil
  end,
  ids = function()
    local out = {}
    for map, row in pairs(Maps.all) do if row.land and Ids.map(map) then out[#out + 1] = Ids.map(map) end end
    table.sort(out)
    return out
  end,
  read = function(ctx, map)
    local data = ctx:edit(Cart.encounterArchive(ctx.game.cart), Maps.all[map].land)
    local grass = { rate = data:u8(0), times = {} }
    for period, time in ipairs(times) do
      local slots = {}
      for i, chance in ipairs(grassChances) do
        local level = data:u8(7 + i)
        slots[i] = { species = ctx:id("species", data:u16(20 + (period - 1) * 24 + (i - 1) * 2)),
          level = level, minLevel = level, maxLevel = level, chance = chance }
      end
      grass.times[time] = { rate = grass.rate, slots = slots }
    end
    grass.slots = grass.times.DAY.slots
    local out = { id = Ids.map(map), grass = grass, native = { bank = Maps.all[map].land,
      swarm = { grass = ctx:id("species", data:u16(0xBC)), water = ctx:id("species", data:u16(0xBE)),
        fishing = ctx:id("species", data:u16(0xC2)) }, nightFishing = ctx:id("species", data:u16(0xC0)) } }
    for name, area in pairs(areas) do
      local slots = {}
      each(area, function(i, place, chance)
        local a, b = data:u8(place), data:u8(place + 1)
        slots[i] = { species = ctx:id("species", data:u16(place + 2)), minLevel = math.min(a, b),
          maxLevel = math.max(a, b), chance = chance }
      end)
      out[name] = { rate = data:u8(area.rates[1]), slots = slots }
    end
    return out
  end,
  merge = function(out, change)
    local grass, own = out.grass, change.grass
    DSContent.levels(grass, true)
    for name in pairs(areas) do DSContent.levels(out[name]) end
    if type(grass) ~= "table" or type(own) ~= "table" or type(grass.times) ~= "table" then return end
    for _, time in ipairs(times) do
      local row, wanted = grass.times[time], own.times and own.times[time] or {}
      if type(row) == "table" then
        if own.slots ~= nil and wanted.slots == nil then row.slots = Merge.deepCopy(grass.slots) end
        if own.rate ~= nil and wanted.rate == nil then row.rate = grass.rate end
      end
    end
    local day = grass.times.DAY
    if type(day) == "table" then grass.rate, grass.slots = day.rate, Merge.deepCopy(day.slots) end
  end,
  write = {
    grass = function(ctx, map, value, _, old)
      local wild = Cart.encounterArchive(ctx.game.cart)
      local bank = Maps.all[map].land
      local data, levels = ctx:edit(wild, bank), {}
      data:put8(0, DSContent.area(value, old.grass, "grass"))
      for period, time in ipairs(times) do
        local row = type(value.times) == "table" and value.times[time]
        DSContent.expect(type(row) == "table", "grass needs MORN, DAY and NITE")
        if row.rate ~= value.rate then refuse("one rate for grass at every time of day") end
        for i, slot in ipairs(DSContent.slots(ctx, row.slots, old.grass.times[time].slots, "grass")) do
          if slot.low ~= slot.high then refuse("a level range in grass") end
          if slot.changed then
            if levels[i] and levels[i] ~= slot.low then refuse("one level per grass slot at every time of day") end
            levels[i] = slot.low
          end
          if slot.species then data:put16(20 + (period - 1) * 24 + (i - 1) * 2, slot.species) end
        end
      end
      for i, level in pairs(levels) do data:put8(7 + i, level) end
      ctx:put(wild, bank, data)
    end } }
for name, area in pairs(areas) do
  Content.encounters.write[name] = function(ctx, map, value, _, old)
    local wild = Cart.encounterArchive(ctx.game.cart)
    local bank = Maps.all[map].land
    local data, rate = ctx:edit(wild, bank), DSContent.area(value, old[name], name)
    if value.times ~= nil then refuse("times of day outside grass") end
    if rate ~= old[name].rate then for _, place in ipairs(area.rates) do data:put8(place, rate) end end
    local slots = DSContent.slots(ctx, value.slots, old[name].slots, name)
    each(area, function(i, place)
      if slots[i].species then data:put16(place + 2, slots[i].species) end
      if slots[i].changed then
        data:put8(place, slots[i].high)
        data:put8(place + 1, slots[i].low)
      end
    end)
    ctx:put(wild, bank, data)
  end
end

local scripts = "a/0/1/0"
local function signed(data, at)
  local value = data:u16(at) + data:u16(at + 2) * 65536
  return value >= 2147483648 and value - 4294967296 or value
end
Content.battle_anims = { count = 467, open = true, lists = { seq = true }, required = {}, order = { "base", "seq" },
  read = function(ctx, number)
    local data, seq, at = ctx:edit(scripts, number), {}, 0
    while at < #data do
      local row, op = { args = {} }, signed(data, at)
      local size = MoveScript.width(op, function(n) return signed(data, at + n * 4) end)
      row.op = op
      for i = 1, size do row.args[i] = signed(data, at + i * 4) end
      seq[#seq + 1], at = row, at + (size + 1) * 4
    end
    return { seq = seq }
  end,
  write = {
    base = function(ctx, number, value)
      ctx:put(scripts, number, ctx:vanilla(scripts, MoveList.base(ctx:number("move", value))))
    end,
    seq = function(ctx, number, value)
      local out, ends = DSContent.bytes(""), false
      DSContent.expect(type(value) == "table", "seq must be a list")
      for i, row in ipairs(value) do
        local at, args = "seq[" .. i .. "]", type(row) == "table" and row.args or {}
        DSContent.expect(type(row) == "table" and type(args) == "table", at .. " must have op and args")
        local op = DSContent.whole(row.op, 0, 87, at .. ".op")
        for n = 1, #args do DSContent.whole(args[n], -2147483648, 4294967295, at .. ".args") end
        local size, least = MoveScript.width(op, function(n) return args[n] or 0 end)
        DSContent.expect(#args >= least and #args == size, at .. " needs " .. size .. " args")
        for n = 0, size do
          local word = (n == 0 and op or args[n]) % 4294967296
          local place = #out
          out:put16(place, word % 65536)
          out:put16(place + 2, math.floor(word / 65536))
        end
        ends = ends or op == 4
      end
      DSContent.expect(ends, "seq needs a row with op 4 to end")
      ctx:put(scripts, number, out)
    end } }
local function dropped(name, kind, registry)
  return function(ctx, id, kept)
    local ids = Ids.of(ctx.game.cart)
    for _, number in ipairs(registry.list()) do
      local row = ids:name(kind, number)
      if row == id or kept and not kept[row] then
        registry.add(number, nil)
        ids:drop(kind, number)
        if ctx.records[name] then ctx.records[name][row] = nil end
      end
    end
  end
end

-- A move of a mod's own. `index` is its number in saves, and `base` is the
-- cartridge's move whose animation it has, and all that the record leaves out.
function Content.moves.add(ctx, id, value)
  local out, ids = Merge.deepCopy(value), Ids.of(ctx.game.cart)
  local base, number = ctx:number("move", value.base), whole(value.index, MoveList.FIRST, MoveList.MAX, "index")
  DSContent.expect(not MoveList.added(base), "base must be a move of the cartridge")
  DSContent.expect(not MoveList.added(number), "index " .. number .. " belongs to " .. tostring(ids:name("move", number)))
  MoveList.add(number, base)
  ids:set("move", number, id)
  out.base, out.index = nil, nil
  return out
end
Content.moves.drop = dropped("moves", "move", MoveList)
function Content.moves.ids(ctx)
  local out = {}
  for number = 1, 467 do out[number] = ctx:id("move", number) end
  for _, number in ipairs(MoveList.list()) do out[#out + 1] = ctx:id("move", number) end
  return out
end
local itemName = DSContent.text(222)
function Content.items.write.name(ctx, number, value, ...)
  itemName(ctx, number, value, ...)
  if ItemList.added(number) then -- one, and more of them
    ctx:word(223, number, (value:find("^[AEIOUaeiou]") and "an " or "a ") .. value)
    ctx:word(224, number, value .. (value:find("s$") and "" or "s"))
  end
end
-- An item of a mod's own. `index` is its number in saves, and `base` is the
-- cartridge's item whose pocket, picture and use it has.
local lent = { true, true, true, false, true, false, true, true }
function Content.items.add(ctx, id, value)
  local out, ids = Merge.deepCopy(value), Ids.of(ctx.game.cart)
  local base, number = ctx:number("item", value.base), whole(value.index, ItemList.FIRST, ItemList.MAX, "index")
  DSContent.expect(not ItemList.added(base), "base must be an item of the cartridge")
  DSContent.expect(lent[Inventory.pocket(base)], "base can't be a machine or Mail")
  DSContent.expect(not ItemList.added(number), "index " .. number .. " belongs to " .. tostring(ids:name("item", number)))
  ItemList.add(number, base)
  ids:set("item", number, id)
  out.base, out.index = nil, nil
  return out
end
Content.items.drop = dropped("items", "item", ItemList)
function Content.items.ids(ctx)
  local out = {}
  for number = 1, 536 do out[#out + 1] = ctx:id("item", number) end
  for _, number in ipairs(ItemList.list()) do out[#out + 1] = ctx:id("item", number) end
  return out
end
Content.type_chart = DSContent.typeChart(function(number) return number end)
-- A type of a mod's own, under its bare ID. Its matchups are rows like all
-- others. A move has a category of its own here, so the type's is ignored.
local TypeList = require("src.core.game4.TypeList")
local chart = Content.type_chart
local pair, pairIds, matchup = chart.number, chart.ids, chart.read
function chart.own(id) return not id:find(">", 1, true) end
function chart.needs(id) return chart.own(id) and {} or chart.required end
function chart.merge(out) if out.index then out.name = out.name or TypeList.names[out.index] end end
chart.order = { "name", "category", "icon", "multiplier" }
function chart.number(ctx, id)
  if id:find(">", 1, true) then return pair(ctx, id) end
  for _, number in ipairs(TypeList.list()) do if TypeList.names[number] == id then return 1024 + number end end
end
function chart.read(ctx, number)
  if number < 1024 then return matchup(ctx, number) end
  return { index = number - 1024 }
end
function chart.ids(ctx)
  local out = pairIds(ctx)
  for _, number in ipairs(TypeList.list()) do out[#out + 1] = TypeList.names[number] end
  return out
end
function chart.write.name(ctx, number, value)
  DSContent.expect(number >= 1024, "a matchup has no name")
  ctx:word(735, number - 1024, value)
end
function chart.write.category(_, number) DSContent.expect(number >= 1024, "a matchup has no category") end
function chart.write.icon(ctx, number, value)
  DSContent.expect(number >= 1024, "a matchup has no icon")
  DSContent.picture("typeIcons")(ctx, number - 1024, value)
end
local change = chart.write.multiplier
function chart.write.multiplier(ctx, number, value)
  DSContent.expect(number < 1024, "a type has no multiplier of its own")
  change(ctx, number, value)
end
function chart.add(ctx, id, value)
  if id:find(">", 1, true) then refuse("unknown type in " .. id) end
  local out, number = Merge.deepCopy(value), value.index
  if number == nil then -- the first one that is free
    number = TypeList.FIRST
    while TypeList.names[number] do number = number + 1 end
  end
  whole(number, TypeList.FIRST, TypeList.MAX, "index")
  for other, name in pairs(TypeList.names) do
    DSContent.expect(name ~= id and other ~= number, "index " .. other .. " belongs to " .. name)
  end
  TypeList.add(number, id)
  out.name, out.index, out.category = value.name or id, nil, nil
  return out
end
function chart.drop(ctx, id, kept)
  for _, number in ipairs(TypeList.list()) do
    local name = TypeList.names[number]
    if name == id or kept and not kept[name] then
      TypeList.add(number, nil)
      ctx.records.type_chart[name] = nil
    end
  end
end
Content.growth_rates = DSContent.growthRates("a/0/0/3")
Content.map_songs = { value = true, lists = {}, open = true, number = function(_, id)
    local map = Ids.mapNumber(id)
    return map and Maps.all[map] and map or nil
  end,
  ids = function()
    local out = {}
    for map in pairs(Maps.all) do out[#out + 1] = Ids.map(map) end
    table.sort(out)
    return out
  end,
  read = function(_, map) return Maps.all[map].music end, write = DSContent.song(1000, 1360) }
function Content.mapName(_, map) return Ids.map(map) end
Content.maps = DSMaps.codec(DSMaps.gen4(function(_, map) return Maps.all[map].events end,
  function(_, map) return Maps.all[map].weather or 0 end), Content.map_songs)
Content.icons = { value = true, lists = {}, open = true, count = 493, write = DSContent.icons,
  read = function(ctx, number) return Cart.normalizeVersion(ctx.game.cart.version) .. "/icons/" .. ctx:id("species", number) end }

local slots = setmetatable({}, { __index = function(_, slot) return "{" .. slot - 1 .. "}" end })
local function messages(ctx, bank)
  if bank >= ctx.game.cart:archive("a/0/2/7").count then return 0 end
  return ctx:edit("a/0/2/7", bank):u16(0)
end
Content.text = DSContent.messages(function(ctx, id)
  local bank, index = id:match("^(%d+):(%d+)$")
  bank, index = tonumber(bank), tonumber(index)
  if bank and bank .. ":" .. index == id and index < messages(ctx, bank) then return bank, index end
end)
function Content.text.read(ctx, at)
  ctx.text = ctx.text or Dialogue.new(ctx.game.cart)
  return ctx.text:message(at.bank, at.index, slots, true) or ""
end
function Content.text.ids(ctx)
  local out = {}
  for bank = 0, ctx.game.cart:archive("a/0/2/7").count - 1 do
    for index = 0, messages(ctx, bank) - 1 do out[#out + 1] = bank .. ":" .. index end
  end
  return out
end

Content.landmarks = DSContent.landmarks(279, function(ctx) return messages(ctx, 279) end)

function Content.isBall(number)
  number = ItemList.base(number)
  return number >= 1 and number <= 16 or number >= 492 and number <= 500
end
function Content.refresh(game)
  game.cart.eggs = nil
  if game.world and game.world.events then game.world.events = {} end
end

return Content
