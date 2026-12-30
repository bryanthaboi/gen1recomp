local Actors = require("src.core.game4.Actors")
local Cart = require("src.import.gen4.Cart")
local Identity = require("src.core.game4.Identity")
local Forms = require("src.core.game4.Forms")
local Roster = require("src.core.game4.battle.Roster")
local Rules = require("src.core.game4.battle.Rules")
local Mon = require("src.save_convert.ds.Mon")
local Ribbons = require("src.save_convert.ds.Ribbons")
local Text = require("src.save_convert.ds.Text")
local HeartGoldMon = {}

local CONTEST = { "cool", "beauty", "cute", "smart", "tough", "sheen" }
-- include/constants/pokemon.h:75
local STATUS = { { "toxic", 128 }, { "paralyze", 64 }, { "freeze", 32 }, { "burn", 16 }, { "poison", 8 } }
local EGG_NAME = { 237, 494 }
local FIRST_KURT_BALL, FIRST_KURT_ITEM = 17, 492
local HEARTGOLD, ENGLISH, NEW_BARK = 7, 2, 126

local function toDate(text)
  local year, month, day = tostring(text or ""):match("^(%d%d%d%d)%-(%d%d)%-(%d%d)$")
  return year and { year = tonumber(year), month = tonumber(month), day = tonumber(day) } or nil
end

local function fromDate(date)
  return date and ("%04d-%02d-%02d"):format(date.year, date.month, date.day) or nil
end

function HeartGoldMon.speciesName(cart, species) return Rules.message(cart, 237, species) end

function HeartGoldMon.toRaw(cart, player, record, party)
  local mon = Roster.mon(cart, record)
  local own = record.otId == nil
  local ivs, evs, contest = {}, {}, {}
  for i = 1, 6 do
    ivs[i] = record.ivs and record.ivs[i] or record.iv or 15
    evs[i] = record.evs and record.evs[i] or 0
    contest[i] = record[CONTEST[i]] or 0
  end
  local default = record.egg and Rules.message(cart, EGG_NAME[1], EGG_NAME[2])
    or HeartGoldMon.speciesName(cart, record.species)
  local shown = not record.egg and record.nickname and record.nickname ~= "" and record.nickname or default
  local nickname, bad = Text.write(shown, 4, 10)
  if not nickname then return nil, "nickname", bad end
  local ot, wrong = Text.write(record.ot or player.name, 4, 7)
  if not ot then return nil, "ot", wrong end
  local ball = record.ball or 4
  if ball >= FIRST_KURT_ITEM then ball = ball - FIRST_KURT_ITEM + FIRST_KURT_BALL end
  local unplaced = record.isStarter and not record.metLocation
  local raw = { generation = 4, pid = record.pid, species = record.species, item = record.item or 0,
    otId = own and (player.secretId or 0) * 65536 + (player.trainerId or 0)
      or (record.otSecret or 0) * 65536 + record.otId,
    experience = record.egg and 0 or mon.experience,
    friendship = record.egg and (record.eggCycles or 0) or Roster.friendship(cart, record),
    ability = mon.ability, markings = record.markings, language = record.language or ENGLISH,
    evs = evs, contest = contest, ivs = ivs, moves = {}, pp = {}, ppUps = {},
    ribbons = Ribbons.write(record.ribbons), egg = record.egg == true,
    nicknamed = not record.egg and shown ~= default, fateful = record.fateful == true,
    gender = mon.gender, form = record.form or 0, nickname = nickname, ot = ot,
    origin = record.metGame or Cart.gameVersionId(cart), eggDate = toDate(record.eggDate), metDate = toDate(record.metDate),
    eggLocation = record.eggLocation or 0, metLocation = record.metLocation or unplaced and NEW_BARK or 0,
    pokerus = record.pokerus, ball = ball, terrain = record.metTerrain or record.isStarter and 12 or nil,
    metLevel = record.metLevel or unplaced and 5 or record.egg and 0 or record.level,
    otGender = record.otGender or own and player.sprite == Actors.female and 1 or 0,
    shinyLeaves = record.shinyLeaves, mood = record.mood }
  -- src/scrcmd_mystery_gift.c:215
  raw.oldBall = raw.origin ~= HEARTGOLD and raw.origin ~= HEARTGOLD + 1
    or raw.fateful and not raw.egg and raw.eggLocation == 0 and raw.metLocation >= 3000
  if raw.item > 536 then return nil, "item", raw.item end
  for i, move in ipairs(mon.moves) do
    if move.id > 467 then return nil, "moves", move.id end
    raw.moves[i] = move.id
    raw.pp[i] = record.pp and record.pp[move.key] or move.maxPP
    raw.ppUps[i] = record.ppUps and record.ppUps[move.key] or 0
  end
  if party then
    raw.level, raw.hp, raw.maxHp = mon.level, mon.hp, mon.maxHp
    raw.stats = { mon.attack, mon.defense, mon.speed, mon.specialAttack, mon.specialDefense }
    raw.capsule, raw.status = record.capsule, 0
    if record.status == "sleep" then raw.status = math.max(1, math.min(7, record.sleep or 1)) end
    for _, row in ipairs(STATUS) do if record.status == row[1] then raw.status = row[2] end end
  end
  return raw
end

local function level(cart, species, experience)
  local total = Rules.mon(cart, species, 1, {}, {}).growth.u32
  local at = 1
  while at < 100 and total((at + 1) * 4) <= experience do at = at + 1 end
  return at, total
end

function HeartGoldMon.fromRaw(cart, player, raw)
  if raw.species < 1 or raw.species > 493 then return nil, "species", raw.species end
  if #raw.moves == 0 then return nil, "moves" end
  local nickname, bad = Text.read(raw.nickname, 4)
  if not nickname and raw.nicknamed then return nil, "nickname", bad end
  local ot, wrong = Text.read(raw.ot, 4)
  if not ot then return nil, "ot", wrong end
  local owner = raw.otId % 65536
  local secret = (raw.otId - owner) / 65536
  local gender = player and (player.sprite == Actors.female and 1 or 0)
  local own = player and owner == player.trainerId and secret == (player.secretId or 0) and ot == player.name
    and raw.otGender == gender
  local at, total = level(cart, raw.species, raw.experience)
  if raw.egg then at = 1 end
  local record = { species = raw.species, level = at, experience = math.min(raw.experience, total(400)),
    pid = raw.pid, gender = raw.gender, ivs = {}, evs = {}, moves = {}, pp = {},
    item = raw.item ~= 0 and raw.item or nil, ability = raw.ability ~= 0 and raw.ability or nil,
    markings = (raw.markings or 0) % 64 ~= 0 and raw.markings % 64 or nil,
    language = raw.language ~= ENGLISH and raw.language or nil, ribbons = Ribbons.read(raw.ribbons),
    fateful = raw.fateful or nil, metGame = raw.origin ~= Cart.gameVersionId(cart) and raw.origin or nil,
    metDate = fromDate(raw.metDate), eggDate = fromDate(raw.eggDate),
    metLocation = raw.metLocation ~= 0 and raw.metLocation or nil,
    eggLocation = raw.eggLocation ~= 0 and raw.eggLocation or nil,
    pokerus = raw.pokerus ~= 0 and raw.pokerus or nil, metTerrain = raw.terrain ~= 0 and raw.terrain or nil,
    shinyLeaves = (raw.shinyLeaves or 0) ~= 0 and raw.shinyLeaves or nil, mood = raw.mood }
  if raw.nicknamed then record.nickname = nickname end
  if not own then record.ot, record.otId, record.otSecret, record.otGender = ot, owner, secret, raw.otGender end
  if raw.egg then record.egg, record.eggCycles = true, raw.friendship
  else record.friendship, record.metLevel = raw.friendship, raw.metLevel end
  record.ball = raw.ball >= FIRST_KURT_BALL and raw.ball - FIRST_KURT_BALL + FIRST_KURT_ITEM or raw.ball
  if record.ball == 0 then record.ball = 4 end
  local form = Forms.valid(raw.species, raw.form)
  record.form = form > 0 and form or nil
  for i = 1, 6 do
    record.ivs[i], record.evs[i] = raw.ivs[i], raw.evs[i]
    if raw.contest[i] > 0 then record[CONTEST[i]] = raw.contest[i] end
  end
  if not Identity.validEvs(record.evs) then return nil, "evs" end
  for i, id in ipairs(raw.moves) do
    local key = tostring(id)
    if record.pp[key] then return nil, "moves", id end
    record.moves[i], record.pp[key] = id, raw.pp[i]
    if raw.ppUps[i] > 0 then
      record.ppUps = record.ppUps or {}
      record.ppUps[key] = math.min(3, raw.ppUps[i])
    end
  end
  local built, mon = pcall(Roster.mon, cart, record)
  if not built then return nil, "build", mon end
  for _, move in ipairs(mon.moves) do record.pp[move.key] = math.min(record.pp[move.key], move.maxPP) end
  record.maxHp, record.hp = mon.maxHp, mon.maxHp
  if raw.level then
    record.hp = math.min(mon.maxHp, raw.hp)
    record.capsule = (raw.capsule or 0) ~= 0 and raw.capsule or nil
    if raw.status % 8 > 0 then record.status, record.sleep = "sleep", raw.status % 8 end
    for _, row in ipairs(STATUS) do
      if math.floor(raw.status / row[2]) % 2 == 1 then record.status = row[1] break end
    end
  end
  return record
end

function HeartGoldMon.pack(cart, player, record, party)
  local raw, field, detail = HeartGoldMon.toRaw(cart, player, record, party)
  if not raw then return nil, field, detail end
  return Mon.pack(Mon.encode(raw, party)), raw
end

return HeartGoldMon
