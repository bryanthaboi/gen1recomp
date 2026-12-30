local Policy = require("src.online.xgen.Policy")

local DSRecord = {}

local CONTEST = { "cool", "beauty", "cute", "smart", "tough", "sheen" }
local UNOWN, SHAYMIN = 201, 492
-- include/constants/items.h:281
local LAST_COMMON_BALL = 12
local DREAM_BALL = 25
-- include/constants/items.h:913
local FIRST_KURT_ITEM, FIRST_KURT_BALL, KURT_BALLS = 492, 17, 8
local POKERUS_CURED = 16

local KEEP = {
  [4] = { "metDate", "metTerrain", "eggLocation", "eggDate", "metGame", "ribbons", "shinyLeaves", "markings", "mail" },
  [5] = { "metLocation", "metOn", "metTerrain", "origin", "eggLocation", "eggOn", "mail", "ability" },
}

-- src/wireless_trade_select_mon.c:2125
local STAYS = { mood = true, capsule = true, isStarter = true, pcSlot = true, boarded = true, counted = true }

local READ = {
  [4] = { species = true, level = true, experience = true, exp = true, nickname = true, ot = true, otId = true,
    otSecret = true, otGender = true, language = true, pid = true, ivs = true, iv = true, evs = true, moves = true,
    pp = true, ppUps = true, friendship = true, item = true, ability = true, gender = true, nature = true,
    form = true, ball = true, metLocation = true, metLevel = true, pokerus = true, fateful = true, egg = true,
    eggCycles = true, hp = true, maxHp = true, status = true, sleep = true, cool = true, beauty = true,
    cute = true, smart = true, tough = true, sheen = true, shiny = true },
  [5] = { id = true, level = true, exp = true, nickname = true, otName = true, otId = true, otSecret = true,
    otGender = true, language = true, pid = true, shiny = true, iv = true, ivs = true, evs = true, moves = true,
    friendship = true, item = true, ability = true, abilitySlot = true, gender = true, nature = true, form = true,
    ball = true, metLevel = true, pokerus = true, fateful = true, egg = true, hp = true, maxHp = true,
    status = true, sleepTurns = true },
}

local function copy(v)
  if type(v) ~= "table" then return v end
  local out = {}
  for k, x in pairs(v) do out[k] = copy(x) end
  return out
end

local function named(list, fallback)
  local out = {}
  for i, key in ipairs(Policy.STAT_ORDER) do out[key] = tonumber(type(list) == "table" and list[i]) or fallback end
  return out
end

local function listed(map)
  local out = {}
  for i, key in ipairs(Policy.STAT_ORDER) do out[i] = map[key] end
  return out
end

local function personality(rec, data, out)
  local Project = require("src.online.xgen.Project")
  local sp = data.species[out.species]
  if not sp then return 0 end
  local pid = tonumber(rec.pid)
  local gender = sp.genderRatio == 255 and "unknown" or rec.gender == 1 and "female" or rec.gender == 0 and "male"
    or sp.genderRatio == 254 and "female" or sp.genderRatio == 0 and "male" or nil
  local nature = tonumber(rec.nature) or 0
  if pid and pid % 25 == nature and (not gender or Project.gender3(sp.genderRatio, pid) == gender) then return pid end
  local seed = require("src.link.Fingerprint").fnv1a32(table.concat({ out.species, out.otId or 0, tostring(out.exp),
    nature, tostring(rec.gender), table.concat(listed(out.ivs), ",") }, "|"), 0x811C9DC5)
  return require("src.online.xgen.Personality").find(seed, (out.otId or 0) % 65536, out.otSecretId or 0,
    { nature = nature, gender = gender, shiny = rec.shiny == true },
    function(p) return Project.gender3(sp.genderRatio, p) end)
end

local OPEN = {}

OPEN[4] = function(rec, data)
  local moves = {}
  local left, ups = type(rec.pp) == "table" and rec.pp or {}, type(rec.ppUps) == "table" and rec.ppUps or {}
  for i, id in ipairs(type(rec.moves) == "table" and rec.moves or {}) do
    local key = tostring(id)
    moves[i] = { id = id, pp = tonumber(left[key]), ppUps = tonumber(ups[key]) or 0 }
  end
  local sp = data.species[tonumber(rec.species) or -1]
  local out = { species = tonumber(rec.species), level = rec.level, exp = rec.experience or rec.exp,
    otName = rec.ot, moves = moves, ivs = named(rec.ivs, tonumber(rec.iv) or 0), evs = named(rec.evs, 0),
    personality = tonumber(rec.pid), metLocation = rec.metLocation, pokerus = tonumber(rec.pokerus) or 0 }
  local pair = data.abilitiesOf and sp and data.abilitiesOf(out.species, tonumber(rec.form)) or sp and sp.abilities or {}
  out.abilityNum = (pair[2] or 0) ~= 0 and (out.personality or 0) % 2 or 0
  for i = 1, 2 do
    if rec.ability and rec.ability ~= 0 and pair[i] == rec.ability then out.abilityNum = i - 1 break end
  end
  for _, key in ipairs(CONTEST) do
    if (tonumber(rec[key]) or 0) > 0 then
      out.contest = out.contest or { cool = 0, beauty = 0, cute = 0, smart = 0, tough = 0, sheen = 0 }
      out.contest[key] = tonumber(rec[key])
    end
  end
  return out
end

OPEN[5] = function(rec, data)
  local out = { species = tonumber(rec.id), level = rec.level, exp = rec.exp, otName = rec.otName, moves = {},
    ivs = named(rec.ivs, tonumber(rec.iv) or 0), evs = named(rec.evs, 0),
    abilityNum = (tonumber(rec.abilitySlot) or 1) - 1,
    pokerus = rec.pokerus == true and POKERUS_CURED or tonumber(rec.pokerus) or 0 }
  for i, move in ipairs(type(rec.moves) == "table" and rec.moves or {}) do
    if type(move) ~= "table" then move = {} end
    out.moves[i] = { id = move.id, pp = move.pp, ppUps = tonumber(move.ppUps) or 0 }
  end
  local owner = tonumber(rec.otId) or 0
  out.otId = owner % 65536
  out.otSecretId = tonumber(rec.otSecret) or math.floor(owner / 65536)
  out.nature = tonumber(rec.nature) or 0
  out.personality = personality(rec, data, out)
  return out
end

function DSRecord.open(rec, data)
  local out = OPEN[data.generation](rec, data)
  out.nickname, out.otId = rec.nickname, out.otId or rec.otId
  out.otSecretId = out.otSecretId or tonumber(rec.otSecret) or 0
  out.otGender, out.language = rec.otGender, rec.language
  out.friendship, out.item = rec.friendship, tonumber(rec.item) or 0
  if out.friendship == nil and data.species[out.species or -1] then
    out.friendship = data.species[out.species].friendship
  end
  out.form, out.pokeball, out.metLevel = tonumber(rec.form), rec.ball, rec.metLevel
  out.fatefulEncounter = rec.fateful == true or nil
  out.isEgg = rec.egg and true or false
  out.hp, out.status = rec.hp, rec.status
  return out
end

function DSRecord.dropped(rec, generation, sameGen)
  local kept, out = {}, {}
  if sameGen then
    for _, key in ipairs(KEEP[generation]) do kept[key] = true end
  end
  for key, value in pairs(rec) do
    if not (READ[generation][key] or kept[key] or STAYS[key]) then out[#out + 1] = { field = key, value = value } end
  end
  table.sort(out, function(a, b) return tostring(a.field) < tostring(b.field) end)
  return out
end

local CLOSE = {}

CLOSE[4] = function(neutral, data, source)
  local out = { species = neutral.species, experience = neutral.exp, ot = neutral.otName, pid = neutral.personality,
    moves = {}, pp = {}, mood = 0 }
  local Forms = require("src.core.game4.Forms")
  local form = Forms.valid(neutral.species, neutral.form)
  if neutral.species == SHAYMIN then form = 0 end
  out.form = form > 0 and form or nil
  for i, move in ipairs(neutral.moves) do
    local key = tostring(move.id)
    out.moves[i], out.pp[key] = move.id, move.pp
    if (move.ppUps or 0) > 0 then
      out.ppUps = out.ppUps or {}
      out.ppUps[key] = move.ppUps
    end
  end
  local ratio = data.species[neutral.species].genderRatio
  out.gender = ratio == 255 and 2 or (ratio == 254 or neutral.personality % 256 < ratio) and 1 or 0
  local pair = data.abilitiesOf and data.abilitiesOf(neutral.species, form) or data.species[neutral.species].abilities
  out.ability = neutral.abilityNum == 1 and (pair[2] or 0) ~= 0 and pair[2] or pair[1]
  out.pokerus = neutral.pokerus > 0 and neutral.pokerus or nil
  for _, key in ipairs(CONTEST) do
    local value = neutral.contest and neutral.contest[key] or 0
    if value > 0 then out[key] = value end
  end
  out.metLocation = neutral.metLocation
  if source then
    for _, key in ipairs(KEEP[4]) do out[key] = copy(source[key]) end
  end
  return out, form
end

CLOSE[5] = function(neutral, data, source)
  local out = { id = neutral.species, exp = neutral.exp, otName = neutral.otName, pid = neutral.personality,
    moves = {}, nature = neutral.nature }
  local form = tonumber(neutral.form) or 0
  if data.formsOf and form >= data.formsOf(neutral.species) or neutral.species == SHAYMIN then form = 0 end
  out.form = form > 0 and form or nil
  for i, move in ipairs(neutral.moves) do
    local base, ups = data.moves[move.id].pp, move.ppUps or 0
    out.moves[i] = { id = move.id, pp = base + math.floor(base * ups / 5), ppUps = ups > 0 and ups or nil }
  end
  local ratio = data.species[neutral.species].genderRatio
  if ratio ~= 255 then out.gender = (ratio == 254 or neutral.personality % 256 < ratio) and 1 or 0 end
  out.abilitySlot = (neutral.abilityNum or 0) + 1
  out.shiny = neutral.shiny or nil
  out.pokerus = neutral.pokerus > 0 and neutral.pokerus or nil
  if source then
    for _, key in ipairs(KEEP[5]) do out[key] = copy(source[key]) end
    out.pid, out.abilitySlot, out.gender, out.shiny = source.pid, source.abilitySlot, source.gender, source.shiny
  end
  return out, form
end

function DSRecord.ball(ball, generation)
  ball = tonumber(ball) or Policy.ITEM_POKE_BALL
  local from, to = FIRST_KURT_BALL, FIRST_KURT_ITEM
  if generation == 5 then from, to = to, from end
  if ball >= from and ball < from + KURT_BALLS then return ball - from + to end
  local held = generation == 4 or ball <= LAST_COMMON_BALL
  if generation == 5 then held = ball >= 1 and ball <= DREAM_BALL end
  return held and ball or Policy.ITEM_POKE_BALL
end

function DSRecord.close(neutral, data, source)
  local generation = data.generation
  local out, form = CLOSE[generation](neutral, data, source)
  out.level, out.nickname, out.otId = neutral.level, neutral.nickname, neutral.otId
  out.otSecret = (neutral.otSecretId or 0) ~= 0 and neutral.otSecretId or nil
  out.otGender, out.language = neutral.otGender, neutral.language
  out.ivs, out.evs = listed(neutral.ivs), listed(neutral.evs)
  if generation == 5 then out.iv = out.ivs[1] end
  out.friendship, out.item = neutral.friendship, neutral.item ~= 0 and neutral.item or nil
  out.ball, out.metLevel = DSRecord.ball(neutral.pokeball, generation), neutral.metLevel
  out.fateful = neutral.fatefulEncounter or nil
  local base = data.baseOf and data.baseOf(neutral.species, form) or data.species[neutral.species].base
  local stats = require("src.online.xgen.Project").stats3(base, neutral.level, neutral.ivs, neutral.evs, neutral.nature,
    neutral.species)
  out.hp, out.maxHp = stats.hp, stats.hp
  return out, form
end

DSRecord.UNOWN = UNOWN

return DSRecord
