local bit = require("bit")
local DS = require("src.box.DS")
local Copy = require("src.mods.Merge").deepCopy
local History = require("History")
local Ops = require("Ops")

local D = {}
local floor, max, min = math.floor, math.max, math.min
local bxor = bit.bxor
local SLOTS = 30
local BLACK_APPLIANCES = { 315, 56, 59, 403, 437 }
local HELD_FORMS = { [487] = true, [493] = true, [649] = true }
local FIXED_FORMS = { [172] = true, [351] = true, [421] = true, [555] = true, [648] = true }
local SHAYMIN, ROTOM, SHEDINJA, UNOWN = 492, 479, 292, 201
local CONTAGIOUS, CURED = 0x12, 0x10
local POKE_BALL = 4

D.CONTEST = { { "cool", "Cool" }, { "beauty", "Beauty" }, { "cute", "Cute" }, { "smart", "Smart" },
  { "tough", "Tough" }, { "sheen", "Sheen" } }
D.MARKS = { { 1, "Circle" }, { 2, "Triangle" }, { 4, "Square" }, { 8, "Heart" }, { 16, "Star" }, { 32, "Diamond" } }
D.STATS = { "HP", "Attack", "Defense", "Speed", "Sp. Atk", "Sp. Def" }

local function whole(value, lo, hi)
  return type(value) == "number" and value % 1 == 0 and value >= lo and value <= hi
end

local function game(S) return DS.game(S.version) end
local function gen4(S) return game(S).generation == 4 end
local function speciesOf(S) return DS.species(game(S).generation) end
D.gen4, D.game = gen4, game

local function idOf(mon) return mon.species or mon.id end
D.idOf = idOf

local function swap(target, source)
  for key in pairs(target) do target[key] = nil end
  for key, value in pairs(source) do target[key] = value end
end

local function owner(save, mon)
  if mon.otId == nil then return (save.trainerId or 0) % 65536 + (save.secretId or 0) * 65536 end
  if mon.otId > 65535 then return mon.otId end
  return mon.otId + (mon.otSecret or 0) * 65536
end

local function choices(S)
  local g, data = game(S), S.catalog
  local out = { species = {}, moves = {}, held = { { 0, "Nothing" } }, bag = {}, balls = {} }
  for id = 1, data.lastSpecies do out.species[id] = { id, ("%03d %s"):format(id, data.names[id]) } end
  for _, id in ipairs(data.added) do
    out.species[#out.species + 1] = { id, ("%03d %s"):format(data.national.toNational[id], data.names[id]) }
  end
  out.dex = {}
  local Species = DS.species(g.generation)
  for _, row in ipairs(out.species) do if Species.page(row[1]) == row[1] then out.dex[#out.dex + 1] = row end end
  for id = 1, data.lastMove do out.moves[id] = { id, data.moves[id].name } end
  for _, id in ipairs(data.addedMoves) do out.moves[#out.moves + 1] = { id, data.moves[id].name } end
  for id, item in pairs(data.items) do
    out.bag[#out.bag + 1] = { id, item.name }
    if DS.holdable(S.version, id) and not DS.isMail(g.generation, id) then out.held[#out.held + 1] = { id, item.name } end
  end
  local function byName(a, b) return a[2] < b[2] end
  table.sort(out.moves, byName)
  table.sort(out.bag, byName)
  table.sort(out.held, function(a, b) return a[1] ~= 0 and (b[1] ~= 0 and a[2] < b[2]) or a[1] == 0 and b[1] ~= 0 end)
  for id = 1, 16 do out.balls[id] = { id, data.items[id] and data.items[id].name or tostring(id) } end
  if g.generation == 4 then
    for id = 492, 499 do out.balls[#out.balls + 1] = { id, data.items[id] and data.items[id].name or tostring(id) } end
  end
  return out
end

function D.load(S, path, raw, why, verb)
  S.path, S.dirty = path, false
  S.undoStack, S.redoStack = {}, {}
  S.historyToken, S.historySavedToken = 0, 0
  S.revision = (S.revision or 0) + 1
  S.navPopup, S.editPopup, S.valueEdit, S._slider, S._listState = nil, nil, nil, nil, nil
  S.drafts, S.dsMove, S.dsCheck, S.mobileInspector = {}, nil, nil, nil
  S._quitArmed, S._openArmed = false, false
  Ops.disarm(S)
  local save
  if raw and raw.version ~= S.version then
    why = "it belongs to another game"
  elseif raw then
    -- Continue does the same, so a mod that is off or back on is no surprise.
    if game(S) then require("src.core.game" .. game(S).generation .. ".Profile").reclaim(raw) end
    save, why = DS.open(S.version, raw, "editing")
  end
  S.save, S.loadError, S.allowSave = save or {}, save == nil, save ~= nil
  S.dsError = not save and ("Save disabled: " .. tostring(why or "the file could not be read")) or nil
  S.status = S.dsError or (verb or "Loaded") .. " " .. path
  if save then
    S.catalog = S.catalog or DS.catalog(S.version)
    S.choices = S.choices or choices(S)
    S.sel = save.party[1] and { where = "party", index = 1 } or nil
    S.selectedBox = 1
  end
  local kind = save and "ok" or "error"
  if save then
    local waiting = save.orphaned and save.orphaned.mons and #save.orphaned.mons or 0
    if waiting > 0 then S.status, kind = S.status .. ",  " .. waiting .. " Pokémon wait for their mod", "warn" end
    local ok, bad = D.check(S)
    if not ok then S.status, kind = bad, "warn" end
  end
  require("src.ui.kit.Toast").show(S, S.status, kind, { sticky = kind == "error" })
  return save ~= nil
end

function D.check(S)
  if not S.dsCheck or S.dsCheck.revision ~= S.revision then
    local ok, why = DS.check(S.version, Copy(S.save))
    S.dsCheck = { revision = S.revision, ok = ok == true, why = why }
  end
  return S.dsCheck.ok, S.dsCheck.why
end

function D.write(S)
  if not S.allowSave then return Ops.say(S, S.dsError or "Save disabled") end
  if not S.dirty then return Ops.say(S, "Nothing has changed", "info") end
  local ok, why = D.check(S)
  if not ok then return Ops.say(S, why) end
  ok, why = require("SaveIO").save(S.path, S.save)
  if not ok then return Ops.say(S, "Save failed: " .. tostring(why)) end
  S.dirty, S.historySavedToken, S._quitArmed = false, S.historyToken or 0, false
  Ops.disarm(S)
  Ops.say(S, "Saved " .. S.path, "ok")
  return true
end

function D.change(S, message, fn)
  if not S.allowSave then return Ops.say(S, S.dsError or "Save disabled") end
  local generation = game(S).generation
  local before = History.capture(S)
  local stuck = DS.kept(S.save, generation)
  local ran, ok, why = pcall(fn, S.save)
  if ran and ok and not stuck then
    local kept = DS.kept(S.save, generation)
    if kept then ok, why = nil, kept end
  end
  if not ran or not ok then
    S.save = before.save
    S.revision = (S.revision or 0) + 1
    return Ops.say(S, ran and why or "That edit does not work here: " .. tostring(ok):gsub("^.-:%d+: ", ""))
  end
  DS.sync(S.save, generation)
  History.record(S, before)
  return Ops.mark(S, type(ok) == "string" and ok or message)
end

function D.at(S, ref)
  if not ref then return nil end
  if ref.where == "party" then return S.save.party[ref.index] end
  local row = DS.boxes(S.save, game(S).generation)[ref.box]
  return row and row[ref.index]
end

function D.mon(S) return S.dsError == nil and D.at(S, S.sel) or nil end

function D.select(S, ref)
  S.sel, S.drafts, S.valueEdit = ref, {}, nil
  S.inspectorScroll = 0
  S.mobileInspector = D.at(S, ref) ~= nil
end

function D.view(S, mon)
  local view = {}
  for key, value in pairs(mon) do view[key] = value end
  if view.otId == nil then
    local save = S.save
    view.otId, view.otSecret = save.trainerId, save.secretId or 0
    if gen4(S) then view.ot = save.name else view.otName = save.name end
  end
  return view
end

local function cached(S, name, mon, make)
  local store = S[name]
  if not store or store.revision ~= S.revision then
    store = { revision = S.revision, rows = {} }
    S[name] = store
  end
  if store.rows[mon] == nil then store.rows[mon] = make() end
  return store.rows[mon]
end

function D.facts(S, mon)
  return cached(S, "_dsFacts", mon, function() return DS.describe(S.catalog, S.version, D.view(S, mon)) end)
end

function D.picture(S, mon)
  return cached(S, "_dsArt", mon, function() return require("src.box.DSPictures").of(game(S), D.view(S, mon)) end)
end

local Four, Five = {}, {}
local function rules(S) return gen4(S) and Four or Five end

function D.edit(S, message, fn)
  local mon = D.mon(S)
  if not mon then return Ops.say(S, "Select a Pokémon first", "info") end
  local set = rules(S)
  return D.change(S, message, function(save)
    local c, g = Copy(mon), game(S)
    local ok, why = fn(c, set, g, save)
    if ok == false then return nil, why end
    set.settle(g, c)
    if S.sel.where == "box" then set.full(g, c) end
    local valid, bad = set.valid(g, c)
    if not valid then return nil, "The game would not accept that: " .. tostring(bad or "its values do not add up") .. "." end
    swap(mon, c)
    if not c.egg then DS.register(save, g.generation, mon) end
    return true
  end)
end

local function genderOf(ratio, pid)
  if ratio == 255 then return 2 end
  return (ratio == 254 or pid % 256 < ratio) and 1 or 0
end

local function sparkles(own, pid)
  return bxor(bxor(floor(own / 65536), own % 65536), bxor(floor(pid / 65536), pid % 65536)) < 8
end

local function reroll(own, ratio, fits, shiny)
  local mix = bxor(floor(own / 65536), own % 65536)
  for _ = 1, 200000 do
    local low = math.random(0, 65535)
    local high = shiny and bxor(mix, low, math.random(0, 7)) or math.random(0, 65535)
    local pid = high * 65536 + low
    if sparkles(own, pid) == shiny and fits(pid, genderOf(ratio, pid)) then return pid end
  end
end

function Four.ratio(g, c) return g.cart:member("a/0/0/2", c.species):byte(17) end

function Four.identity(g, save, c, want)
  local Identity = require("src.core.game4.Identity")
  local own, ratio = owner(save, c), Four.ratio(g, c)
  local nature = want.nature or Identity.nature(c)
  local gender = want.gender or genderOf(ratio, c.pid)
  local odd = want.slot and want.slot - 1 or c.pid % 2
  local shiny = sparkles(own, c.pid)
  if want.shiny ~= nil then shiny = want.shiny end
  local pid = reroll(own, ratio, function(pid, sex)
    return pid % 25 == nature and sex == gender and pid % 2 == odd
  end, shiny)
  if not pid then return false, "No personality number gives that combination." end
  c.pid, c.gender = pid, gender
  if c.nature ~= nil then c.nature = nature end
  if want.slot then c.ability = nil end
end

function Four.nature(g, save, c, value) return Four.identity(g, save, c, { nature = value }) end

function Four.abilities(g, c)
  local personal = require("src.core.game4.Forms").personal(g.cart, c)
  local first, second = personal:byte(23), personal:byte(24)
  local name = require("src.core.game4.battle.Data").message
  local out = { { 1, name(g.cart, 720, first) } }
  if second > 0 and second ~= first then out[2] = { 2, name(g.cart, 720, second) } end
  return out, out[2] and c.pid % 2 + 1 or 1
end

local function total(g, c, level)
  local mon = require("src.core.game4.battle.Rules").mon(g.cart, c.species, 5, {}, {})
  return mon.growth.u32(level * 4)
end

function Four.experience(g, c, level) return total(g, c, level) end
function Four.exp(g, c) return c.experience or total(g, c, c.level) end
function Four.setExp(c, value) c.experience = value end

function Four.settle(g, c)
  require("src.core.game4.Forms").held(g.cart, c)
  if c.metLevel and not c.egg and c.metLevel > c.level then c.metLevel = c.level end
  require("src.core.game4.battle.Roster").recount(g.cart, c)
end

function Four.full(g, c)
  if c.egg then return end
  c.hp, c.status, c.sleep = c.maxHp, nil, nil
  for _, id in ipairs(c.moves) do c.pp[tostring(id)] = Four.maxPP(g, c, id) end
end

function Four.valid(g, c) return require("src.core.game4.SaveCheck").record(g.cart, c) end

function Four.species(g, _, c, id)
  c.species, c.form, c.ability, c.gender = id, nil, nil, nil
  c.gender = genderOf(Four.ratio(g, c), c.pid)
  if c.experience then c.experience = total(g, c, c.level) end
end

function Four.forms(_, c) return require("src.core.game4.Forms").counts[c.species] or 1 end

function Four.form(g, _, c, form)
  local Forms = require("src.core.game4.Forms")
  if c.species == ROTOM then
    Forms.rotom(g.cart, c, form, #c.moves - 1)
  else
    Forms.set(g.cart, c, form)
  end
end

function Four.moveIds(c) return c.moves end

function Four.maxPP(g, c, id)
  local base = g.cart:member("a/0/1/1", id):byte(7)
  return base + floor(base * (c.ppUps and c.ppUps[tostring(id)] or 0) / 5)
end

function Four.move(g, c, slot, id)
  local old = c.moves[slot] and tostring(c.moves[slot])
  c.pp = c.pp or {}
  if old then
    c.pp[old] = nil
    if c.ppUps then c.ppUps[old] = nil end
  end
  if not id then table.remove(c.moves, slot) return end
  c.moves[slot] = id
  c.pp[tostring(id)] = Four.maxPP(g, c, id)
end

function Four.ups(g, c, slot, ups)
  local key = tostring(c.moves[slot])
  c.ppUps = c.ppUps or {}
  c.ppUps[key] = ups > 0 and ups or nil
  if not next(c.ppUps) then c.ppUps = nil end
  c.pp[key] = Four.maxPP(g, c, c.moves[slot])
end

function Four.pp(_, c, slot, value) c.pp[tostring(c.moves[slot])] = value end

function Four.learnset(g, c)
  local mon = require("src.core.game4.battle.Rules").mon(g.cart, c.species, c.level, {}, nil, nil, nil, c.form)
  c.moves, c.pp, c.ppUps = {}, {}, nil
  for i, move in ipairs(mon.moves) do Four.move(g, c, i, move.id) end
end

function Four.ivs(c)
  local out = {}
  for i = 1, 6 do out[i] = c.ivs and c.ivs[i] or c.iv or 15 end
  return out
end

function Four.setIvs(c, ivs) c.ivs = ivs end

function Four.shiny(g, save, c, on) return Four.identity(g, save, c, { shiny = on }) end

function Four.create(g, save, id, level)
  local Roster = require("src.core.game4.battle.Roster")
  local c = require("src.core.game4.Identity").new(g.cart, id, math.random)
  c.species, c.level, c.ball = id, level, POKE_BALL
  Roster.store(c, Roster.mon(g.cart, c))
  require("src.core.game4.summary.Memo").met(save, c)
  return c
end

function Five.ratio(g, c) return g.data:personal(c.id, c.form).genderRatio end

function Five.identity(g, save, c, want)
  local own, ratio = owner(save, c), Five.ratio(g, c)
  local mix = floor(own / 65536) + own
  local function matched(pid) return (mix + pid) % 2 == floor(pid / 2147483648) end
  local gender = want.gender or genderOf(ratio, c.pid)
  local half = want.slot and want.slot < 3 and want.slot - 1 or floor(c.pid / 65536) % 2
  local wild = matched(c.pid)
  local shiny = c.shiny == true
  if want.shiny ~= nil then shiny = want.shiny end
  local pid = reroll(own, ratio, function(pid, sex)
    return sex == gender and floor(pid / 65536) % 2 == half and (not wild or matched(pid))
  end, shiny)
  if not pid then return false, "No personality number gives that combination." end
  c.pid, c.gender = pid, gender < 2 and gender or nil
  require("src.core.game5.Identity").shine(save, c, own)
  if want.slot then
    c.abilitySlot, c.ability = want.slot, nil
    require("src.core.game5.Identity").formless(g.data, c)
  end
end

function Five.nature(_, _, c, value) c.nature = value end
function Five.shiny(g, save, c, on) return Five.identity(g, save, c, { shiny = on }) end

function Five.abilities(g, c)
  local list, out, seen = g.data:personal(c.id, c.form).abilities, {}, {}
  for slot = 1, 3 do
    local id = list[slot]
    if id and id ~= 0 and not seen[id] then
      seen[id] = slot
      out[#out + 1] = { slot, g.data.text:get(182, id) .. (slot == 3 and " (hidden)" or "") }
    end
  end
  local now = max(1, c.abilitySlot or 1)
  return out, seen[list[now]] or 1
end

function Five.experience(g, c, level) return g.data:personal(c.id, c.form).exp[level] end
function Five.exp(_, c) return c.exp end
function Five.setExp(c, value) c.exp = value end

function Five.settle(g, c)
  if c.metLevel and not c.egg and c.metLevel > c.level then c.metLevel = c.level end
  if c.egg then c.maxHp, c.hp = g.data:stat(c, 1), 0
  else require("src.core.game5.Progression").refresh(g.data, c) end
end

function Five.full(g, c)
  if c.egg then return end
  c.hp, c.status, c.sleepTurns = c.maxHp, nil, nil
  for _, move in ipairs(c.moves) do move.pp = g.data:pp(move) end
end

function Five.valid(g, c)
  return require("src.core.game5.Profile").member(c, g.battle)
end

function Five.species(g, _, c, id)
  local Identity = require("src.core.game5.Identity")
  c.id, c.form, c.ability = id, nil, nil
  local species = g.data:personal(id)
  c.abilitySlot = Identity.slot(species, c.pid, c.abilitySlot == 3)
  local gender = genderOf(species.genderRatio, c.pid)
  c.gender = gender < 2 and gender or nil
  c.exp = species.exp[c.level]
end

function Five.forms(g, c) return g.data:personal(c.id).forms or 1 end

function Five.form(g, _, c, form)
  if c.id == ROTOM then
    local wanted, at = BLACK_APPLIANCES[form], nil
    for i = #c.moves, 1, -1 do
      for _, id in ipairs(BLACK_APPLIANCES) do
        if c.moves[i] and c.moves[i].id == id then table.remove(c.moves, i) at = i end
      end
    end
    if wanted then
      at = at or min(4, #c.moves + 1)
      if at <= #c.moves and #c.moves < 4 then table.insert(c.moves, at, { id = wanted })
      else c.moves[at] = { id = wanted } end
      c.moves[at].pp = g.data:move(wanted).pp
    end
    if not c.moves[1] then c.moves[1] = { id = 84, pp = g.data:move(84).pp } end
  end
  require("src.core.game5.Progression").reform(g.data, nil, c, form)
end

function Five.moveIds(c)
  local out = {}
  for i, move in ipairs(c.moves) do out[i] = move.id end
  return out
end

function Five.maxPP(g, c, id)
  for _, move in ipairs(c.moves) do if move.id == id then return g.data:pp(move) end end
end

function Five.move(g, c, slot, id)
  if not id then table.remove(c.moves, slot) return end
  c.moves[slot] = { id = id, pp = g.data:move(id).pp }
end

function Five.ups(g, c, slot, ups)
  local move = c.moves[slot]
  move.ppUps = ups > 0 and ups or nil
  move.pp = g.data:pp(move)
end

function Five.pp(_, c, slot, value) c.moves[slot].pp = value end

function Five.learnset(g, c)
  c.moves = {}
  for _, row in ipairs(g.data:personal(c.id, c.form).learn) do
    if row.level > c.level then break end
    local known
    for _, move in ipairs(c.moves) do known = known or move.id == row.id end
    if not known then
      if #c.moves == 4 then table.remove(c.moves, 1) end
      Five.move(g, c, #c.moves + 1, row.id)
    end
  end
end

function Five.ivs(c)
  local out = {}
  for i = 1, 6 do out[i] = c.ivs and c.ivs[i] or c.iv end
  return out
end

function Five.setIvs(c, ivs) c.ivs, c.iv = ivs, ivs[1] end

function Five.create(g, save, id, level)
  local Identity = require("src.core.game5.Identity")
  local c = Identity.gift(g.battle, save, id, level)
  c.ball = POKE_BALL
  local date = require("src.core.game5.Clock").date(save)
  c.metOn, c.metLevel = { date.year % 100, date.month, date.day }, level
  local found, place = pcall(Identity.place, { field = g.field }, save)
  c.metLocation = found and place or 0
  return c
end

local function hatched(c)
  if c.egg then return false, "That can't be changed on an Egg." end
end

function D.setSpecies(S, id)
  return D.edit(S, "Species set to " .. S.catalog.names[id], function(c, set, g, save)
    if not S.catalog.names[id] then return false, "This game has no such Pokémon." end
    set.species(g, save, c, id)
  end)
end

function D.setLevel(S, level)
  return D.edit(S, "Level set to " .. level, function(c, set, g)
    if hatched(c) == false then return hatched(c) end
    if not whole(level, 1, 100) then return false, "Choose a level from 1 to 100." end
    c.level = level
    set.setExp(c, set.experience(g, c, level))
  end)
end

function D.setExp(S, value)
  return D.edit(S, "Experience changed", function(c, set, g)
    if hatched(c) == false then return hatched(c) end
    if not whole(value, 0, set.experience(g, c, 100)) then return false, "That is more than level 100 needs." end
    local level = 1
    while level < 100 and value >= set.experience(g, c, level + 1) do level = level + 1 end
    c.level = level
    set.setExp(c, max(value, set.experience(g, c, level)))
  end)
end

function D.setNature(S, value)
  return D.edit(S, "Nature changed", function(c, set, g, save) return set.nature(g, save, c, value) end)
end

function D.setAbility(S, slot)
  return D.edit(S, "Ability changed", function(c, set, g, save) return set.identity(g, save, c, { slot = slot }) end)
end

function D.setGender(S, gender)
  return D.edit(S, "Gender changed", function(c, set, g, save)
    local ratio = set.ratio(g, c)
    if ratio == 0 or ratio >= 254 then return false, "This species has only one gender." end
    return set.identity(g, save, c, { gender = gender })
  end)
end

function D.setShiny(S, on)
  return D.edit(S, on and "Now shiny" or "No longer shiny", function(c, set, g, save) return set.shiny(g, save, c, on) end)
end

function D.setForm(S, form)
  return D.edit(S, "Form changed", function(c, set, g, save)
    if not whole(form, 0, set.forms(g, c) - 1) then return false, "This Pokémon has no such form." end
    set.form(g, save, c, form)
  end)
end

function D.setIv(S, index, value)
  return D.edit(S, D.STATS[index] .. " IV set to " .. value, function(c, set)
    if not whole(value, 0, 31) then return false, "IVs go from 0 to 31." end
    local ivs = set.ivs(c)
    ivs[index] = value
    set.setIvs(c, ivs)
  end)
end

function D.maxIvs(S)
  return D.edit(S, "All IVs set to 31", function(c, set) set.setIvs(c, { 31, 31, 31, 31, 31, 31 }) end)
end

function D.evs(mon)
  local out, sum = {}, 0
  for i = 1, 6 do out[i] = mon.evs and mon.evs[i] or 0 sum = sum + out[i] end
  return out, sum
end

function D.setEv(S, index, value)
  return D.edit(S, D.STATS[index] .. " EV set to " .. value, function(c)
    if hatched(c) == false then return hatched(c) end
    local evs, sum = D.evs(c)
    if not whole(value, 0, 255) or sum - evs[index] + value > 510 then
      return false, "EVs go up to 255 for one stat and 510 in all."
    end
    evs[index] = value
    c.evs = evs
  end)
end

function D.clearEvs(S)
  return D.edit(S, "EVs cleared", function(c) c.evs = nil end)
end

function D.setMove(S, slot, id)
  return D.edit(S, id and "Move changed" or "Move removed", function(c, set, g)
    local ids = set.moveIds(c)
    if not id and #ids < 2 then return false, "Keep at least one move." end
    if slot > #ids + 1 or slot > 4 then return false, "Fill the moves in order." end
    for i, known in ipairs(ids) do if known == id and i ~= slot then return false, "It already knows that move." end end
    set.move(g, c, slot, id)
  end)
end

function D.setPPUps(S, slot, ups)
  return D.edit(S, "PP Ups changed", function(c, set, g)
    if not whole(ups, 0, 3) then return false, "Up to 3 PP Ups." end
    if ups > 0 and S.catalog.moves[set.moveIds(c)[slot]].pp < 5 then return false, "PP Up does nothing for this move." end
    set.ups(g, c, slot, ups)
  end)
end

function D.setPP(S, slot, value)
  return D.edit(S, "PP changed", function(c, set, g)
    local most = set.maxPP(g, c, set.moveIds(c)[slot])
    if not whole(value, 0, most) then return false, "PP goes from 0 to " .. most .. "." end
    set.pp(g, c, slot, value)
  end)
end

function D.maxPP(S)
  return D.edit(S, "PP filled up", function(c, set, g)
    for slot, id in ipairs(set.moveIds(c)) do set.pp(g, c, slot, set.maxPP(g, c, id)) end
  end)
end

function D.learnset(S)
  return D.edit(S, "Moves reset to what it learns by its level", function(c, set, g) set.learnset(g, c) end)
end

function D.setItem(S, id)
  return D.edit(S, "Held item changed", function(c, _, g)
    if hatched(c) == false then return hatched(c) end
    if c.mail ~= nil or DS.isMail(g.generation, c.item ~= 0 and c.item or nil) then
      return false, "Take its mail in the game first."
    end
    if id ~= 0 and (not DS.holdable(S.version, id) or DS.isMail(g.generation, id)) then return false, "It can't hold that." end
    c.item = id ~= 0 and id or nil
  end)
end

local SIMPLE = {
  friendship = { 0, 255, "Friendship" }, metLevel = { 1, 100, "Met level" }, shinyLeaves = { 0, 63, "Shiny Leaves" },
  markings = { 0, 63, "Markings" }, ball = { 1, 499, "Ball" },
}
for _, row in ipairs(D.CONTEST) do SIMPLE[row[1]] = { 0, 255, row[2] } end

function D.set(S, key, value)
  local rule = assert(SIMPLE[key], key)
  return D.edit(S, rule[3] .. " changed", function(c)
    if not whole(value, rule[1], rule[2]) then return false, rule[3] .. " goes from " .. rule[1] .. " to " .. rule[2] .. "." end
    if key == "metLevel" and value > c.level then return false, "It can't have been met above its level." end
    if key == "ball" then
      local known
      for _, ball in ipairs(S.choices.balls) do known = known or ball[1] == value end
      if not known then return false, "This game has no such Ball." end
    end
    c[key] = value
  end)
end

function D.toggleMark(S, mark)
  local mon = D.mon(S)
  return D.set(S, "markings", bxor(mon.markings or 0, mark))
end

function D.pokerus(mon)
  local value = mon.pokerus == true and CURED or mon.pokerus or 0
  return value == 0 and "none" or value % 16 > 0 and "contagious" or "cured"
end

function D.setPokerus(S, state)
  return D.edit(S, "Pokérus changed", function(c)
    c.pokerus = state == "contagious" and CONTAGIOUS or state == "cured" and CURED or nil
  end)
end

function D.toggleRibbon(S, key)
  return D.edit(S, "Ribbons changed", function(c)
    local ribbons = c.ribbons or {}
    ribbons[key] = not ribbons[key] or nil
    c.ribbons = next(ribbons) and ribbons or nil
  end)
end

function D.setHp(S, value)
  return D.edit(S, "HP changed", function(c)
    if hatched(c) == false then return hatched(c) end
    if not whole(value, 0, c.maxHp) then return false, "HP goes from 0 to " .. c.maxHp .. "." end
    c.hp = value
    if value == 0 then c.status, c.sleep, c.sleepTurns = nil, nil, nil end
  end)
end

function D.heal(S)
  return D.edit(S, "Fully healed", function(c, set, g)
    if hatched(c) == false then return hatched(c) end
    set.settle(g, c)
    set.full(g, c)
  end)
end

function D.nameLimit(S, text, limit)
  local units, bad = require("src.save_convert.ds.Text").write(text, game(S).generation, limit)
  if units then return true end
  return nil, bad == "length" and "Up to " .. limit .. " letters." or "The game has no letter " .. tostring(bad) .. "."
end

function D.setNickname(S, text)
  text = tostring(text or ""):gsub("^%s+", ""):gsub("%s+$", "")
  return D.edit(S, text == "" and "Nickname cleared" or "Nickname set to " .. text, function(c)
    if hatched(c) == false then return hatched(c) end
    if text == "" then c.nickname = nil return end
    local ok, why = D.nameLimit(S, text, 10)
    if not ok then return false, why end
    c.nickname = text
  end)
end

function D.formChoices(S, mon)
  local g, set, id = game(S), rules(S), idOf(mon)
  local count = set.forms(g, mon)
  if count < 2 or mon.egg or HELD_FORMS[id] or FIXED_FORMS[id] then return nil end
  if id == SHAYMIN and (mon.fateful ~= true or S.sel.where ~= "party") then return nil end
  local out = {}
  for form = 0, count - 1 do
    local letter = form < 26 and string.char(65 + form) or form == 26 and "!" or "?"
    out[#out + 1] = { form, id == UNOWN and letter or "Form " .. form + 1 }
  end
  return out
end

function D.limits(S, mon)
  local g, set = game(S), rules(S)
  local ratio = set.ratio(g, mon)
  local abilities, slot = set.abilities(g, mon)
  return { exp = set.exp(g, mon), maxExp = set.experience(g, mon, 100), abilities = abilities, slot = slot,
    gendered = ratio > 0 and ratio < 254, ivs = set.ivs(mon), forms = D.formChoices(S, mon),
    noHpEv = idOf(mon) == SHEDINJA }
end

function D.ribbonList(S)
  if S.ribbonNames then return S.ribbonNames end
  local out = {}
  for number = 0, 79 do
    local key = tostring(number)
    out[#out + 1] = { key, (DS.ribbons(S.version, { ribbons = { [key] = true } })[1] or "Ribbon " .. number + 1) }
  end
  S.ribbonNames = out
  return out
end

function D.freeSlot(S, box)
  local row = DS.boxes(S.save, game(S).generation)[box] or {}
  for slot = 1, SLOTS do if not row[slot] then return slot end end
end

function D.add(S, id, box)
  local where = box and "Box " .. box or "the party"
  local at
  local ok = D.change(S, S.catalog.names[id] .. " added to " .. where, function(save)
    local g, set = game(S), rules(S)
    if #save.party == 0 then return nil, "Get your first Pokémon in the game before adding more." end
    local c = set.create(g, save, id, 5)
    set.settle(g, c)
    local valid, bad = set.valid(g, c)
    if not valid then return nil, "The game would not accept that: " .. tostring(bad) .. "." end
    local placed, why
    if box then
      local slot = S.sel and S.sel.where == "box" and S.sel.box == box and not D.at(S, S.sel) and S.sel.index
        or D.freeSlot(S, box) or 1
      placed, why = DS.put(save, g.generation, box, slot, { c })
      at = { where = "box", box = box, index = slot }
    else
      placed, why = DS.join(save, g.generation, { c })
      at = { where = "party", index = #save.party }
    end
    if not placed then return nil, why end
    DS.register(save, g.generation, c)
    return true
  end)
  if ok then D.select(S, at) end
  return ok
end

function D.release(S)
  local mon = D.mon(S)
  if not mon then return false end
  if not Ops.arm(S, "ds-release", "Release " .. D.facts(S, mon).name .. " for good? Press again to confirm") then return false end
  local ref = S.sel
  local ok = D.change(S, "Released", function(save)
    local taken, why = DS.take(save, game(S).generation, { ref })
    return taken and true, why
  end)
  if ok then
    if ref.where == "party" then D.select(S, { where = "party", index = min(ref.index, #S.save.party) })
    else S.mobileInspector = false end
  end
  return ok
end

function D.deposit(S, box)
  local ref = S.sel
  if not ref or ref.where ~= "party" or not D.mon(S) then return Ops.say(S, "Select a party Pokémon first", "info") end
  local at
  local ok = D.change(S, "Moved to Box " .. box, function(save)
    local generation = game(S).generation
    at = D.freeSlot(S, box)
    if not at then return nil, "That Box is full." end
    local taken, why = DS.take(save, generation, { ref })
    if not taken then return nil, why end
    return DS.put(save, generation, box, at, { DS.rest(S.version, taken[1]) })
  end)
  if ok then
    S.selectedBox = box
    D.select(S, { where = "box", box = box, index = at })
  end
  return ok
end

function D.withdraw(S)
  local ref = S.sel
  if not ref or ref.where ~= "box" or not D.mon(S) then return false end
  local ok = D.change(S, "Moved to the party", function(save)
    local generation = game(S).generation
    if #save.party == 0 then return nil, "Get your first Pokémon in the game first." end
    local taken, why = DS.take(save, generation, { ref })
    if not taken then return nil, why end
    rules(S).settle(game(S), taken[1])
    return DS.join(save, generation, { DS.rest(S.version, taken[1]) })
  end)
  if ok then D.select(S, { where = "party", index = #S.save.party }) end
  return ok
end

function D.duplicate(S)
  local mon = D.mon(S)
  if not mon then return false end
  local box, at = S.sel.where == "box" and S.sel.box or S.selectedBox, nil
  local ok = D.change(S, "Copied to Box " .. box, function(save)
    local generation = game(S).generation
    if mon.mail ~= nil or DS.isMail(generation, mon.item ~= 0 and mon.item or nil) then
      return nil, "Take its mail in the game first."
    end
    at = D.freeSlot(S, box)
    if not at then return nil, "That Box is full." end
    local c = Copy(mon)
    c.isStarter, c.pcSlot, c.capsule = nil, nil, nil
    rules(S).settle(game(S), c)
    return DS.put(save, generation, box, at, { DS.rest(S.version, c) })
  end)
  if ok then
    S.selectedBox = box
    D.select(S, { where = "box", box = box, index = at })
  end
  return ok
end

function D.shift(S, by)
  local ref = S.sel
  local to = ref and ref.where == "party" and ref.index + by
  if not to or not S.save.party[to] then return false end
  local ok = D.change(S, "Party order changed", function(save)
    save.party[ref.index], save.party[to] = save.party[to], save.party[ref.index]
    return true
  end)
  if ok then D.select(S, { where = "party", index = to }) end
  return ok
end

function D.place(S, box, slot)
  local from = S.dsMove
  S.dsMove = nil
  if not from or from.box == box and from.index == slot then return false end
  local ok = D.change(S, "Moved", function(save)
    local generation = game(S).generation
    local boxes = DS.boxes(save, generation)
    local a, b = (boxes[from.box] or {})[from.index], (boxes[box] or {})[slot]
    if not a then return nil, "That Pokémon is no longer there." end
    if generation == 4 then
      a.pcSlot = (box - 1) * SLOTS + slot
      if b then b.pcSlot = (from.box - 1) * SLOTS + from.index end
    else
      save.boxes[box] = save.boxes[box] or {}
      save.boxes[from.box][from.index], save.boxes[box][slot] = b, a
    end
    return true
  end)
  if ok then D.select(S, { where = "box", box = box, index = slot }) end
  return ok
end

function D.renameBox(S, box, text)
  text = tostring(text or ""):gsub("^%s+", ""):gsub("%s+$", "")
  return D.change(S, "Box renamed", function(save)
    if text ~= "" then
      local ok, why = D.nameLimit(S, text, 8)
      if not ok then return nil, why end
    end
    save.boxNames = save.boxNames or {}
    save.boxNames[tostring(box)] = text ~= "" and text or nil
    return true
  end)
end

function D.bag(S)
  if S._dsBag and S._dsBag.revision == S.revision then return S._dsBag end
  local out = { revision = S.revision }
  for _, row in ipairs(S.choices.bag) do
    local count = DS.itemCount(S.save, game(S).generation, row[1])
    if count > 0 then out[#out + 1] = { id = row[1], name = row[2], count = count, pocket = S.catalog.items[row[1]].pocket } end
  end
  S._dsBag = out
  return out
end

function D.itemMax(S, id)
  if gen4(S) then return require("src.core.game4.Inventory").space({}, id) end
  local pocket = S.catalog.items[id].pocket
  return (pocket == "KEY" or pocket == "MACHINE") and 1 or 999
end

function D.setItemCount(S, id, count)
  local name = S.catalog.items[id].name
  return D.change(S, count > 0 and name .. ": " .. count or name .. " removed", function(save)
    local generation = game(S).generation
    if not whole(count, 0, D.itemMax(S, id)) then return nil, "The Bag holds up to " .. D.itemMax(S, id) .. "." end
    local have = DS.itemCount(save, generation, id)
    if count == have then return nil, "Nothing changed." end
    local ok, why
    if count > have then ok, why = DS.addItem(save, generation, id, count - have)
    else ok, why = DS.removeItem(save, generation, id, have - count) end
    return ok, why or "The game needs that item."
  end)
end

local function everyMon(node, generation, visit)
  if type(node) ~= "table" then return end
  local id = node[generation == 4 and "species" or "id"]
  if (whole(id, 1, 649) or DS.species(generation).stored(id)) and whole(node.level, 1, 100) and node.pid
      and type(node.moves or node.pp) == "table" then return visit(node) end
  for key, child in pairs(node) do
    if key ~= "hallOfFame" and key ~= "recorder" and key ~= "photos" then everyMon(child, generation, visit) end
  end
end

local function remember(save)
  if save.rawImport and not save.cartOwner then
    save.cartOwner = { name = save.name, trainerId = save.trainerId, secretId = save.secretId or 0 }
  end
end

local function setOwner(S, save, field, value)
  local generation = game(S).generation
  local nameKey = generation == 4 and "ot" or "otName"
  local female
  if generation == 4 then female = save.sprite == require("src.core.game4.Actors").female else female = save.gender == "girl" end
  local gender, id, secret = female and 1 or 0, save.trainerId or 0, save.secretId or 0
  remember(save)
  everyMon(save, generation, function(mon)
    if mon.otId == nil then mon.otId, mon.otSecret, mon.otGender, mon[nameKey] = id, secret, gender, save.name end
  end)
  save[field] = value
  everyMon(save, generation, function(mon)
    if mon.otId == save.trainerId and (mon.otSecret or 0) == (save.secretId or 0) and mon[nameKey] == save.name
        and mon.otGender == gender then
      mon.otId, mon.otSecret, mon.otGender, mon[nameKey] = nil, nil, nil, nil
    end
  end)
end

local function activities(save) return save.services and save.services.activities end

function D.trainer(S)
  local save, out = S.save, {}
  local function row(id, title, value, hi, set) out[#out + 1] = { id = id, title = title, value = value, hi = hi, set = set } end
  local function part(key, field, default)
    return save[key] and save[key][field] or 0, function(p, v)
      p[key] = p[key] or default
      p[key][field] = v
    end
  end
  row("id", "Trainer ID", save.trainerId or 0, 65535, function(p, v) setOwner(S, p, "trainerId", v) end)
  row("secret", "Secret ID", save.secretId or 0, 65535, function(p, v) setOwner(S, p, "secretId", v) end)
  row("money", "Money", save.money, gen4(S) and 999999 or 9999999, function(p, v) p.money = v end)
  if gen4(S) then
    row("savings", "Mom's savings", save.savings or 0, 999999, function(p, v) p.savings = v end)
    row("coins", "Coins", save.coins or 0, 50000, function(p, v) p.coins = v end)
    local value, set = part("frontier", "points", { points = 0 })
    row("bp", "Battle Points", value, 9999, set)
    value, set = part("pokeathlon", "points", { points = 0 })
    row("athlete", "Athlete Points", value, 99999, set)
  else
    row("bp", "Battle Points", activities(save) and activities(save).points or 0, 9999, function(p, v)
      require("src.core.game5.activities.MusicalRecords").state(p).points = v
    end)
  end
  row("hours", "Hours played", floor((save.playtime or 0) / 3600), 999, function(p, v)
    p.playtime = v * 3600 + (p.playtime or 0) % 3600
  end)
  return out
end

function D.setTrainer(S, id, value)
  for _, row in ipairs(D.trainer(S)) do
    if row.id == id then
      return D.change(S, row.title .. " changed", function(save)
        if not whole(value, 0, row.hi) then return nil, "Choose 0 to " .. row.hi .. "." end
        row.set(save, value)
        return true
      end)
    end
  end
end

function D.setName(S, text)
  text = tostring(text or ""):gsub("^%s+", ""):gsub("%s+$", "")
  return D.change(S, "Name changed to " .. text, function(save)
    if text == "" then return nil, "Enter a name." end
    local ok, why = D.nameLimit(S, text, 7)
    if not ok then return nil, why end
    remember(save)
    save.name = text
    return true
  end)
end

function D.badges(S) return gen4(S) and 16 or 8 end

function D.hasBadge(S, index)
  if gen4(S) then return require("src.core.game4.Profile").hasBadge(S.save, index - 1) end
  return S.save.badges[index] == true
end

function D.toggleBadge(S, index)
  local on = not D.hasBadge(S, index)
  return D.change(S, on and "Badge added" or "Badge removed", function(save)
    if not gen4(S) then save.badges[index] = on or nil return true end
    save.badgeSet = save.badgeSet or {}
    save.badgeSet[tostring(index - 1)] = on or nil
    save.badges = 0
    for i = 0, 15 do if save.badgeSet[tostring(i)] then save.badges = save.badges + 1 end end
    return true
  end)
end

function D.dexState(S, id)
  local key = speciesOf(S).key(id)
  return S.save.caught[key] and "caught" or S.save.seen[key] and "seen" or "none"
end

local function owned(S, save, id)
  if save.starter == id then return true end
  for _, mon in ipairs(save.party) do if not mon.egg and speciesOf(S).page(idOf(mon)) == id then return true end end
  return false
end

local function forget(save, key)
  for _, name in ipairs({ "seen", "caught", "seenGenders", "seenForms", "caughtForms", "seenLooks", "seenShinyForms",
      "dexShown", "dexLanguages" }) do
    if save[name] then save[name][key] = nil end
  end
  if key == "327" then save.spinda = nil end
end

local function sight(S, save, id)
  local key = tostring(id)
  if save.seen[key] then return end
  if gen4(S) then
    local gender = genderOf(game(S).cart:member("a/0/0/2", id):byte(17), 254)
    require("src.core.game4.dex.Seen").see(save, { species = id, gender = gender, pid = id == 327 and 0 or nil })
  else
    require("src.core.game5.Party").sight(save, { id = id })
  end
end

local function note(S, save, id, state)
  local key = tostring(id)
  if state == "caught" then
    sight(S, save, id)
    if gen4(S) and id == UNOWN and not save.caught[key] then
      save.caughtForms = save.caughtForms or {}
      save.caughtForms[key] = save.caughtForms[key] or { 0 }
    end
    save.caught[key] = true
    return true
  end
  if owned(S, save, id) then return nil, "It is in your party, so it stays caught." end
  if state == "none" then forget(save, key) return true end
  save.caught[key] = nil
  if save.caughtForms then save.caughtForms[key] = nil end
  if save.dexLanguages then save.dexLanguages[key] = nil end
  sight(S, save, id)
  return true
end

function D.setDex(S, id, state)
  return D.change(S, S.catalog.names[id] .. ": " .. state, function(save) return note(S, save, id, state) end)
end

function D.setAllDex(S, state)
  return D.change(S, state == "none" and "Pokédex cleared" or "Every Pokémon marked as " .. state, function(save)
    for _, row in ipairs(S.choices.dex) do
      local id = row[1]
      if state ~= "seen" or not save.caught[tostring(id)] then note(S, save, id, state) end
    end
    return true
  end)
end

function D.dexCounts(S)
  if S._dsDex and S._dsDex.revision == S.revision then return S._dsDex.seen, S._dsDex.caught end
  local seen, caught = 0, 0
  for _, row in ipairs(S.choices.dex) do
    local state = D.dexState(S, row[1])
    if state ~= "none" then seen = seen + 1 end
    if state == "caught" then caught = caught + 1 end
  end
  S._dsDex = { revision = S.revision, seen = seen, caught = caught }
  return seen, caught
end

return D
