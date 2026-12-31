local Merge = require("src.mods.Merge")
local DSContent = {}

DSContent.NAMES = { pokemon = "dsPokemon", moves = "dsMoves", items = "dsItems",
  trainers = "dsTrainers", encounters = "dsEncounters", type_chart = "dsTypeChart",
  growth_rates = "dsGrowthRates", text = "dsText", map_songs = "dsMapSongs", icons = "dsIcons",
  maps = "dsMaps", landmarks = "dsLandmarks", battle_anims = "dsBattleAnims" }
DSContent.OWN = { music = true, sfx = true, cries = true, item_effects = true, evolution_methods = true,
  move_effects = true, statuses = true, ai_classes = true, sprites = true, palettes = true, font = true,
  map_scripts = function(ctx, id)
    if not ctx:find("map_songs", id) then DSContent.refuse("unknown map " .. id) end
  end,
  balls = function(ctx, id)
    if not ctx:codec().isBall(ctx:number("item", id)) then DSContent.refuse(id .. " isn't a Ball") end
  end }
DSContent.KINDS = { pokemon = "species", moves = "move", items = "item", trainers = "trainer", encounters = "map",
  type_chart = "matchup", growth_rates = "growth rate", text = "message", map_songs = "map", icons = "species",
  maps = "map", landmarks = "landmark", battle_anims = "move" }
local FIELDS = {
  pokemon = "id base name dex index types abilities friendship eggGroups baseStats catchRate baseExp growthRate level1Moves learnset evolutions "
    .. "tmhm spriteFront spriteBack dexEntry eggMoves genderRatio eggCycles itemCommon itemRare native",
  moves = "id base name index type power accuracy pp effect category priority secondaryChance description native",
  items = { [4] = "id base name index price machine tossable description effect native",
    [5] = "id name index price machine description effect native" },
  trainers = "id name index baseMoney parties partyNames aiClass aiMods native",
  encounters = { [4] = "id grass water rocks fishing native", [5] = "id grass darkGrass rustlingGrass water ripplingWater fishing ripplingFishing native" },
  type_chart = { [4] = "multiplier name index category icon", [5] = "multiplier" }, growth_rates = "expForLevel", text = "", map_songs = "", icons = "",
  maps = "id objects signs warps weather", landmarks = "index name",
  battle_anims = { [4] = "base seq", [5] = "base" },
}
function DSContent.fields(name, generation)
  local out, names = {}, FIELDS[name]
  for field in (type(names) == "table" and names[generation] or names):gmatch("%S+") do out[field] = true end
  return out
end
local CODECS = { [4] = "src.mods.gen4.Content", [5] = "src.mods.gen5.Content" }
local UNSUPPORTED = "unsupported: "
local engine = {}

function DSContent.refuse(reason) error(UNSUPPORTED .. reason, 0) end
local function expect(ok, reason) if not ok then error("invalid content: " .. reason, 0) end end
DSContent.expect = expect

function DSContent.whole(value, low, high, name)
  expect(type(value) == "number" and value % 1 == 0 and value >= low and value <= high,
    ("%s must be %d to %d"):format(name, low, high))
  return value
end

local function equal(a, b)
  if a == b then return true end
  if type(a) ~= "table" or type(b) ~= "table" then return false end
  for k, v in pairs(a) do if not equal(v, b[k]) then return false end end
  for k in pairs(b) do if a[k] == nil then return false end end
  return true
end

local Bytes = {}
Bytes.__index = Bytes
function Bytes:u8(at) return self[at + 1] or 0 end
function Bytes:u16(at) return self:u8(at) + self:u8(at + 1) * 256 end
function Bytes:put8(at, value) self[at + 1] = value % 256 end
function Bytes:put16(at, value)
  self:put8(at, value)
  self:put8(at + 1, math.floor(value / 256))
end
function Bytes:bits(at, count, wanted)
  for i = 0, count - 1 do
    local place, bit = at + math.floor(i / 8), 2 ^ (i % 8)
    local old = self:u8(place)
    local set = math.floor(old / bit) % 2 == 1
    if (wanted[i] == true) ~= set then self:put8(place, old + (set and -bit or bit)) end
  end
end
function Bytes:string()
  local out = {}
  for i = 1, #self, 4096 do out[#out + 1] = string.char(unpack(self, i, math.min(#self, i + 4095))) end
  return table.concat(out)
end

function DSContent.bytes(text)
  local out = setmetatable({}, Bytes)
  for i = 1, #(text or ""), 4096 do
    for _, value in ipairs({ text:byte(i, i + 4095) }) do out[#out + 1] = value end
  end
  return out
end

local Context = {}
Context.__index = Context

function Context:codec() return self.codecs end
function Context:number(kind, id)
  local number = type(id) == "string" and self.rules.number(self.game, kind, id)
  if not number then DSContent.refuse("unknown " .. kind .. " " .. tostring(id)) end
  return number
end
function Context:id(kind, number)
  if number == nil or number == 0 then return nil end
  return self.rules.name(self.game, kind, number)
end
function Context:find(name, id)
  local codec = self:codec()[name]
  if codec.number then return codec.number(self, id) end
  return self.rules.number(self.game, DSContent.KINDS[name], id)
end
function Context:member(path, index)
  local own = self.members and self.members[path] and self.members[path][index]
  return own or self.game.cart:member(path, index)
end
function Context:vanilla(path, index)
  return DSContent.bytes(self.game.cart:archive(path).member(index))
end
function Context:registered(name, id)
  local rows = self.content and self.content[name]
  return type(id) == "string" and rows ~= nil and rows:get(id) ~= nil
end
function Context:edit(path, index) return DSContent.bytes(self:member(path, index)) end

function Context:draft()
  return setmetatable({ game = self.game, generation = self.generation, rules = self.rules, codecs = self.codecs, shared = self, content = self.content, text = self.text, members = {}, words = {} }, Context)
end
function Context:put(path, index, bytes)
  self.members[path] = self.members[path] or {}
  self.members[path][index] = type(bytes) == "string" and bytes or bytes:string()
end
function Context:word(bank, index, text)
  expect(type(text) == "string" and text ~= "", "text must not be empty")
  self:set(bank, index, text)
end
function Context:set(bank, index, text)
  self.words[bank] = self.words[bank] or {}
  self.words[bank][index] = text
end

function DSContent.bind(data, game, generation)
  require("src.core.game4.TypeList").reset()
  require("src.core.game4.Species").reset()
  require("src.core.game5.Species").reset()
  require("src.core.game4.MoveList").reset()
  require("src.core.game4.ItemList").reset()
  engine.schemas, engine.effects = require("src.mods.Schemas"), require("src.mods.UnifiedEffects")
  engine.spell = require("src.mods.UnifiedIds").spell
  engine.chart = require("src.core.game4.battle.Types").matchup
  local context = setmetatable({ game = game, generation = generation, records = {},
    rules = require("src.mods.DSRecords").rules(generation), codecs = require(CODECS[generation]) }, Context)
  for _, target in pairs(DSContent.NAMES) do data[target] = setmetatable({}, { __index = { context = context } }) end
  return context
end

local function context(base) return type(base) == "table" and base.context or nil end

function DSContent.check(loader, name, id, value)
  local rule, items = DSContent.OWN[name], loader.content.items
  if type(rule) == "function" and value ~= Merge.DELETE then rule(context(items.base and items.base()), id) end
end

function DSContent.at(name)
  return function(base, id)
    local ctx = context(base)
    if not ctx or type(id) ~= "string" then return nil end
    local list = ctx.records[name] or {}
    ctx.records[name] = list
    if list[id] == nil then
      local number = ctx:find(name, id)
      list[id] = number and ctx:codec()[name].read(ctx, number) or false
    end
    return list[id] and Merge.deepCopy(list[id]) or nil
  end
end

function DSContent.ids(name)
  return function(base)
    local ctx, out = context(base), {}
    local kind = DSContent.KINDS[name]
    if ctx and ctx:codec()[name].ids then return ctx:codec()[name].ids(ctx) end
    for number = 1, ctx and ctx:codec()[name].count or 0 do
      local id = ctx:id(kind, number)
      if id and ctx:number(kind, id) == number then out[#out + 1] = id end
    end
    return out
  end
end

local function encode(draft, name, id, old, new)
  local codec = draft:codec()[name]
  local number, changed = draft:find(name, id), {}
  if codec.value then return codec.write(draft, number, new, old) end
  for key, value in pairs(new) do
    if not equal(value, old[key]) then
      if not codec.write[key] then DSContent.refuse(name .. "." .. tostring(key)) end
      changed[key] = value
    end
  end
  for key in pairs(old) do
    if new[key] == nil then
      if not (codec.clear and codec.clear[key]) then DSContent.refuse("removing " .. name .. "." .. tostring(key)) end
      changed[key] = codec.clear[key]
    end
  end
  for _, key in ipairs(codec.order) do
    if changed[key] ~= nil then codec.write[key](draft, number, changed[key], new, old) end
  end
end

-- a mod whose entry failed leaves its types without a record
local function dropTypes(ctx)
  local codec, rows = ctx:codec().type_chart, ctx.content and ctx.content.type_chart
  if codec.drop and rows then codec.drop(ctx, nil, rows.ops) end
end

local function required(codec, id) return codec.needs and codec.needs(id) or codec.required end

function DSContent.write(name)
  return function(target, registry)
    local ctx = context(target)
    if not ctx then return end
    local base, cart = DSContent.at(name), ctx.game.cart
    local problems = {}
    dropTypes(ctx)
    -- a mod whose entry failed leaves its species without a record
    if ctx:codec()[name].drop then ctx:codec()[name].drop(ctx, nil, registry.ops) end
    for id in pairs(registry.ops) do
      local value, old = registry:get(id), base(target, id)
      if value and old and not equal(value, old) then
        local draft = ctx:draft()
        local ok, reason = pcall(encode, draft, name, id, old, value)
        if ok then
          cart.edits, cart.words = cart.edits or {}, cart.words or {}
          for path, rows in pairs(draft.members) do
            cart.edits[path] = cart.edits[path] or {}
            for index, bytes in pairs(rows) do cart.edits[path][index] = bytes end
          end
          for bank, rows in pairs(draft.words) do
            cart.words[bank] = cart.words[bank] or {}
            for index, text in pairs(rows) do cart.words[bank][index] = text end
          end
        else problems[#problems + 1] = id .. ": " .. tostring(reason) end
      end
    end
    ctx:codec().refresh(ctx.game)
    if #problems > 0 then error(table.concat(problems, "; "), 0) end
  end
end

local function checked(ctx, name, id, old, new)
  local draft = ctx:draft()
  encode(draft, name, id, old, new)
  return new
end

local function normalize(codec, value)
  local out = {}
  for key, row in pairs(value) do
    if type(row) == "table" and row ~= Merge.DELETE and next(row) == nil and codec.lists[key] then
      out[key] = { __list = true }
    else out[key] = Merge.deepCopy(row) end
  end
  return out
end

local function merged(codec, current, value)
  local out = Merge.deepCopy(current)
  for key, row in pairs(value) do
    if type(row) == "table" and row.__list then out[key] = {}
    elseif row == Merge.DELETE then out[key] = nil
    elseif codec.lists[key] and type(row) == "table" and Merge.isWrapper(row) then
      out[key] = Merge.deepMerge(out[key] or {}, row)
    elseif type(row) == "table" and type(out[key]) == "table" and not codec.lists[key] then
      out[key] = Merge.deepMerge(out[key], row)
    else out[key] = Merge.deepCopy(row) end
  end
  if codec.merge then codec.merge(out, value, current) end
  return out
end

function DSContent.mutate(loader, name, mode, id, value, owner)
  local registry = loader.content[name]
  if registry.frozen then error(name .. ": content is frozen after load", 0) end
  local target = registry.base and registry.base()
  local ctx = context(target)
  if not ctx then DSContent.refuse("no cartridge is open") end
  ctx.content = loader.content
  dropTypes(ctx)
  local base, codec = DSContent.at(name)(target, id), ctx:codec()[name]
  local fresh = mode == "register" and not base and codec.add ~= nil
  if fresh then
    expect(type(value) == "table", "expected record")
    for _, key in ipairs(required(codec, id)) do expect(value[key] ~= nil, name .. "." .. key .. " is required") end
    value = codec.add(ctx, id, value)
    ctx.records[name][id] = nil
    base = DSContent.at(name)(target, id)
  elseif mode == "register" and not (codec.open and base ~= nil and not (codec.own and codec.own(id))) then
    if base then error(name .. " already registered: " .. id, 0) end
    DSContent.refuse("the cartridge has no room for new " .. name)
  end
  if mode == "remove" or value == Merge.DELETE then DSContent.refuse("cartridge " .. name .. " can't be removed") end
  if not base then DSContent.refuse("unknown " .. DSContent.KINDS[name] .. " " .. tostring(id)) end
  if codec.value then
    loader:_journal(name)
    registry:patchTransformed(id, value, owner, function(_, change) return checked(ctx, name, id, base, change) end)
    return registry:get(id)
  end
  expect(type(value) == "table", "expected record")
  local source = normalize(codec, value)
  if value.native ~= nil then
    if not equal(value.native, base.native or {}) then DSContent.refuse("native extensions are read-only") end
    source.native = nil
  end
  if mode == "override" then
    for _, key in ipairs(required(codec, id)) do expect(value[key] ~= nil, name .. "." .. key .. " is required") end
  end
  loader:_journal(name)
  local ok, reason = pcall(registry.patchTransformed, registry, id, source, owner, function(current, change)
    if mode ~= "patch" then current = base end
    return checked(ctx, name, id, base, merged(codec, current, change))
  end)
  if not ok then
    if fresh then codec.drop(ctx, id) end
    error(reason, 0)
  end
  return registry:get(id)
end

local function reverse(list)
  local out = {}
  for number, name in pairs(list) do out[name] = number end
  return out
end

function DSContent.typeNumber(ctx, name)
  local names = ctx.rules.types
  local number = reverse(names)[name == "PSYCHIC_TYPE" and "PSYCHIC" or name] or reverse(names)[name]
  if not number then DSContent.refuse("unknown type " .. tostring(name)) end
  return number
end

function DSContent.growthNumber(name)
  local number = reverse(engine.schemas.gen3View.GROWTH)[name]
  if not number then DSContent.refuse("unknown growth rate " .. tostring(name)) end
  return number
end
function DSContent.growthName(number) return engine.schemas.gen3View.GROWTH[number] end

local split = { FRIENDSHIP_DAY = { "FRIENDSHIP", "time", "MORNDAY" }, FRIENDSHIP_NIGHT = { "FRIENDSHIP", "time", "NITE" },
  LEVEL_ATK_GT_DEF = { "LEVEL", "comparison", "ATK_GT_DEF" }, LEVEL_ATK_LT_DEF = { "LEVEL", "comparison", "ATK_LT_DEF" },
  LEVEL_ATK_EQ_DEF = { "LEVEL", "comparison", "ATK_EQ_DEF" } }
local plain = { TRADE_ITEM = "TRADE", STONE = "ITEM" }
local function methods(ctx)
  local root = ctx.shared or ctx
  root.methods = root.methods or { count = 199 }
  return root.methods
end
local function ownMethod(ctx, id, kind)
  local list, key = methods(ctx), id .. "\0" .. kind
  if not list[key] then
    list.count = list.count + 1
    list[key], list[list.count] = list.count, { id = id, kind = kind }
  end
  ctx:set("evolutionMethods", list[key], list[list[key]])
  return list[key]
end

function DSContent.evolutions(ctx, data)
  local rules, out = ctx.rules, {}
  for at = 0, math.min(#data, 42) - 6, 6 do
    local method, param, target = data:u16(at), data:u16(at + 2), data:u16(at + 4)
    if method ~= 0 and target ~= 0 and rules.evolutions[method] then
      local full = rules.evolutions[method]
      local name = full:gsub("^EVO_", "")
      local row = { species = ctx:id("species", target), method = plain[name] or name }
      if split[name] then row.method, row[split[name][2]] = split[name][1], split[name][3] end
      if rules.evolutionItems[full] then row.item = ctx:id("item", param)
      elseif name:find("^LEVEL") then row.level = param
      elseif param ~= 0 then row.param = param end
      out[#out + 1] = row
    elseif target ~= 0 and methods(ctx)[method] then
      local own = methods(ctx)[method]
      out[#out + 1] = { species = ctx:id("species", target), method = own.id,
        [own.kind] = own.kind == "item" and ctx:id("item", param) or param }
    end
  end
  return out
end

local evolutionKeys = { method = true, species = true, level = true, item = true, time = true, comparison = true, param = true }
function DSContent.putEvolutions(ctx, path, number, rows)
  local rules = ctx.rules
  local numbers, data = reverse(rules.evolutions), DSContent.bytes(ctx:member(path, number))
  expect(Merge.isArray(rows) or next(rows) == nil, "evolutions must be a list")
  if #rows > 7 then DSContent.refuse("more than 7 evolutions") end
  for i = 1, 7 do
    local row, at = rows[i], (i - 1) * 6
    local method, param, target = 0, 0, 0
    if row then
      for key in pairs(row) do expect(evolutionKeys[key], "unknown evolution field " .. tostring(key)) end
      local name = tostring(row.method):gsub("^EVO_", "")
      local own = not numbers[row.method] and ctx:registered("evolution_methods", row.method)
      if own then
        if row.time or row.comparison or (row.item and 1 or 0) + (row.level and 1 or 0) + (row.param and 1 or 0) > 1 then
          DSContent.refuse("a method of a mod takes one of level, item and param")
        end
      elseif row.time and row.time ~= "ANYTIME" then
        if name ~= "FRIENDSHIP" then DSContent.refuse("time requires FRIENDSHIP") end
        name = row.time == "NITE" and "FRIENDSHIP_NIGHT" or "FRIENDSHIP_DAY"
      elseif row.comparison then
        if name ~= "LEVEL" then DSContent.refuse("comparison requires LEVEL") end
        name = "LEVEL_" .. row.comparison
      elseif name == "TRADE" and row.item then name = "TRADE_ITEM"
      elseif name == "ITEM" then name = "STONE" end
      method = own and ownMethod(ctx, row.method, row.item and "item" or row.level and "level" or "param")
        or numbers["EVO_" .. name]
      if not method then DSContent.refuse("evolution method " .. tostring(row.method)) end
      target = ctx:number("species", row.species)
      if own then
        param = row.item and ctx:number("item", row.item) or DSContent.whole(row.level or row.param or 0, 0, 65535, "evolution parameter")
      elseif rules.evolutionItems["EVO_" .. name] then
        expect(row.item ~= nil, "this evolution needs an item")
        param = ctx:number("item", row.item)
      elseif name:find("^LEVEL") then param = DSContent.whole(row.level, 1, 100, "evolution level")
      else
        if row.item or row.level then DSContent.refuse("that evolution has no item or level") end
        param = DSContent.whole(row.param or 0, 0, 65535, "evolution parameter")
      end
    end
    data:put16(at, method)
    data:put16(at + 2, param)
    data:put16(at + 4, target)
  end
  ctx:put(path, number, data)
end

local folded = { [157] = 32, [133] = 132, [134] = 132, [150] = 31, [198] = 262 }
function DSContent.effect(ctx, number, chance)
  local id = engine.effects.read(number, 3, { secondaryChance = chance })
  return id and not id:find("^native:") and id or ("native:%d:%d"):format(ctx.generation, number)
end
function DSContent.effectNumber(ctx, id, donors)
  local own = type(id) == "string" and tonumber(id:match("^native:" .. ctx.generation .. ":(%d+)$"))
  local number, chance = own, nil
  if not own then
    number, chance = engine.effects.write(id, 3)
    number = folded[number] or number
    if not number then
      for other in pairs(donors) do
        if DSContent.effect(ctx, other, 0) == id and (not number or other < number) then number = other end
      end
      if not number then DSContent.refuse(chance) end
      chance = nil
    end
  end
  if not donors[number] then DSContent.refuse("no move here has the effect " .. id) end
  return number, chance
end

function DSContent.moveEffect(ctx, number, id)
  if not ctx:registered("move_effects", id) then return false end
  ctx:set("moveEffects", number, id)
  return true
end

function DSContent.itemEffect(ctx, number, value)
  if value and not ctx:registered("item_effects", value) then DSContent.refuse("unknown item effect " .. tostring(value)) end
  ctx:set("itemEffects", number, value)
end

function DSContent.level1(rows)
  local first, later = {}, {}
  for _, row in ipairs(rows) do
    if row.level <= 1 then first[#first + 1] = row.move else later[#later + 1] = row end
  end
  return first, later
end

function DSContent.learned(ctx, record)
  local out = {}
  for _, move in ipairs(record.level1Moves or {}) do out[#out + 1] = { 1, ctx:number("move", move), #out } end
  for _, row in ipairs(record.learnset or {}) do
    expect(type(row) == "table", "invalid learnset row")
    out[#out + 1] = { DSContent.whole(row.level, 1, 100, "learnset level"), ctx:number("move", row.move), #out }
  end
  table.sort(out, function(a, b) return a[1] < b[1] or a[1] == b[1] and a[3] < b[3] end)
  return out
end

local stats = { "hp", "attack", "defense", "speed", "specialAttack", "specialDefense" }
function DSContent.stats(data)
  local out = {}
  for i, name in ipairs(stats) do out[name] = data:u8(i - 1) end
  out.special = out.specialAttack
  return out
end
function DSContent.mergeStats(out, change)
  local own = change.baseStats
  if type(own) ~= "table" or own.special == nil then
    if out.baseStats then out.baseStats.special = out.baseStats.specialAttack end
    return
  end
  expect(own.specialAttack == nil or own.specialAttack == own.special, "conflicting special and specialAttack")
  out.baseStats.specialAttack = own.special
  out.baseStats.specialDefense = own.specialDefense or own.special
end

local function byte(path, at, low, high, name)
  return function(ctx, number, value)
    local data = ctx:edit(path, number)
    data:put8(at, DSContent.whole(value, low, high, name))
    ctx:put(path, number, data)
  end
end
DSContent.byte = byte
function DSContent.text(bank)
  return function(ctx, number, value) ctx:word(bank, number, value) end
end
function DSContent.picture(side)
  return function(ctx, number, value)
    expect(type(value) == "string" and value ~= "" and not value:find("..", 1, true), "a picture needs a path")
    ctx:word(side, number, value)
  end
end

function DSContent.species(path, machines, at)
  local write = { catchRate = byte(path, 8, 0, 255, "catchRate"), eggCycles = byte(path, at.hatch, 0, 255, "eggCycles"),
    genderRatio = byte(path, at.gender, 0, 255, "genderRatio"),
    spriteFront = DSContent.picture("spriteFront"), spriteBack = DSContent.picture("spriteBack") }
  for i, key in ipairs({ "itemCommon", "itemRare" }) do
    write[key] = function(ctx, number, value)
      local data = ctx:edit(path, number)
      data:put16(10 + i * 2, value and ctx:number("item", value) or 0)
      ctx:put(path, number, data)
    end
  end
  function write.baseStats(ctx, number, value)
    local data = ctx:edit(path, number)
    for i, name in ipairs(stats) do data:put8(i - 1, DSContent.whole(value[name], 1, 255, "baseStats." .. name)) end
    for key in pairs(value) do expect(key == "special" or DSContent.stats(data)[key], "unknown stat " .. tostring(key)) end
    ctx:put(path, number, data)
  end
  function write.types(ctx, number, value)
    expect(Merge.isArray(value) and #value <= 2, "a species has one or two types")
    local data = ctx:edit(path, number)
    data:put8(6, DSContent.typeNumber(ctx, value[1]))
    data:put8(7, DSContent.typeNumber(ctx, value[2] or value[1]))
    ctx:put(path, number, data)
  end
  function write.growthRate(ctx, number, value)
    local data = ctx:edit(path, number)
    data:put8(at.growth, DSContent.growthNumber(value))
    ctx:put(path, number, data)
  end
  function write.tmhm(ctx, number, value)
    local list, wanted, data = machines(ctx), {}, ctx:edit(path, number)
    local bits = {}
    for bit = 0, at.machineCount - 1 do bits[list[bit]] = bit end
    for _, move in ipairs(value) do
      local bit = bits[ctx:number("move", move)]
      if not bit then DSContent.refuse("no machine teaches " .. tostring(move)) end
      wanted[bit] = true
    end
    data:bits(at.machines, at.machineCount, wanted)
    ctx:put(path, number, data)
  end
  return { count = at.count, write = write,
    order = { "name", "types", "baseStats", "catchRate", "baseExp", "growthRate", "level1Moves", "learnset",
      "evolutions", "tmhm", "eggMoves", "genderRatio", "eggCycles", "itemCommon", "itemRare", "dexEntry", "spriteFront", "spriteBack" },
    required = { "name", "types", "baseStats", "catchRate", "baseExp", "growthRate", "learnset", "evolutions" },
    lists = { types = true, level1Moves = true, learnset = true, evolutions = true, tmhm = true, eggMoves = true },
    merge = DSContent.mergeStats,
    clear = { level1Moves = {}, learnset = {}, evolutions = {}, tmhm = {}, eggMoves = {}, itemCommon = false, itemRare = false } }
end

function DSContent.readSpecies(ctx, number, path, machines, at)
  local data = ctx:edit(path, number)
  local rules = ctx.rules
  local id = ctx:id("species", number)
  local out = { id = id, dex = number, index = number, types = { rules.types[data:u8(6)] },
    baseStats = DSContent.stats(data), catchRate = data:u8(8), growthRate = DSContent.growthName(data:u8(at.growth)),
    genderRatio = data:u8(at.gender), eggCycles = data:u8(at.hatch), tmhm = {}, eggMoves = {},
    itemCommon = ctx:id("item", data:u16(12)), itemRare = ctx:id("item", data:u16(14)),
    spriteFront = ctx.game.mods and ctx.game.mods.version .. "/pokemon/front/" .. id or nil,
    spriteBack = ctx.game.mods and ctx.game.mods.version .. "/pokemon/back/" .. id or nil,
    native = { friendship = data:u8(at.friendship), eggGroups = { data:u8(at.groups), data:u8(at.groups + 1) } } }
  if data:u8(7) ~= data:u8(6) then out.types[2] = rules.types[data:u8(7)] end
  local list = machines(ctx)
  for bit = 0, at.machineCount - 1 do
    if math.floor(data:u8(at.machines + math.floor(bit / 8)) / 2 ^ (bit % 8)) % 2 == 1 then
      out.tmhm[#out.tmhm + 1] = ctx:id("move", list[bit])
    end
  end
  return out, data
end

local function trainerNumber(ctx, id)
  local number = tonumber(id)
  if number and tostring(number) == id and number % 1 == 0 and number >= 1
      and number < ctx.game.cart:archive(ctx:codec().trainers.path).count then return number end
end

local function levelMoves(ctx, species, level)
  local record, out = ctx:codec().pokemon.read(ctx, species), {}
  local function add(move)
    for _, known in ipairs(out) do if known == move then return end end
    if #out == 4 then table.remove(out, 1) end
    out[#out + 1] = move
  end
  for _, move in ipairs(record.level1Moves) do add(move) end
  for _, row in ipairs(record.learnset) do if row.level <= level then add(row.move) end end
  return out
end

local monFields = { level = true, species = true, item = true, moves = true, native = true }
function DSContent.trainers(o)
  local function rows(ctx, number)
    local info, data = ctx:edit(o.path, number), ctx:edit(o.teams, number)
    local flags, out, at = info:u8(0), {}, 0
    for i = 1, info:u8(3) do
      local word = data:u16(at + 4)
      local mon = { species = ctx:id("species", o.packed and word % 1024 or word), level = data:u16(at + 2),
        native = { difficulty = data:u8(at), override = data:u8(at + 1),
          form = o.packed and math.floor(word / 1024) or data:u16(at + 6) } }
      at = at + o.header
      if flags >= 2 then
        mon.item = ctx:id("item", data:u16(at))
        at = at + 2
      end
      if flags % 2 == 1 then
        mon.moves = {}
        for slot = 0, 3 do mon.moves[#mon.moves + 1] = ctx:id("move", data:u16(at + slot * 2)) end
        at = at + 8
      end
      if o.packed then
        mon.native.capsule = data:u16(at)
        at = at + 2
      end
      out[i] = mon
    end
    return out, info
  end
  local function name(ctx, number, value)
    expect(type(value) == "string" and #value <= 12, "a trainer's name has up to 12 characters")
    if value ~= o.name(ctx, number) then ctx:word(o.names, number, value) end
  end
  local codec = { path = o.path, number = trainerNumber, required = { "name", "parties" },
    lists = { parties = true, aiMods = true }, order = { "name", "partyNames", "baseMoney", "aiClass", "aiMods", "parties" } }
  function codec.ids(ctx)
    local out = {}
    for number = 1, ctx.game.cart:archive(o.path).count - 1 do
      if ctx:edit(o.path, number):u8(3) > 0 then out[#out + 1] = tostring(number) end
    end
    return out
  end
  function codec.read(ctx, number)
    local party, info = rows(ctx, number)
    if #party == 0 then return nil end
    local items = {}
    for at = 4, 10, 2 do items[#items + 1] = ctx:id("item", info:u16(at)) end
    local label = o.name(ctx, number)
    return { id = tostring(number), index = number, name = label, partyNames = { label }, parties = { party },
      baseMoney = o.money(ctx, number, info),
      native = { class = info:u8(1), className = o.class(ctx, info:u8(1)), items = items, doubleBattle = o.double(info) } }
  end
  function codec.merge(out, change, current)
    if change.name ~= nil then out.partyNames = { out.name }
    elseif change.partyNames ~= nil and out.partyNames then out.name = out.partyNames[1] or current.name end
  end
  local function class(ctx, value)
    if not ctx:registered("ai_classes", value) then DSContent.refuse("unknown AI class " .. tostring(value)) end
    return value
  end
  codec.write = { name = name, baseMoney = o.pay,
    aiClass = function(ctx, number, value) ctx:set("aiClass", number, class(ctx, value)) end,
    aiMods = function(ctx, number, value)
      expect(Merge.isArray(value), "aiMods must be a list")
      for _, id in ipairs(value) do class(ctx, id) end
      ctx:set("aiMods", number, value)
    end,
    partyNames = function(ctx, number, value)
      if #value ~= 1 then DSContent.refuse("a trainer has one party") end
      name(ctx, number, value[1])
    end,
    parties = function(ctx, number, value, _, old)
      if not Merge.isArray(value) or #value ~= 1 then DSContent.refuse("a trainer has one party") end
      local party, before = value[1], old.parties[1]
      expect(type(party) == "table" and #party >= 1 and #party <= 6, "a party has 1 to 6 Pokemon")
      local info, data = ctx:edit(o.path, number), DSContent.bytes("")
      if o.double(info) and #party < math.min(2, #before) then DSContent.refuse("a double battle needs two Pokemon") end
      local moves, items = info:u8(0) % 2 == 1, info:u8(0) >= 2
      for _, mon in ipairs(party) do
        expect(type(mon) == "table", "invalid trainer Pokemon")
        for key in pairs(mon) do expect(monFields[key], "unknown trainer Pokemon field " .. tostring(key)) end
        moves, items = moves or mon.moves ~= nil, items or mon.item ~= nil
      end
      info:put8(0, (moves and 1 or 0) + (items and 2 or 0))
      info:put8(3, #party)
      for i, mon in ipairs(party) do
        local prior = before[i] or before[#before]
        if mon.native and not equal(mon.native, prior.native) then DSContent.refuse("native extensions are read-only") end
        local species, level = ctx:number("species", mon.species), DSContent.whole(mon.level, 1, 100, "level")
        local same = before[i] and before[i].species == mon.species
        local form, at = same and prior.native.form or 0, #data
        data:put8(at, prior.native.difficulty)
        data:put8(at + 1, same and prior.native.override or 0)
        data:put16(at + 2, level)
        data:put16(at + 4, species + (o.packed and form * 1024 or 0))
        if not o.packed then data:put16(at + 6, form) end
        if items then data:put16(#data, mon.item and ctx:number("item", mon.item) or 0) end
        if moves then
          local list = mon.moves or levelMoves(ctx, species, level)
          expect(#list <= 4, "a Pokemon has up to 4 moves")
          for slot = 1, 4 do data:put16(#data, list[slot] and ctx:number("move", list[slot]) or 0) end
        end
        if o.packed then data:put16(#data, same and prior.native.capsule or 0) end
      end
      if o.packed and #data % 4 ~= 0 then data:put16(#data, 0) end
      ctx:put(o.path, number, info)
      ctx:put(o.teams, number, data)
    end }
  return codec
end

function DSContent.levels(area, single)
  local function fill(rows)
    for _, row in ipairs(type(rows) == "table" and rows or {}) do
      if type(row) == "table" and row.level ~= nil and (row.minLevel == nil or row.maxLevel == nil or single) then
        row.minLevel, row.maxLevel = row.level, row.level
      end
      if type(row) == "table" and not single then row.level = nil end
    end
  end
  if type(area) ~= "table" then return end
  fill(area.slots)
  for _, time in pairs(type(area.times) == "table" and area.times or {}) do
    if type(time) == "table" then fill(time.slots) end
  end
end

local slotFields = { species = true, level = true, minLevel = true, maxLevel = true, chance = true }
function DSContent.slots(ctx, rows, old, name)
  expect(Merge.isArray(rows), name .. " slots must be a list")
  if #rows ~= #old then DSContent.refuse(("%s has %d slots"):format(name, #old)) end
  local out = {}
  for i, row in ipairs(rows) do
    expect(type(row) == "table", "invalid encounter slot")
    for key in pairs(row) do expect(slotFields[key], "unknown encounter field " .. tostring(key)) end
    if row.chance ~= nil and row.chance ~= old[i].chance then DSContent.refuse("the chance of an encounter slot") end
    local low, high = row.minLevel or row.level, row.maxLevel or row.level
    if row.level and old[i].level ~= row.level then low, high = row.level, row.level end
    local changed = low ~= old[i].minLevel or high ~= old[i].maxLevel
    if changed then
      DSContent.whole(low, 1, 100, "minLevel")
      DSContent.whole(high, low, 100, "maxLevel")
    end
    out[i] = { species = row.species ~= old[i].species and ctx:number("species", row.species) or nil,
      low = low, high = high, changed = changed }
  end
  return out
end

function DSContent.area(value, old, name)
  if type(value) ~= "table" or not old then DSContent.refuse("this map has no table for " .. name) end
  for key, part in pairs(value) do
    if key ~= "rate" and key ~= "slots" and key ~= "times" and not equal(part, old[key]) then
      DSContent.refuse("encounters." .. name .. "." .. tostring(key))
    end
  end
  return DSContent.whole(value.rate, 0, 255, "rate")
end

function DSContent.typeChart(index)
  local codec = { lists = {}, required = { "multiplier" }, order = { "multiplier" }, open = true }
  function codec.number(ctx, id)
    local attacker, defender = id:match("^([^>]+)>([^>]+)$")
    if not attacker then return nil end
    return index(DSContent.typeNumber(ctx, attacker)) * 32 + index(DSContent.typeNumber(ctx, defender))
  end
  function codec.ids(ctx)
    local out = {}
    for _, attacker in pairs(ctx.rules.types) do
      for _, defender in pairs(ctx.rules.types) do out[#out + 1] = attacker .. ">" .. defender end
    end
    table.sort(out)
    return out
  end
  function codec.read(_, number) return { multiplier = engine.chart(math.floor(number / 32), number % 32) * 10 } end
  codec.write = { multiplier = function(ctx, number, value)
    ctx:set("matchups", number, DSContent.whole(value, 0, 80, "multiplier") / 10)
  end }
  return codec
end

function DSContent.growthRates(path)
  return { lists = {}, required = { "expForLevel" }, order = { "expForLevel" },
    number = function(_, id) return reverse(engine.schemas.gen3View.GROWTH)[id] end,
    ids = function()
      local out = {}
      for number = 0, 5 do out[number + 1] = DSContent.growthName(number) end
      return out
    end,
    read = function(ctx, number)
      local data = ctx:edit(path, number)
      return { expForLevel = function(level)
        level = math.max(1, math.min(100, math.floor(level)))
        return data:u16(level * 4) + data:u16(level * 4 + 2) * 65536
      end }
    end,
    write = { expForLevel = function(ctx, number, curve)
      expect(type(curve) == "function", "expForLevel must be a function")
      local data, before = ctx:edit(path, number), -1
      for level = 1, 100 do
        local value = DSContent.whole(curve(level), 0, 16777215, "expForLevel")
        expect(value > before, "expForLevel must increase with level")
        before = value
        data:put16(level * 4, value % 65536)
        data:put16(level * 4 + 2, math.floor(value / 65536))
      end
      ctx:put(path, number, data)
    end } }
end

function DSContent.icons(ctx, number, value)
  local path = type(value) == "table" and value.image or value
  expect(type(path) == "string" and path ~= "", "an icon needs an image")
  if not path:find("[/.]") then DSContent.refuse("icon sheets by name") end
  ctx:set("icons", number, path)
end

function DSContent.song(first, last)
  return function(ctx, map, value)
    if type(value) == "string" then
      if not ctx:registered("music", value) then DSContent.refuse("unknown song " .. value) end
      return ctx:set("mapSongs", map, value)
    end
    ctx:set("mapSongs", map, DSContent.whole(value, first, last, "song"))
  end
end

local places = setmetatable({}, { __mode = "k" })
function DSContent.landmarks(bank, count)
  local function known(ctx)
    local cart = ctx.game.cart
    if places[cart] then return places[cart] end
    local out, spell = { ids = {}, numbers = {} }, engine.spell
    for index = 0, count(ctx) - 1 do
      local text = ctx:codec().text.read(ctx, { bank = bank, index = index })
      local name = not text:find("[%[{]") and spell(text)
      if name then
        local id = "LANDMARK_" .. name
        if out.numbers[id] then id = id .. "_" .. index end
        out.ids[#out.ids + 1], out.numbers[id] = id, index
      end
    end
    places[cart] = out
    return out
  end
  return { lists = {}, required = { "name" }, order = { "name" },
    number = function(ctx, id) return known(ctx).numbers[id] end,
    ids = function(ctx) return known(ctx).ids end,
    read = function(ctx, index)
      return { index = index, name = ctx:codec().text.read(ctx, { bank = bank, index = index }) }
    end,
    write = { name = function(ctx, index, value) ctx:word(bank, index, value) end } }
end

function DSContent.messages(place)
  return { value = true, lists = {}, open = true, number = function(ctx, id)
      local bank, index = place(ctx, id)
      return bank and { bank = bank, index = index } or nil
    end,
    write = function(ctx, at, value)
      expect(type(value) == "string", "a message is text")
      ctx:set(at.bank, at.index, value)
    end }
end

return DSContent
