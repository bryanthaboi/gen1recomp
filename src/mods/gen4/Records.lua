-- One HeartGold Pokémon as mods see it, in the shape UnifiedRecords uses for
-- the other games. The cartridge works out stats and PP limits, so they come
-- from there. The result is a copy: changing it changes nothing.
local Holding = require("src.core.game4.battle.Holding")
local Identity = require("src.core.game4.Identity")
local Roster = require("src.core.game4.battle.Roster")
local Rules = require("src.core.game4.battle.Rules")
local Shiny = require("src.core.game4.battle.Shiny")
local Stats = require("src.core.game4.battle.Stats")
local Merge = require("src.mods.Merge")
local Ids = require("src.mods.gen4.Ids")
local Records = {}

local SHORT_STATUS = { sleep = "SLP", poison = "PSN", burn = "BRN",
  freeze = "FRZ", paralyze = "PAR", toxic = "TOX" }

-- mon is one that the game has built, such as those in a battle. record is
-- where it comes from, if it is the player's.
function Records.view(cart, mon, record, player)
  local ids = Ids.of(cart)
  local ups, item = record and record.ppUps, mon.item or record and record.item
  local moves = {}
  for slot, move in ipairs(mon.moves) do
    moves[slot] = { id = ids:name("move", move.id), pp = mon.pp[move.key],
      maxPp = move.maxPP, ppUps = ups and ups[move.key] or 0 }
  end
  return {
    species = ids:name("species", mon.species),
    item = item and ids:name("item", item) or nil,
    name = mon.name, nickname = mon.nickname,
    level = mon.level, hp = mon.hp, maxHp = mon.maxHp,
    status = SHORT_STATUS[mon.status], isEgg = mon.egg == true,
    stats = { hp = mon.maxHp, attack = mon.attack, defense = mon.defense,
      speed = mon.speed, special = mon.specialAttack,
      specialAttack = mon.specialAttack, specialDefense = mon.specialDefense },
    moves = moves,
    shiny = Shiny.of(player, record or mon),
  }
end

function Records.mon(cart, record, player)
  -- Building one fills in its PP, in the table it is given.
  local out = Records.view(cart, Roster.mon(cart, Merge.deepCopy(record)), record, player)
  out.native = Merge.deepCopy(record)
  return out
end

local function built(mon) return type(mon.volatile) == "table" end

local function scalars(value)
  local out = {}
  for key, row in pairs(value) do
    if type(row) ~= "table" and type(row) ~= "function" then out[key] = row end
  end
  return out
end

function Records.read(game, mon)
  if not built(mon) then return Records.mon(game.cart, mon, game.player) end
  local out = Records.view(game.cart, mon, nil, game.player)
  out.native = scalars(mon)
  return out
end

function Records.name(game, kind, number) return Ids.of(game.cart):name(kind, number) end
function Records.number(game, kind, id) return Ids.of(game.cart):id(kind, id) end

local function setMoves(cart, mon, rows)
  local ids, pp, ups = {}, {}, {}
  for slot, row in ipairs(rows) do
    local key = tostring(row.id)
    ids[slot] = row.id
    ups[key] = row.ups > 0 and row.ups or nil
    local move = Rules.move(cart, row.id, {}, ups)
    if row.maxPp and row.maxPp ~= move.maxPP then error("maxPp follows the move and its PP Ups", 0) end
    if row.pp and row.pp > move.maxPP then error("invalid move PP", 0) end
    pp[key] = row.pp or move.maxPP
  end
  mon.pp, mon.ppUps = pp, next(ups) and ups or nil
  return ids
end

local function setStatus(mon, status)
  if status == nil then return end
  mon.status = status or nil
  mon.sleep = status == "sleep" and 3 or nil
end

local function writeRecord(cart, record, wanted)
  record.pp = Merge.deepCopy(record.pp or {})
  if wanted.item ~= nil then
    if wanted.item and not require("src.core.game4.Inventory").holdable(cart, wanted.item) then
      error("that item cannot be held", 0)
    end
    record.item = wanted.item or nil
  end
  if wanted.nickname then record.nickname = wanted.nickname ~= "" and wanted.nickname or nil end
  if not record.moves then Roster.store(record, Roster.mon(cart, record)) end
  if wanted.moves then record.moves = setMoves(cart, record, wanted.moves) end
  if wanted.species or wanted.level then
    if wanted.species then record.species, record.form, record.ability = wanted.species, nil, nil end
    if wanted.level then record.level = wanted.level end
    if record.pid and wanted.species then record.gender = Identity.gender(cart, record.species, record.pid) end
    record.experience = Roster.mon(cart, record).growth.u32(record.level * 4)
    Roster.recount(cart, record)
  end
  setStatus(record, wanted.status)
  if wanted.hp then
    record.maxHp = record.maxHp or Roster.mon(cart, record).maxHp
    if wanted.hp > record.maxHp then error("hp exceeds maxHp", 0) end
    record.hp = wanted.hp
  end
end

local function writeBuilt(cart, mon, wanted)
  if wanted.species or wanted.level then
    local ids = {}
    for slot, move in ipairs(mon.moves) do ids[slot] = move.id end
    local form = not wanted.species and mon.form or nil
    local iv = mon.ivs or mon.iv
    local full = mon.hp == mon.maxHp
    local ups = {}
    for _, move in ipairs(mon.moves) do
      ups[move.key] = mon.ppUps and mon.ppUps[move.key]
    end
    local fresh = Rules.mon(cart, wanted.species or mon.species, wanted.level or mon.level,
      Merge.deepCopy(mon.pp), ids, iv, ups, form)
    Stats.count(cart, fresh, iv, mon.evs, (mon.pid or 0) % 25)
    if (mon.pid or 0) % 2 == 1 and fresh.secondAbility ~= 0 then fresh.ability = fresh.secondAbility end
    if mon.pid then fresh.gender = Identity.gender(cart, fresh.species, mon.pid) end
    fresh.female = fresh.gender == 1
    if mon.nickname and mon.nickname ~= "" then fresh.name = mon.nickname end
    fresh.hp = full and fresh.maxHp or math.min(mon.hp, fresh.maxHp)
    fresh.stages, fresh.volatile = mon.stages, mon.volatile
    if not wanted.species then fresh.ability = mon.ability end
    for key, value in pairs(fresh) do mon[key] = value end
    mon.form = form
    if mon.experience then mon.experience = mon.growth.u32(mon.level * 4) end
    if mon.item or mon.species == 493 then Holding.hold(cart, mon, mon.item) end
  end
  if wanted.item ~= nil then
    mon.item = wanted.item or nil
    Holding.hold(cart, mon, mon.item)
  end
  if wanted.nickname then
    mon.nickname = wanted.nickname ~= "" and wanted.nickname or nil
    mon.name = mon.nickname or Rules.message(cart, 237, mon.species) or Rules.name(mon.species)
  end
  if wanted.moves then
    local ids, moves = setMoves(cart, mon, wanted.moves), {}
    for slot, id in ipairs(ids) do moves[slot] = Rules.move(cart, id, mon.pp, mon.ppUps) end
    mon.moves = moves
  end
  setStatus(mon, wanted.status)
  if wanted.hp then
    if wanted.hp > mon.maxHp then error("hp exceeds maxHp", 0) end
    mon.hp = wanted.hp
  end
end

function Records.write(game, mon, wanted)
  return (built(mon) and writeBuilt or writeRecord)(game.cart, mon, wanted)
end

function Records.create(game, species, level)
  local mon = Rules.mon(game.cart, species, level)
  mon.iv, mon.pid, mon.shiny, mon.friendship = 15, 0, false, 70
  mon.gender = Identity.gender(game.cart, species, 0)
  mon.female = mon.gender == 1
  return mon
end

Records.categories = { [0] = "physical", "special", "status" }
Records.moveFields = { type = "type", category = "category", power = "power",
  accuracy = "accuracy", priority = "priority", pp = "maxPP" }
Records.types = require("src.core.game4.TypeList").names

-- include/constants/pokemon.h:565
Records.evolutions = {
  "EVO_FRIENDSHIP", "EVO_FRIENDSHIP_DAY", "EVO_FRIENDSHIP_NIGHT", "EVO_LEVEL",
  "EVO_TRADE", "EVO_TRADE_ITEM", "EVO_STONE", "EVO_LEVEL_ATK_GT_DEF",
  "EVO_LEVEL_ATK_EQ_DEF", "EVO_LEVEL_ATK_LT_DEF", "EVO_LEVEL_PID_LO", "EVO_LEVEL_PID_HI",
  "EVO_LEVEL_NINJASK", "EVO_LEVEL_SHEDINJA", "EVO_BEAUTY", "EVO_STONE_MALE",
  "EVO_STONE_FEMALE", "EVO_ITEM_DAY", "EVO_ITEM_NIGHT", "EVO_HAS_MOVE",
  "EVO_OTHER_PARTY_MON", "EVO_LEVEL_MALE", "EVO_LEVEL_FEMALE", "EVO_CORONET",
  "EVO_ETERNA", "EVO_ROUTE217" }
Records.evolutionItems = { EVO_TRADE_ITEM = true, EVO_STONE = true, EVO_STONE_MALE = true,
  EVO_STONE_FEMALE = true, EVO_ITEM_DAY = true, EVO_ITEM_NIGHT = true }

function Records.species(game, number, form)
  local Forms = require("src.core.game4.Forms")
  local data = game.cart:member("a/0/0/2", Forms.index(number, form))
  local types = { Records.types[data:byte(7)], Records.types[data:byte(8)] }
  if types[2] == types[1] then types[2] = nil end
  return { id = Records.name(game, "species", number), num = number,
    name = Rules.message(game.cart, 237, number) or Rules.name(number), types = types,
    baseStats = { hp = data:byte(1), attack = data:byte(2), defense = data:byte(3),
      speed = data:byte(4), specialAttack = data:byte(5), specialDefense = data:byte(6) },
    catchRate = data:byte(9), baseExp = data:byte(10) }
end

function Records.place(game, mon)
  local battle = game.battle
  if not battle or not battle.position then return nil end
  local side, slot = battle:position(mon)
  if side then return 2 * slot - 3 + side, battle:indexAt(side, slot) end
end

return Records
