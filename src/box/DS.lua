local GameVersion = require("src.core.GameVersion")
local DSSave = require("src.save_convert.ds.DSSave")
local Adapter = require("src.online.union.DSTradeAdapter")
local TypeList = require("src.core.game4.TypeList")

local DS = {}
local games = {}
local modded
local STATS = { "hp", "attack", "defense", "speed", "spAtk", "spDef" }
local GENES = { "hp", "atk", "def", "spe", "spa", "spd" }
local CONTEST = { "cool", "beauty", "cute", "smart", "tough", "sheen" }
local HEARTGOLD_BOXES, BLACK_BOXES, SLOTS = 18, 24, 30
local NEW_BARK_TOWN = 126
local DREAM_BALL, DREAM_BALL_ITEM = 25, 576
local POKE_TRANSFER, UNKNOWN_REGION = 0x7531, 0x7539

local function copy(value) return require("src.box.Store").copy(value) end

function DS.is(generation) return generation ~= nil and generation > 3 end

function DS.reset() games = {} end

-- The save editor opens a cartridge with the player's mods on it, as the game does.
-- Returns their loader, or nil when none runs on this game.
function DS.startMods(version)
  DS.stopMods()
  games[version] = nil
  local game = DS.game(version)
  if not game then return nil end
  local host = { version = version, cart = game.cart, battle = game.battle, field = game.field,
    text = game.data and game.data.text, editor = true }
  require("src.mods.DSHost").start(host, version)
  if not host.mods then return nil end
  modded = { host = host, cart = DSSave.setCart(game.cart) }
  return host.mods
end

function DS.stopMods()
  if not modded then return end
  require("src.mods.DSHost").close(modded.host)
  TypeList.reset()
  require("src.core.game4.Species").reset()
  require("src.core.game4.ItemList").reset()
  DSSave.setCart(modded.cart)
  require("src.core.game5.Species").reset()
  modded = nil
  DS.reset()
end

function DS.lastSpecies(version) return GameVersion.generation(version) == 4 and 493 or 649 end

local function build(version)
  local cart = DSSave.open(version)
  if not cart then return nil end
  local game = { version = version, generation = GameVersion.generation(version), cart = cart }
  if game.generation == 5 then
    local world = require("src.save_convert.ds.BlackSave").games(cart)
    game.battle, game.data, game.field = world.battle, world.data, world.field
  end
  return game
end

function DS.game(version)
  if games[version] == nil then
    local ok, game = pcall(build, version)
    games[version] = ok and game or false
  end
  return games[version] or nil
end

local function adapter(game, save)
  return setmetatable({ gen = game.generation, version = game.version,
    game = { cart = game.cart, battle = game.battle, player = save } }, { __index = Adapter })
end

local function item(mon) return mon.item ~= 0 and mon.item or nil end

function DS.isMail(generation, id)
  return id ~= nil and require(generation == 4 and "src.core.game4.Mail" or "src.core.game5.Mail").is(id)
end

local function rest(game, mon)
  if game.generation == 4 then
    require("src.core.game4.boxes.Storage").rest({ cart = game.cart }, mon)
    return mon
  end
  require("src.core.game5.Progression").land(game.data, mon)
  mon.status, mon.sleepTurns = nil, nil
  for _, move in ipairs(mon.moves) do move.pp = game.data:pp(move) end
  mon.maxHp = game.data:stat(mon, 1)
  mon.hp = mon.egg and 0 or mon.maxHp
  return mon
end

function DS.pack(version, save, mon)
  local game = DS.game(version)
  if not game then return nil, "Import this game's ROM first." end
  if mon.mail ~= nil or DS.isMail(game.generation, item(mon)) then return nil, "Remove held mail before depositing." end
  local own = copy(mon)
  if own.isStarter and not own.metLocation then own.metLocation, own.metLevel = NEW_BARK_TOWN, own.metLevel or 5 end
  local rec = adapter(game, save):pack(rest(game, own))
  if game.generation == 4 and rec.metGame == nil then
    rec.metGame = require("src.import.gen4.Cart").gameVersionId(game.cart)
  end
  return rec
end

function DS.unpack(version, rec)
  local game = DS.game(version)
  if not game then return nil, "Import that game's ROM before withdrawing." end
  local mon = copy(rec)
  if game.generation == 4 and mon.metGame == require("src.import.gen4.Cart").gameVersionId(game.cart) then
    mon.metGame = nil
  end
  local ok, why = pcall(rest, game, mon)
  if not ok then return nil, "This Pokémon's data is damaged.", why end
  local native, _, detail = adapter(game):native(mon)
  if not native then return nil, "This Pokémon's data is damaged.", detail and (detail.error or detail.field) end
  return native
end

function DS.identity(generation, rec) return generation .. "|" .. Adapter.identity(generation, rec) end

function DS.open(version, save, purpose)
  purpose = purpose or "using Box"
  local game = DS.game(version)
  if not game then return nil, "Import this game's ROM first." end
  local pending = require("src.online.union.TradeTxn").readJournal(version)
  if #pending > 0 then return nil, "Open this game and finish its pending online trade before " .. purpose .. "." end
  local p, why = DSSave.ready(game.cart, save, version)
  if not p then return nil, "This save could not be opened: " .. tostring(why) .. "." end
  if game.generation == 4 then
    if p.contest and p.contest.held then return nil, "Finish the Bug-Catching Contest before " .. purpose .. "." end
    local ok = pcall(require("src.core.game4.battle.Roster").boxSlots, p)
    if not ok then return nil, "This save's PC could not be read." end
  end
  return p
end

function DS.check(version, save)
  local game = DS.game(version)
  if not game then return nil, "Import this game's ROM first." end
  local ok, why = DSSave.check(game.cart, save, version)
  if ok then return true end
  return nil, "The game would not accept that save: " .. tostring(why) .. "."
end

function DS.layout(generation, save)
  if generation == 4 then return HEARTGOLD_BOXES, SLOTS end
  return save and save.boxCount or BLACK_BOXES, SLOTS
end

function DS.boxes(save, generation)
  if generation == 5 then return save.boxes or {} end
  local out = {}
  for box = 1, HEARTGOLD_BOXES do out[box] = {} end
  for _, mon in ipairs(save.box or {}) do
    local cell = mon.pcSlot
    if cell then out[math.ceil(cell / SLOTS)][(cell - 1) % SLOTS + 1] = mon end
  end
  return out
end

function DS.boxName(save, box) return save.boxNames and save.boxNames[tostring(box)] or "BOX " .. box end

local function busy(save, generation)
  if generation == 4 then return save.frontier and next(save.frontier.challenge or {}) ~= nil end
  local activities = save.services and save.services.activities or {}
  return activities.run ~= nil or activities.wifi and activities.wifi.run ~= nil
end

function DS.kept(save, generation)
  if generation == 5 then return (require("src.core.game5.Storage").kept(save)) end
  for _, mon in ipairs(save.party) do if not mon.egg and (mon.hp or 0) > 0 then return nil end end
  return "Keep at least one Pokémon able to battle in the party."
end

function DS.sync(save, generation)
  if generation == 4 then require("src.core.game4.battle.Roster").sync(save) end
  return save
end

local function forget(list, mon)
  for i, other in ipairs(list) do if other == mon then return table.remove(list, i) end end
end

function DS.take(save, generation, refs)
  local boxes, picked, seen = DS.boxes(save, generation), {}, {}
  for i, ref in ipairs(refs) do
    local mon = ref.where == "party" and save.party[ref.index] or ref.where ~= "party" and (boxes[ref.box] or {})[ref.index]
    if not mon or seen[mon] then return nil, "A selected Pokémon is missing." end
    if ref.where == "party" then
      if DS.isMail(generation, item(mon)) then return nil, "Remove held mail before depositing." end
      if mon.capsule then return nil, "Take the Ball Capsule off before depositing." end
      if busy(save, generation) then return nil, "Finish this save's battle challenge before changing its party." end
    end
    seen[mon], picked[i] = true, mon
  end
  for i, ref in ipairs(refs) do
    local mon = picked[i]
    if ref.where == "party" then forget(save.party, mon)
    elseif generation == 4 then forget(save.box, mon); mon.pcSlot = nil
    else boxes[ref.box][ref.index] = nil end
  end
  return picked
end

function DS.put(save, generation, box, first, mons)
  local boxes = DS.boxes(save, generation)
  local row = boxes[box] or {}
  if generation == 5 then
    save.boxes = save.boxes or {}
    save.boxes[box] = row
  end
  for _, mon in ipairs(mons) do
    local free
    for step = 0, SLOTS - 1 do
      local slot = (first - 1 + step) % SLOTS + 1
      if not row[slot] then free = slot break end
    end
    if not free then return nil, "That PC box does not have enough room." end
    row[free] = mon
    if generation == 4 then
      mon.pcSlot = (box - 1) * SLOTS + free
      save.box = save.box or {}
      save.box[#save.box + 1] = mon
    end
  end
  return true
end

function DS.arrange(save, generation, rows, wanted)
  local kept, boxes = {}, DS.boxes(save, generation)
  for b, row in pairs(boxes) do
    if wanted(b) and rows[b] then
      row = {}
      for slot, placed in pairs(rows[b]) do row[slot] = copy(placed.entry.mon) end
      if generation == 5 then save.boxes[b] = row end
    end
    for slot, mon in pairs(row) do
      if generation == 4 then mon.pcSlot = (b - 1) * SLOTS + slot end
      kept[#kept + 1] = mon
    end
  end
  if generation == 5 then
    for b, placed in pairs(rows) do
      if wanted(b) and not boxes[b] and next(placed) then
        save.boxes[b] = {}
        for slot, row in pairs(placed) do save.boxes[b][slot] = copy(row.entry.mon) end
      end
    end
    return
  end
  table.sort(kept, function(a, b) return a.pcSlot < b.pcSlot end)
  save.box = kept
end

function DS.join(save, generation, mons)
  if #save.party + #mons > 6 then return nil, "The party is full." end
  if #mons > 0 and busy(save, generation) then return nil, "Finish this save's battle challenge before changing its party." end
  for _, mon in ipairs(mons) do
    mon.pcSlot = nil
    save.party[#save.party + 1] = mon
  end
  return true
end

function DS.rest(version, mon) return rest(DS.game(version), mon) end

function DS.register(save, generation, mon)
  if mon.egg then return end
  if generation == 5 then require("src.core.game5.Party").register(save, mon)
  else require("src.core.game4.Evolution").register(save, mon.species, mon) end
end

local function bag(generation)
  return require(generation == 4 and "src.core.game4.Inventory" or "src.core.game5.Inventory")
end

function DS.itemCount(save, generation, id) return tonumber(bag(generation).count(save, id)) or 0 end
function DS.addItem(save, generation, id, count) return bag(generation).add(save, id, count) end
function DS.removeItem(save, generation, id, count) return bag(generation).remove(save, id, count) end

function DS.holdable(version, id)
  local game = DS.game(version)
  if game.generation == 4 then return bag(4).holdable(game.cart, id) end
  local info = bag(5).info(game.cart, id)
  return info ~= nil and info.pocket ~= 4 and not info.machine
end

function DS.heldChanged(version, mon) require("src.core.game4.Forms").held(DS.game(version).cart, mon) end

function DS.hasStarter(save)
  for _, list in ipairs({ save.party or {}, save.box or {}, save.daycare and save.daycare.mons or {} }) do
    for _, mon in ipairs(list) do if mon.isStarter then return true end end
  end
  return false
end

local function heartgoldText(game, bank, id)
  return require("src.core.game4.battle.Data").message(game.cart, bank, id)
end

function DS.species(generation) return require("src.core.game" .. generation .. ".Species") end

function DS.catalog(version)
  local game = DS.game(version)
  local data = { generation = GameVersion.generation(version), ready = game ~= nil, names = {}, moves = {}, items = {},
    national = { toNational = {}, toSpecies = {} } }
  if not game then return data end
  local heartgold = data.generation == 4
  local Gear = heartgold and require("src.core.game4.Inventory") or require("src.core.game5.Inventory")
  for id = 1, heartgold and 493 or 649 do
    data.names[id] = heartgold and heartgoldText(game, 237, id) or DS.plain(game.data.text:get(70, id))
    data.national.toNational[id], data.national.toSpecies[id] = id, id
  end
  data.lastSpecies, data.added = #data.names, {}
  local Species = DS.species(data.generation)
  for _, id in ipairs(Species.list(game.cart)) do
    data.added[#data.added + 1] = id
    data.names[id] = heartgold and heartgoldText(game, 237, id) or DS.plain(game.data.text:get(70, id))
    data.national.toNational[id] = heartgold and Species.national(game.cart, id) or Species.national(id)
  end
  local function move(id)
    data.moves[id] = heartgold and { name = heartgoldText(game, 750, id), pp = game.cart:member("a/0/1/1", id):byte(7) }
      or { name = game.data:move(id).name, pp = game.data:move(id).pp }
  end
  for id = 1, heartgold and 467 or 559 do move(id) end
  data.lastMove, data.addedMoves = #data.moves, heartgold and require("src.core.game4.MoveList").list() or {}
  for _, id in ipairs(data.addedMoves) do move(id) end
  local function item(id)
    local pocket
    if heartgold then
      pocket = Gear.pocket(id)
      if pocket == 8 or id >= 420 and id <= 427 then pocket = "KEY" end
    else
      local info = Gear.info(game.cart, id)
      pocket = info.pocket == 4 and "KEY" or info.machine and (id >= 420 and id <= 425 and "KEY" or "MACHINE") or info.pocket
    end
    local name = pocket and (heartgold and heartgoldText(game, 222, id) or DS.plain(game.data.text:get(54, id)))
    if name and name ~= "" and not name:match("^[%?%-]+$") then data.items[id] = { name = name, pocket = pocket } end
  end
  for id = 1, heartgold and 536 or 626 do item(id) end
  for _, id in ipairs(heartgold and require("src.core.game4.ItemList").list() or {}) do item(id) end
  return data
end

local male, female
function DS.plain(text)
  if not male then
    local Text = require("src.core.game5.Text")
    male, female = Text.character(0x246d), Text.character(0x246e)
  end
  return (text:gsub(male, "♂"):gsub(female, "♀"))
end

function DS.place(version, id, origin)
  local game = DS.game(version)
  if not game or not id then return nil end
  if game.generation == 5 then
    local View = require("src.core.game5.menu.SummaryView")
    if id == POKE_TRANSFER then id = (View.origins[origin] or { UNKNOWN_REGION })[1] end
    return View.place({ text = game.data.text }, id)
  end
  if id == 0 then return heartgoldText(game, 281, 12) end
  return heartgoldText(game, id < 2000 and 279 or id < 3000 and 281 or 280, id < 2000 and id or id % 1000)
end

local function named(list, fallback)
  local out = {}
  for i, key in ipairs(GENES) do out[key] = list and list[i] or fallback end
  return out
end

local function heartgoldFacts(game, rec, d)
  local mon = require("src.core.game4.battle.Roster").mon(game.cart, copy(rec))
  local Identity = require("src.core.game4.Identity")
  local data = require("src.core.game4.Forms").personal(game.cart, mon)
  d.types = { data:byte(7), data:byte(8) }
  d.stats = { hp = mon.maxHp, attack = mon.attack, defense = mon.defense, speed = mon.speed,
    spAtk = mon.specialAttack, spDef = mon.specialDefense }
  d.natureId, d.abilityId = Identity.nature(rec), mon.ability
  d.ability = heartgoldText(game, 720, mon.ability)
  d.gender = mon.gender
  d.shiny = require("src.core.game4.battle.Shiny").of({}, rec) == true
  d.friendship = rec.egg and rec.eggCycles or mon.friendship
  d.experience = mon.experience
  for i, id in ipairs(rec.moves) do
    local key = tostring(id)
    d.moveDetails[i] = { id = id, pp = rec.pp and rec.pp[key] or mon.pp and mon.pp[key], ppUps = rec.ppUps and rec.ppUps[key] or 0 }
  end
  for _, key in ipairs(CONTEST) do
    if (rec[key] or 0) > 0 then d.contest = d.contest or {}; d.contest[key] = rec[key] end
  end
end

local function blackFacts(game, rec, d)
  local species = game.data:personal(rec.id, rec.form)
  d.types, d.stats = { species.kind, species.secondary }, {}
  for i, key in ipairs(STATS) do d.stats[key] = game.data:stat(rec, i) end
  d.natureId, d.abilityId = rec.nature or 0, require("src.core.game5.battle.Gear").ability({ data = game.data }, rec)
  d.ability = game.data.text:get(182, d.abilityId)
  d.gender = species.genderRatio == 255 and 2 or rec.gender or 2
  d.shiny = rec.shiny == true
  d.friendship, d.experience = rec.friendship or species.friendship, rec.exp
  for i, move in ipairs(rec.moves) do d.moveDetails[i] = { id = move.id, pp = move.pp, ppUps = move.ppUps or 0 } end
end

function DS.ribbons(version, mon)
  local game, out = DS.game(version), {}
  if not game then return out end
  if game.generation == 5 then
    for _, row in ipairs(require("src.core.game5.Ribbons").held(mon)) do
      out[#out + 1] = DS.plain(game.data.text:get(170, row.index)):gsub("\n", " ")
    end
    return out
  end
  local Ribbons = require("src.core.game4.summary.Ribbons")
  for _, number in ipairs(Ribbons.of(mon)) do
    out[#out + 1] = heartgoldText(game, Ribbons.bank, number) or tostring(number)
  end
  return out
end

local SEX = { [0] = "Male", "Female", "Genderless" }

function DS.describe(data, version, rec)
  local game = DS.game(version)
  local id = rec.species or rec.id
  local d = { species = data.names[id] or "Unknown", national = id, form = rec.form or 0, level = rec.level or 0,
    egg = rec.egg == true, shiny = false, moveDetails = {}, moves = "", types = "", item = "", stats = {} }
  d.name = d.egg and "Egg" or rec.nickname or d.species
  d.trainer, d.trainerId, d.secretId = rec.ot or rec.otName, rec.otId and rec.otId % 65536, rec.otSecret or 0
  d.metLevel, d.metGame, d.metLocation = rec.metLevel, rec.metGame or rec.origin, rec.metLocation
  d.markings, d.fateful, d.ribbons = rec.markings or 0, rec.fateful == true, rec.ribbons
  d.pokerus = rec.pokerus == true and 16 or rec.pokerus or 0
  d.ivs, d.evs = named(rec.ivs, rec.iv), named(rec.evs, 0)
  if not game then return d end
  local held = item(rec)
  d.item = held and data.items[held] and data.items[held].name or held and tostring(held) or ""
  local ball = rec.ball or 4
  if game.generation == 5 and ball > 16 then ball = ball == DREAM_BALL and DREAM_BALL_ITEM or ball + 475 end
  d.ball = data.items[ball] and data.items[ball].name
  d.location = rec.metLocation and DS.place(version, rec.metLocation, rec.origin) or nil
  local facts = game.generation == 4 and heartgoldFacts or blackFacts
  d.damaged = not pcall(facts, game, rec, d) or nil
  local names, types, seen = {}, {}, {}
  for _, move in ipairs(d.moveDetails) do
    local def = data.moves[move.id] or {}
    move.name = def.name or tostring(move.id)
    move.maxPP = def.pp and def.pp + math.floor(def.pp * move.ppUps / 5)
    move.pp = move.pp or move.maxPP
    names[#names + 1] = move.name
  end
  for _, kind in ipairs(type(d.types) == "table" and d.types or {}) do
    local name = require("src.online.xgen.Identity").canonType(kind, game.generation)
      or game.generation == 4 and TypeList.added(kind) and TypeList.names[kind]
    if name and not seen[name] then types[#types + 1], seen[name] = name, true end
  end
  d.moves, d.types = table.concat(names, ", "), table.concat(types, " / ")
  d.nature, d.gender = require("src.box.Metadata").NATURES[(d.natureId or 0) + 1], SEX[d.gender]
  for _, key in ipairs(STATS) do d[key] = d.stats[key] end
  return d
end

return DS
