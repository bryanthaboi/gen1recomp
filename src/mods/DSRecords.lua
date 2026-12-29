local UnifiedIds = require("src.mods.UnifiedIds")
local DSRecords = {}

local adapters = { [4] = "src.mods.gen4.Records", [5] = "src.world.game5.Records" }
local games = setmetatable({}, { __mode = "kv" })

function DSRecords.bind(data, game) games[data] = game end

function DSRecords.game(data)
  local game = data and games[data]
  if not game then error("no DS game is open", 0) end
  return game
end

local function adapter(generation) return require(adapters[generation]) end
DSRecords.rules = adapter

function DSRecords.handles(native, generation)
  if not adapters[generation] or type(native) ~= "table" then return false end
  if generation == 5 and native.species == nil then return type(native.id) == "number" end
  return type(native.species or native.starter) == "number"
end

function DSRecords.mon(native, generation, data)
  return adapter(generation).read(DSRecords.game(data), native)
end

function DSRecords.id(value, kind, generation, data)
  if value == nil or value == false or value == 0 or value == "" then return nil end
  local number = tonumber(value)
  if not number then return UnifiedIds.canonical(value, kind, generation) end
  return adapter(generation).name(DSRecords.game(data), kind, number) or tostring(value)
end

function DSRecords.number(id, kind, generation, data)
  if type(id) ~= "string" or id == "" then error(kind .. " must be a string ID", 0) end
  local number = adapter(generation).number(DSRecords.game(data), kind, id)
  if not number then error("unknown " .. kind .. " ID " .. id, 0) end
  return number
end

local FIELDS = { species = true, item = true, name = true, nickname = true, level = true,
  hp = true, maxHp = true, status = true, isEgg = true, stats = true,
  moves = true, native = true, dvs = true, shiny = true }
local STATUS = {
  SLP = "sleep", SLEEP = "sleep", PSN = "poison", POISON = "poison",
  BRN = "burn", BURN = "burn", FRZ = "freeze", FREEZE = "freeze",
  PAR = "paralyze", PARALYZE = "paralyze", PARALYSIS = "paralyze",
  TOX = "toxic", TOXIC = "toxic",
}

local function equal(a, b)
  if a == b then return true end
  if type(a) ~= "table" or type(b) ~= "table" then return false end
  for k, v in pairs(a) do if not equal(v, b[k]) then return false end end
  for k in pairs(b) do if a[k] == nil then return false end end
  return true
end

local function integer(value, low, high)
  return type(value) == "number" and value % 1 == 0 and value >= low and value <= high
end

local function moveChanges(rows, before, number)
  if type(rows) ~= "table" then error("moves must be a list", 0) end
  local count, out, known = 0, {}, {}
  for key in pairs(rows) do
    if not integer(key, 1, 4) then error("invalid move slot", 0) end
    count = count + 1
  end
  if count == 0 then error("a Pokemon needs a move", 0) end
  for slot = 1, count do
    local row = rows[slot]
    if type(row) ~= "table" then error("moves must be a contiguous list", 0) end
    for key in pairs(row) do
      if key ~= "id" and key ~= "pp" and key ~= "maxPp" and key ~= "ppUps" then
        error("unknown move field", 0)
      end
    end
    local id, prior = number("move", row.id), nil
    if known[id] then error("a Pokemon cannot know " .. row.id .. " twice", 0) end
    known[id] = true
    for _, old in pairs(before or {}) do if old.id == row.id then prior = old end end
    if row.ppUps ~= nil and not integer(row.ppUps, 0, 3) then error("invalid PP Ups", 0) end
    local ups = row.ppUps or prior and prior.ppUps or 0
    local fresh = not prior or ups ~= prior.ppUps
    if not fresh and row.maxPp ~= nil and row.maxPp ~= prior.maxPp then
      error("maxPp follows the move and its PP Ups", 0)
    end
    if row.pp ~= nil and not integer(row.pp, 0, 255) then error("invalid move PP", 0) end
    out[slot] = { id = id, pp = row.pp, ups = ups, fresh = fresh,
      maxPp = fresh and row.maxPp ~= (prior and prior.maxPp) and row.maxPp or nil }
  end
  return out
end

local function changes(canonical, before, generation, data)
  local out = {}
  for key in pairs(canonical) do
    if not FIELDS[key] then error("unknown Pokemon field " .. tostring(key), 0) end
  end
  local function changed(key)
    return canonical[key] ~= nil and not equal(canonical[key], before[key])
  end
  local function number(kind, id) return DSRecords.number(id, kind, generation, data) end
  for _, key in ipairs({ "stats", "maxHp", "dvs", "shiny", "isEgg" }) do
    if changed(key) then error(key .. " is read only in Gen " .. generation, 0) end
  end
  local complete = type(canonical.native) == "table"
  local function cleared(key)
    return canonical[key] == false or complete and canonical[key] == nil
  end
  if changed("species") then out.species = number("species", canonical.species) end
  if changed("level") then
    if not integer(canonical.level, 1, 100) then error("invalid level", 0) end
    out.level = canonical.level
  end
  if changed("hp") then
    if not integer(canonical.hp, 0, 65535) then error("invalid hp", 0) end
    out.hp = canonical.hp
  end
  if cleared("item") then out.item = before.item ~= nil and false or nil
  elseif changed("item") then out.item = number("item", canonical.item) end
  if cleared("status") then out.status = before.status ~= nil and false or nil
  elseif changed("status") then
    out.status = STATUS[tostring(canonical.status):upper()]
    if not out.status then error("unknown status", 0) end
  end
  if changed("nickname") and changed("name") and canonical.nickname ~= canonical.name then
    error("nickname and name disagree", 0)
  end
  local name = changed("nickname") and canonical.nickname or changed("name") and canonical.name or nil
  if name ~= nil then
    if type(name) ~= "string" then error("nickname must be a string", 0) end
    out.nickname = name
  end
  if changed("moves") then out.moves = moveChanges(canonical.moves, before.moves, number) end
  return out
end

local function shallow(value)
  local out = {}
  for k, v in pairs(value) do out[k] = v end
  return out
end

function DSRecords.applyMon(native, canonical, generation, data)
  local ok, draft = pcall(function()
    if type(native) ~= "table" or type(canonical) ~= "table" then error("Pokemon must be tables", 0) end
    local wanted = changes(canonical, DSRecords.mon(native, generation, data), generation, data)
    local draft = shallow(native)
    if next(wanted) then adapter(generation).write(DSRecords.game(data), draft, wanted) end
    return draft
  end)
  if not ok then return nil, tostring(draft) end
  for key in pairs(native) do if draft[key] == nil then native[key] = nil end end
  for key, value in pairs(draft) do native[key] = value end
  return true
end

function DSRecords.place(native, generation, data)
  local place, index = adapter(generation).place(DSRecords.game(data), native)
  if place then return place, place % 2 == 0 and "player" or "enemy", index end
end

function DSRecords.species(mon, generation, data)
  return adapter(generation).species(DSRecords.game(data), mon.species or mon.id, mon.form)
end

function DSRecords.move(native, generation, data)
  local rules = adapter(generation)
  local out = { num = native.id, name = native.name }
  for key, field in pairs(rules.moveFields) do out[key] = native[field] end
  out.id = native.id and rules.name(DSRecords.game(data), "move", native.id) or "STRUGGLE"
  out.type, out.category = rules.types[out.type], rules.categories[out.category]
  return out
end

function DSRecords.applyMove(native, value, before, generation, data)
  local rules = adapter(generation)
  local function index(list, name, what)
    for number, known in pairs(list) do if known == name then return number end end
    error("unknown " .. what .. " " .. tostring(name), 0)
  end
  for key in pairs(value) do
    if value[key] ~= before[key] and key ~= "native" then
      if key == "id" then
        error("a move can be changed but not swapped here", 0)
      elseif not rules.moveFields[key] then error("unknown move field " .. tostring(key), 0) end
      local changed = value[key]
      if key == "type" then changed = index(rules.types, changed, "type")
      elseif key == "category" then changed = index(rules.categories, changed, "category")
      elseif not integer(changed, key == "priority" and -7 or 0, 255) then
        error("invalid move " .. key, 0)
      end
      native[rules.moveFields[key]] = changed
    end
  end
end

function DSRecords.create(canonical, generation, data)
  if type(canonical) ~= "table" or canonical.species == nil or canonical.level == nil then
    error("a new Pokemon needs species and level", 0)
  end
  local game = DSRecords.game(data)
  local species = DSRecords.number(canonical.species, "species", generation, data)
  if not integer(canonical.level, 1, 100) then error("invalid level", 0) end
  local native = adapter(generation).create(game, species, canonical.level)
  local rest = shallow(canonical)
  rest.native = nil
  local ok, reason = DSRecords.applyMon(native, rest, generation, data)
  if not ok then error(reason, 0) end
  return native
end

return DSRecords
