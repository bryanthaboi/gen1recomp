local ffi = require("ffi")
local Balls = require("src.core.game5.battle.Balls")
local Gear = require("src.core.game5.battle.Gear")
local Identity = require("src.core.game5.Identity")
local BlackImage = require("src.save_convert.ds.BlackImage")
local Letters = require("src.save_convert.ds.BlackMail")
local Mail = require("src.core.game5.Mail")
local Mon = require("src.save_convert.ds.Mon")
local Ribbons = require("src.save_convert.ds.Ribbons")
local Text = require("src.save_convert.ds.Text")
local View = require("src.save_convert.ds.View")
local BlackMon = {}

local ENGLISH, CURED = 2, 16
local TOXIC, POISON, SLEEP = 6, 5, 2
-- a/0/0/2 bank 70 entry 650.
local EGG = 650

local function toDate(list) return list and { year = 2000 + list[1], month = list[2], day = list[3] } or nil end
local function fromDate(date) return date and { date.year % 100, date.month, date.day } or nil end

local function speciesName(data, record)
  if record.egg then return data.text:get(70, EGG) end
  return data:personal(record.id).name
end

local function paper()
  local bytes = ffi.new("uint8_t[?]", Letters.SIZE)
  return View.new(bytes, 0), bytes
end

local function letter(player, record, version)
  local v, bytes = paper()
  Letters.blank(v, 0, version)
  local held = not record.egg and Mail.held(record) or nil
  if held then
    local own = held.trainer == player.trainerId and held.author == player.name
    if not Letters.write(v, 0, held, own and player.secretId or 0, version) then Letters.blank(v, 0, version) end
  end
  return ffi.string(bytes, Letters.SIZE)
end

function BlackMon.toRaw(data, player, record, party)
  local species = data:personal(record.id, record.form)
  local own = record.otId == nil
  local ivs, evs = {}, {}
  for i = 1, 6 do
    ivs[i] = record.ivs and record.ivs[i] or record.iv
    evs[i] = record.evs and record.evs[i] or 0
  end
  local default = speciesName(data, record)
  local shown = not record.egg and record.nickname and record.nickname ~= "" and record.nickname or default
  local nickname, bad = Text.write(shown, 5, 10)
  if not nickname then return nil, "nickname", bad end
  local ot, wrong = Text.write(record.otName or player.name, 5, 7)
  if not ot then return nil, "ot", wrong end
  local slot = record.abilitySlot or 1
  local raw = { generation = 5, pid = record.pid, species = record.id, item = record.item or 0,
    otId = Identity.origin(player, record), experience = record.exp,
    friendship = record.friendship or species.friendship,
    ability = Gear.ability({ data = data }, record), language = record.language or ENGLISH,
    evs = evs, ivs = ivs, moves = {}, pp = {}, ppUps = {}, egg = record.egg == true,
    nicknamed = record.egg == true or shown ~= default, fateful = record.fateful == true,
    gender = record.gender or 2, form = record.form or 0, nickname = nickname, ot = ot,
    origin = record.origin or BlackImage.number(data.cart.version),
    eggDate = toDate(record.eggOn), metDate = not record.egg and toDate(record.metOn) or nil,
    eggLocation = record.eggLocation or 0, metLocation = not record.egg and record.metLocation or 0,
    markings = record.markings or 0, pokerus = record.pokerus == true and CURED or record.pokerus or 0, ball = record.ball or 4,
    metLevel = record.metLevel or record.level, terrain = record.metTerrain,
    otGender = record.otGender or own and player.gender == "girl" and 1 or 0,
    nature = record.nature or 0, ribbons = Ribbons.write(record.ribbons), hiddenAbility = slot == 3 and species.abilities[3] ~= 0 }
  for i, move in ipairs(record.moves) do
    raw.moves[i], raw.pp[i], raw.ppUps[i] = move.id, move.pp, move.ppUps or 0
  end
  if party then
    raw.level, raw.hp, raw.maxHp, raw.stats = record.level, record.hp, record.maxHp, {}
    for i = 2, 6 do raw.stats[i - 1] = data:stat(record, i) end
    raw.status = record.status == TOXIC and POISON or record.status or 0
    raw.mail = letter(player, record, BlackImage.number(data.cart.version))
  end
  return raw
end

function BlackMon.fromRaw(data, player, raw)
  if raw.species < 1 or raw.species > 649 then return nil, "species", raw.species end
  if #raw.moves == 0 then return nil, "moves" end
  local nickname, bad = Text.read(raw.nickname, 5)
  if not nickname and raw.nicknamed then return nil, "nickname", bad end
  local ot, wrong = Text.read(raw.ot, 5)
  if not ot then return nil, "ot", wrong end
  local owner = raw.otId % 65536
  local secret = (raw.otId - owner) / 65536
  local own = player and owner == player.trainerId and secret == (player.secretId or 0) and ot == player.name
    and raw.otGender == (player.gender == "girl" and 1 or 0)
  local forms = data:personal(raw.species).forms or 1
  local record = { id = raw.species, form = raw.form > 0 and raw.form < forms and raw.form or nil, pid = raw.pid,
    ivs = {}, evs = {}, moves = {}, item = raw.item ~= 0 and raw.item or nil, friendship = raw.friendship,
    nature = raw.nature, gender = raw.gender < 2 and raw.gender or nil,
    language = raw.language ~= ENGLISH and raw.language or nil, fateful = raw.fateful or nil,
    origin = raw.origin ~= BlackImage.number(data.cart.version) and raw.origin or nil,
    eggLocation = raw.eggLocation ~= 0 and raw.eggLocation or nil, eggOn = fromDate(raw.eggDate),
    metLocation = raw.metLocation ~= 0 and raw.metLocation or nil, metOn = fromDate(raw.metDate),
    metTerrain = raw.terrain ~= 0 and raw.terrain or nil,
    metLevel = raw.metLevel > 0 and raw.metLevel or nil, pokerus = raw.pokerus ~= 0 and raw.pokerus or nil,
    ribbons = Ribbons.read(raw.ribbons), markings = (raw.markings or 0) % 64 > 0 and raw.markings % 64 or nil,
    ball = (Balls.valid(raw.ball) or raw.ball == Balls.dream) and raw.ball or 4, egg = raw.egg or nil,
    shiny = Identity.sparkles(raw.otId, raw.pid) or nil }
  if raw.nicknamed and not raw.egg then record.nickname = nickname end
  if not own then record.otId, record.otSecret, record.otName, record.otGender = owner, secret, ot, raw.otGender end
  local species = data:personal(record.id, record.form)
  record.level = 1
  while record.level < 100 and species.exp[record.level + 1] <= raw.experience do record.level = record.level + 1 end
  record.exp = math.min(math.max(raw.experience, species.exp[1]), species.exp[100])
  for i = 1, 6 do record.ivs[i], record.evs[i] = raw.ivs[i], raw.evs[i] end
  record.iv = record.ivs[1]
  record.abilitySlot = raw.hiddenAbility and species.abilities[3] ~= 0 and 3 or nil
  local usual = Identity.slot(species, raw.pid)
  if not record.abilitySlot and species.abilities[usual] == raw.ability then record.abilitySlot = usual end
  for i = 1, 2 do
    if not record.abilitySlot and species.abilities[i] == raw.ability then record.abilitySlot = i end
  end
  if not record.abilitySlot then
    record.abilitySlot, record.ability = usual, raw.ability ~= 0 and raw.ability or nil
  end
  for i, id in ipairs(raw.moves) do
    if id > 559 then return nil, "moves", id end
    record.moves[i] = { id = id, ppUps = raw.ppUps[i] > 0 and math.min(3, raw.ppUps[i]) or nil }
    record.moves[i].pp = math.min(raw.pp[i], data:pp(record.moves[i]))
  end
  record.maxHp = data:stat(record, 1)
  record.hp = record.egg and 0 or record.maxHp
  if raw.level and not record.egg then
    record.hp = math.min(record.maxHp, raw.hp)
    if raw.status >= 1 and raw.status <= POISON then record.status = raw.status end
    if record.status == SLEEP then record.sleepTurns = 1 end
  end
  if raw.mail and Mail.is(record.item) then
    local v, bytes = paper()
    ffi.copy(bytes, raw.mail, Letters.SIZE)
    local held = Letters.read(v, 0)
    if held and Mail.item(held) == record.item then record.mail = held end
  end
  if not data:valid(record) then return nil, "record" end
  return record
end

function BlackMon.pack(data, player, record, party)
  local raw, field, detail = BlackMon.toRaw(data, player, record, party)
  if not raw then return nil, field, detail end
  return Mon.pack(Mon.encode(raw, party)), raw
end

return BlackMon
