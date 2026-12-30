local Catalog = require("src.box.Catalog")
local DS = require("src.box.DS")
local GameVersion = require("src.core.GameVersion")
local Store = require("src.box.Store")

local DSMigration = {}
local STATS = { "hp", "atk", "def", "spe", "spa", "spd" }
local CONTEST = { "cool", "beauty", "cute", "smart", "tough", "sheen" }
local MET_GAME = { sapphire = 1, ruby = 2, emerald = 3, firered = 4, leafgreen = 5 }
-- include/constants/map_sections.h:59
local PAL_PARK = 55
local PICHU = 172
local POKE_TRANSFER = 30001
local REASONS = {
  egg = "Hatch this Egg before converting.",
  mail = "Remove held mail before converting.",
  item_unknown = "The held item is unknown in the source game.",
  item_unrepresentable = "The destination cannot represent this held item.",
  species_missing = "The destination cannot represent this species.",
  nickname_unencodable = "The destination cannot represent this nickname without changing it.",
  ot_unencodable = "The destination cannot represent this trainer name without changing it.",
  ot_invalid = "The original trainer data is missing or invalid.",
  no_moves = "This Pokémon has no moves the destination knows.",
  replacement_not_legal = "The replacement moveset does not fit the destination.",
  personality_unrepresentable = "No personality can preserve this Pokémon's nature, gender and form.",
  traits_unrepresentable = "The destination cannot preserve this Pokémon's gender, shininess and form.",
  missing_import = "Import both games' ROMs before converting.",
}
local KEEP = {
  [3] = { "personality", "otSecretId", "otGender", "language", "metLocation", "metLevel", "metGame", "pokeball",
    "ribbons", "championRibbon", "contest", "markings", "modernFatefulEncounter", "abilityNum" },
  [4] = { "pid", "otSecret", "otGender", "language", "metLocation", "metLevel", "metDate", "metTerrain", "metGame",
    "eggLocation", "eggDate", "ball", "ribbons", "shinyLeaves", "markings", "fateful", "gender",
    "cool", "beauty", "cute", "smart", "tough", "sheen" },
  [5] = { "pid", "nature", "otSecret", "otGender", "language", "metLocation", "metLevel", "metOn", "metTerrain", "origin",
    "eggLocation", "eggOn", "ball", "ribbons", "markings", "fateful", "gender", "shiny", "abilitySlot" },
}
local CAUGHT = { "caughtTime", "caughtLevel", "caughtLocation", "caughtByGender", "caughtData" }

local function lastOrigin(entry, generation)
  local archives = type(entry.archives) == "table" and entry.archives or {}
  for i = #archives, 1, -1 do
    local row = archives[i]
    if type(row) == "table" and row.generation == generation and type(row.mon) == "table" then return row end
  end
end

local function remark(marks)
  marks = (marks or 0) % 16
  local second, third = math.floor(marks / 2) % 2, math.floor(marks / 4) % 2
  return marks - second * 2 - third * 4 + third * 2 + second * 4
end

local function name(row, key) return type(row) == "table" and row.name or row or tostring(key) end

local function neutral(entry)
  local mon = Store.copy(entry.mon)
  if DS.is(entry.generation) then return mon end
  if entry.generation == 3 then
    mon.speciesId, mon.item = mon.species, mon.heldItem or mon.item
    mon.fatefulEncounter = mon.modernFatefulEncounter
  elseif type(mon.caughtByGender) == "string" then
    mon.caughtByGender = mon.caughtByGender == "girl" and 1 or 0
  end
  return mon
end

local function transferred(entry, version, out, today)
  local from, to = entry.generation, GameVersion.generation(version)
  local mon = entry.mon
  if from == 3 and to == 4 then
    out.metGame, out.metLocation, out.metLevel = mon.metGame or MET_GAME[entry.version], PAL_PARK, out.level
    out.metDate = os.date("%Y-%m-%d", today)
    out.markings = remark(mon.markings) > 0 and remark(mon.markings) or nil
    local Ribbons, held = require("src.core.game3.rse.ribbons"), {}
    local word = Ribbons.word(mon)
    for _, field in ipairs(Ribbons.FIELDS) do
      local first = Ribbons.ID[field.name:upper()] or Ribbons.ID[field.name:upper() .. "_NORMAL"]
      local count = math.floor(word / 2 ^ field.shift) % 2 ^ field.bits
      if first then for i = 0, count - 1 do held[tostring(first + i)] = true end end
    end
    out.ribbons = next(held) and held or nil
    return true
  elseif from == 4 and to == 5 then
    local date = os.date("*t", today)
    out.origin, out.metLocation, out.metLevel = mon.metGame, POKE_TRANSFER, out.level
    out.metOn = { date.year % 100, date.month, date.day }
    out.markings, out.ribbons = mon.markings, Store.copy(mon.ribbons)
    out.eggLocation = mon.eggLocation and require("src.save_convert.ds.Mon").placeDP(mon.eggLocation)
    out.metTerrain = mon.metTerrain
    local year, month, day = tostring(mon.eggDate or ""):match("^(%d+)-(%d+)-(%d+)")
    if year then out.eggOn = { tonumber(year) % 100, tonumber(month), tonumber(day) } end
    return true
  end
end

local function abilitySlot(data, home)
  local mon = home.mon
  if home.generation == 5 then return (mon.abilitySlot or 1) - 1 end
  if home.generation == 3 then return mon.abilityNum end
  local species = data.species[mon.species]
  local pair = data.abilitiesOf and data.abilitiesOf(mon.species, mon.form or 0) or species and species.abilities or {}
  return mon.ability and mon.ability == pair[2] and mon.ability ~= pair[1] and 1 or 0
end

local function comeHome(entry, version, out, data)
  local generation = GameVersion.generation(version)
  local home = lastOrigin(entry, generation)
  if not home or home.mon.otId ~= out.otId then return nil end
  local was = require("src.box.Records").stampOrigin(generation, Store.copy(home.mon), home.version)
  if generation < 3 then
    if generation == 2 then for _, key in ipairs(CAUGHT) do out[key] = Store.copy(was[key]) end
    else out.catchRate = was.catchRate or out.catchRate end
    out.dvs = Store.copy(was.dvs) or out.dvs
    for key, value in pairs(out.statExp) do out.statExp[key] = math.max(value, (was.statExp or {})[key] or 0) end
    return home
  end
  for _, key in ipairs(KEEP[generation]) do out[key] = Store.copy(was[key]) end
  if type(was.ivs) == "table" then out.ivs = Store.copy(was.ivs) end
  if generation == 5 then out.iv = out.ivs[1] end
  if entry.generation < 3 and type(was.evs) == "table" then
    local total = 0
    for key, value in pairs(was.evs) do
      out.evs[key] = math.max(out.evs[key] or 0, value)
    end
    for _, value in pairs(out.evs) do total = total + value end
    if total > 510 then for key, value in pairs(out.evs) do out.evs[key] = math.floor(value * 510 / total) end end
  end
  if generation == 4 then
    local slot = abilitySlot(data, home)
    local pair = data.abilitiesOf and data.abilitiesOf(out.species, out.form or 0) or data.species[out.species].abilities
    out.ability = slot == 1 and (pair[2] or 0) ~= 0 and pair[2] or pair[1]
  end
  return home
end

local function older(entry, version, rec, to)
  local generation = GameVersion.generation(version)
  local out = { species = rec.species, nickname = rec.nickname, ot = rec.otName or rec.ot, otId = rec.otId, level = rec.level,
    moves = {}, pokerus = generation > 1 and (rec.pokerus or 0) or nil }
  out.otName = out.ot
  if generation == 3 then
    out.nickname = rec.nickname or to.names[rec.species]
    out.personality, out.otSecretId, out.nature = rec.personality, rec.otSecretId or 0, rec.personality % 25
    out.abilityNum, out.ivs, out.evs = rec.abilityNum, rec.ivs, rec.evs
    out.exp, out.friendship, out.heldItem, out.item = rec.exp, rec.friendship, rec.item or 0, (rec.item or 0) ~= 0 and rec.item or nil
    out.pp, out.ppBonusesPacked = {}, 0
    for i, move in ipairs(rec.moves) do
      out.moves[i], out.pp[i] = move.id, move.pp
      out.ppBonusesPacked = out.ppBonusesPacked + (move.ppUps or 0) * 4 ^ (i - 1)
    end
    out.language, out.otGender = rec.language or 2, rec.otGender or 0
    out.metLocation, out.metLevel, out.metGame, out.pokeball = rec.metLocation, rec.level, MET_GAME[version], rec.pokeball or 4
    out.markings = remark(entry.mon.markings)
    out.modernFatefulEncounter = rec.modernFatefulEncounter == true or rec.species == 151
    for _, key in ipairs(CONTEST) do
      if (entry.mon[key] or 0) > 0 then out.contest = out.contest or {}; out.contest[key] = entry.mon[key] end
    end
    return out
  end
  out.dvs, out.statExp = rec.dvs, rec.statExp
  for i, move in ipairs(rec.moves) do
    local base = to.moves[move.id].pp
    local ups = move.ppUps or 0
    out.moves[i] = { id = move.id, pp = move.pp, ppUps = ups, maxPp = base + ups * math.min(7, math.floor(base / 5)) }
    out.moves[i].pp = math.min(move.pp or base, out.moves[i].maxPp)
  end
  if generation == 1 then
    out.exp, out.catchRate = rec.exp, rec.catchRate or to.pokemon[rec.species].catchRate
    return out
  end
  out.experience, out.item, out.happiness = rec.experience, rec.item, rec.happiness
  out.caughtTime, out.caughtLocation, out.caughtLevel = 0, 0, math.min(63, entry.mon.metLevel or rec.level)
  out.caughtByGender = entry.mon.otGender == 1 and "girl" or "boy"
  return out
end

local function finish(version, out, to)
  local generation = GameVersion.generation(version)
  if DS.is(generation) then
    local native, why, detail = DS.unpack(version, out)
    if not native then return nil, why .. (detail and " (" .. tostring(detail) .. ")" or "") end
    out.hp, out.maxHp = nil, nil
    return out
  end
  if generation == 2 then
    local Mon, def = require("src.battle.gen2.Mon"), to.pokemon[out.species]
    out.gender, out.shiny = Mon.vanillaGender(def, out.dvs), Mon.vanillaShiny(out.dvs)
    if to.national.toNational and out.species == "UNOWN" then
      out.unownLetter = require("src.core.gen2.Unown").letterFromDVs(out.dvs)
    end
  end
  local display = Catalog.describe(version, out)
  out.stats = generation < 3 and Store.copy(display.stats) or nil
  out.maxHp, out.hp = display.hp, display.hp
  if generation == 3 then
    for _, key in ipairs({ "attack", "defense", "speed", "spAtk", "spDef" }) do out[key] = display[key] end
  end
  return out
end

function DSMigration.convert(entry, version, opts)
  local from, to = Catalog.get(entry.version), Catalog.get(version)
  if not from.ready or not to.ready then return nil, REASONS.missing_import end
  if entry.mon.isBadEgg then return nil, "A Bad Egg cannot be migrated." end
  if entry.mon.mail ~= nil and entry.mon.mail ~= 255 then return nil, REASONS.mail end
  if entry.mon.species == PICHU and (entry.mon.form or 0) > 0 and entry.generation == 4 then
    return nil, "The destination cannot represent a Spiky-eared Pichu."
  end
  local Datasets = require("src.online.xgen.Datasets")
  local source, target = Datasets.get(entry.version), Datasets.get(version)
  if not source or not target then return nil, REASONS.missing_import end
  local ok, report = pcall(require("src.online.xgen.TradeConvert").convert, {
    source = { data = source, version = entry.version }, target = { data = target, version = version },
    mon = neutral(entry), adjustments = { anyKnown = true, replace = opts and opts.moves } })
  if not ok then return nil, "This Pokémon's data could not be converted." end
  local missing, reason = {}, nil
  for _, block in ipairs(report.blocks) do
    if block.code == "move_missing" then
      local id = block.detail.move
      missing[#missing + 1] = tostring(name(from.moves[id] or source.moves[id], id))
    else reason = reason or REASONS[block.code] or "The destination cannot represent this Pokémon." end
  end
  if reason then return nil, reason end
  if #missing > 0 then
    return nil, "The destination cannot represent move " .. missing[1] .. ".", { moveBlock = true, missing = missing,
      species = tostring(to.names and to.names[entry.display.national] or entry.display.species):upper() }
  end
  if not report.ok then return nil, "The destination cannot represent this Pokémon." end
  local generation = GameVersion.generation(version)
  local out = DS.is(generation) and Store.copy(report.result) or older(entry, version, report.result, to)
  out.mood = nil
  local home = comeHome(entry, version, out, target)
  local moved = not home and transferred(entry, version, out)
  local why
  out, why = finish(version, out, to)
  if not out then return nil, why end
  local lines = { "Original native record will be archived. Restore replaces this converted record; it does not create a duplicate." }
  lines.facts = {}
  local function fact(label, value, tone) lines.facts[#lines.facts + 1] = { label = label, value = tostring(value), tone = tone } end
  local was, now = entry.display, Catalog.describe(version, out)
  local function compare(label, key)
    if now[key] ~= nil and now[key] ~= "" then
      fact(label, now[key], (home or tostring(was[key]):upper() == tostring(now[key]):upper()) and "kept" or "new")
    end
  end
  compare("Nature", "nature")
  compare("Ability", "ability")
  compare("Ball", "ball")
  if generation > 1 then fact("Shiny", now.shiny and "Yes" or "No", "kept") end
  fact("Level", now.level, "kept")
  compare("Held item", "item")
  if opts and opts.moves then fact("Moves", now.moves, "new") end
  fact("HP", "Restored to full", "new")
  if generation < 3 then
    local dvs = out.dvs
    lines.dvs = { hp = dvs.hp or require("src.battle.gen2.Mon").hpDV(dvs), atk = dvs.attack, def = dvs.defense, spe = dvs.speed,
      spc = dvs.special }
    fact("Archived", "Nature, ability, ball, ribbons", "lost")
  else
    lines.ivs = {}
    for i, key in ipairs(STATS) do lines.ivs[key] = out.ivs[key] or out.ivs[i] end
  end
  if home then lines[#lines + 1] = "Values and origin restored from the original Gen " .. generation .. " record."
  elseif moved then lines[#lines + 1] = "Moved the way the games do, through " .. (generation == 4 and "Pal Park." or "the Poké Transfer Lab.")
  else lines[#lines + 1] = "The met place becomes a trade, since Gen " .. generation .. " has no way to say where it was caught." end
  if generation == 5 and entry.generation < 5 then
    lines[#lines + 1] = "Contest stats remain only in the archive."
  end
  lines[#lines + 1] = "Everything the destination cannot hold stays in the archive and returns with Restore."
  return out, lines
end

return DSMigration
