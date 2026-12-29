local Binary = require("src.import.gen5.Binary")
local Identity = require("src.online.xgen.Identity")

local DSData = {}

local STATS = { "hp", "atk", "def", "spe", "spa", "spd" }

local function placeholder(name)
  return type(name) ~= "string" or name == "" or name:match("^[%?%-]+$") ~= nil
end

local function setBit(byte, index)
  return math.floor((byte or 0) / 2 ^ index) % 2 == 1
end

local function machineSet(personal, at, count, machines)
  local out = {}
  for i = 0, count - 1 do
    if setBit(personal.u8(at + math.floor(i / 8)), i % 8) and machines[i + 1] then out[#out + 1] = machines[i + 1] end
  end
  return out
end

local function evolutionRows(r)
  local out = {}
  for at = 0, 36, 6 do
    if at + 6 > r.size then break end
    local method, param, into = r.u16(at), r.u16(at + 2), r.u16(at + 4)
    if method ~= 0 and into ~= 0 then out[#out + 1] = { into = into, method = method, param = param } end
  end
  return out
end

local function growthTable(cart, path, cache, growth)
  if not cache[growth] then
    local r, exp = Binary.reader(cart:member(path, growth)), {}
    for level = 1, 100 do exp[level] = r.u32(level * 4) end
    cache[growth] = exp
  end
  return cache[growth]
end

local function addMove(data, id, row)
  local typeName = Identity.canonType(row.type, data.generation)
  data.localToMove[id], data.moveToLocal[id] = id, id
  row.id, row.localKey, row.key, row.type = id, id, Identity.normalize(row.name), typeName
  row.category = Identity.category(typeName, row.power)
  data.moves[id] = row
end

local function addSpecies(data, n, row)
  local types = {}
  for _, t in ipairs(row.types) do
    local name = Identity.canonType(t, data.generation)
    if name and types[#types] ~= name then types[#types + 1] = name end
  end
  row.types, row.national, row.localKey, row.key = types, n, n, Identity.normalize(row.name)
  data.localToNational[n], data.nationalToLocal[n] = n, n
  data.species[n] = row
end

local function addItem(data, id, name, mail)
  if placeholder(name) then return end
  local norm = Identity.normalize(name)
  if not norm then return end
  data.items.byLocal[id] = { key = norm, name = name, localKey = id, mail = mail, index = id }
  if data.items.byKey[norm] == nil or id < data.items.byKey[norm] then data.items.byKey[norm] = id end
end

local function baseStats(r)
  local base = {}
  for i, key in ipairs(STATS) do base[key] = r.u8(i - 1) end
  return base
end

local function heartgold(data, cart)
  local Forms = require("src.core.game4.Forms")
  local function personal(n, form) return Binary.reader(cart:member("a/0/0/2", Forms.index(n, form))) end
  data.abilitiesOf = function(n, form)
    local r = personal(n, form)
    return { r.u8(22), r.u8(23) }
  end
  data.baseOf = function(n, form) return baseStats(personal(n, form)) end
  local Data = require("src.core.game4.battle.Data")
  local Inventory = require("src.core.game4.Inventory")
  local machines = require("src.core.game4.Machines")
  local signed = function(v) return v >= 128 and v - 256 or v end
  for id = 1, data.moveMax do
    local r = Binary.reader(cart:member("a/0/1/1", id))
    addMove(data, id, { name = Data.message(cart, 750, id), type = r.u8(4), power = r.u8(3), accuracy = r.u8(5),
      pp = r.u8(6), effect = r.u16(0), effectChance = r.u8(7), target = r.u16(8), priority = signed(r.u8(10)),
      flags = r.u8(11) })
  end
  local growth = {}
  local tutors = Binary.reader(cart:table("field.tutors"))
  for n = 1, data.dexMax do
    local r = Binary.reader(cart:member("a/0/0/2", n))
    local level, tutor = {}, {}
    local learn = Binary.reader(cart:member("a/0/3/3", n))
    for at = 0, learn.size - 2, 2 do
      local entry = learn.u16(at)
      if entry == 65535 then break end
      level[#level + 1] = { level = math.floor(entry / 512), move = entry % 512 }
    end
    for i = 0, tutors.size / 4 - 1 do
      if cart:tutorBit(n, i) then tutor[#tutor + 1] = tutors.u16(i * 4) end
    end
    addSpecies(data, n, { name = Data.message(cart, 237, n), types = { r.u8(6), r.u8(7) }, base = baseStats(r),
      genderRatio = r.u8(16), catchRate = r.u8(8), growth = r.u8(19), friendship = r.u8(18),
      exp = growthTable(cart, "a/0/0/3", growth, r.u8(19)), abilities = { r.u8(22), r.u8(23) },
      rawLevel = level, rawTmhm = machineSet(r, 28, #machines, machines), rawTutor = tutor,
      rawEgg = cart:eggMoves(n), rawEvolutions = evolutionRows(Binary.reader(cart:member("a/0/3/4", n))) })
  end
  for id = 1, 536 do
    local pocket = Inventory.pocket(id)
    if pocket then addItem(data, id, Data.message(cart, 222, id), pocket == 6) end
  end
end

-- Overlay 21 +0x3da4
local BLACK_TUTORS = { [0] = 520, 519, 518, 338, 307, 308, 434 }
local BLACK_MACHINES = 101

local function black(data, cart)
  local BattleData = require("src.core.game5.battle.Data")
  local Text = require("src.core.game5.Text")
  local battle = BattleData.new(cart)
  local male, female = Text.character(0x246d), Text.character(0x246e)
  local function named(list)
    local base = {}
    for i, key in ipairs(STATS) do base[key] = list[i] end
    return base
  end
  data.formsOf = function(n) return battle:personal(n).forms or 1 end
  data.abilitiesOf = function(n, form)
    local list = battle:personal(n, form).abilities
    return { list[1], list[2], list[3] }
  end
  data.baseOf = function(n, form) return named(battle:personal(n, form).base) end
  local machineRow = Binary.reader(cart:member("menu_tables", 1))
  local machines = {}
  -- a/0/1/6 +0x28 has TM93 to TM95 before the HMs, the list of moves after them.
  for i = 0, BLACK_MACHINES - 1 do
    local place = i < 92 and i or i < 98 and i + 3 or i - 6
    machines[place + 1] = machineRow.u16(i * 2)
  end
  for id = 1, data.moveMax do
    local m = battle:move(id)
    addMove(data, id, { name = m.name, type = m.kind, power = m.power, accuracy = m.accuracy <= 100 and m.accuracy or 0,
      pp = m.pp,
      effect = m.effect, effectChance = m.chance, flinch = m.flinch, change = m.changes[1] and m.changes[1].chance or 0,
      target = m.target, priority = m.priority, flags = Binary.reader(cart:member("a/0/2/1", id)).u32(32) })
  end
  for n = 1, data.dexMax do
    local p = battle:personal(n)
    local r = Binary.reader(cart:member("a/0/1/6", n))
    local level, tutor, egg = {}, {}, {}
    for _, row in ipairs(p.learn) do level[#level + 1] = { level = row.level, move = row.id } end
    for i = 0, 6 do
      if setBit(r.u8(56), i) then tutor[#tutor + 1] = BLACK_TUTORS[i] end
    end
    local eggs = Binary.reader(cart:member("a/1/2/3", n))
    for i = 1, eggs.u16(0) do egg[i] = eggs.u16(i * 2) end
    local name = p.name:gsub(male, "\226\153\130"):gsub(female, "\226\153\128")
    addSpecies(data, n, { name = name, types = { p.kind, p.secondary }, base = named(p.base), genderRatio = p.genderRatio,
      catchRate = p.catch, growth = r.u8(21), friendship = p.friendship, exp = p.exp,
      abilities = { p.abilities[1], p.abilities[2], p.abilities[3] }, rawLevel = level,
      rawTmhm = machineSet(r, 40, BLACK_MACHINES, machines), rawTutor = tutor, rawEgg = egg,
      rawEvolutions = evolutionRows(Binary.reader(cart:member("a/0/1/9", n))) })
  end
  for id = 1, 626 do
    local r = Binary.reader(cart:member("a/0/2/4", id))
    if math.floor(r.u16(8) / 128) % 8 ~= 4 then addItem(data, id, battle.text:get(54, id), id >= 137 and id <= 148) end
  end
end

local CARTS = { [4] = "src.import.gen4.Cart", [5] = "src.import.gen5.Cart" }
local BUILD = { [4] = heartgold, [5] = black }

function DSData.cart(generation, read, version)
  local Cart = require(CARTS[generation])
  return Cart.new(function(path)
    local file = assert(Cart.fileFor(path), "not an imported file")
    return assert(read(file), "missing import")
  end, version)
end

function DSData.build(data, cart)
  local types = Identity.typesFor(data.generation)
  for id = 0, #types do
    data.localToType[id], data.typeToLocal[types[id]] = types[id], id
  end
  BUILD[data.generation](data, cart)
  data.raw = { cart = cart }
end

return DSData
