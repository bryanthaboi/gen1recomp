package.path = "./?.lua;" .. package.path
local out, wanted = arg[1], arg[2]
assert(out, "usage: HEARTGOLD_ROM=... SOULSILVER_ROM=... BLACK_ROM=... WHITE_ROM=... luajit tools/save-compat/dump_ds_mons.lua OUT [heartgold|soulsilver|black|white]")
love = setmetatable({}, { __index = require("tests.love_stub") })
math.randomseed(tonumber(os.getenv("SEED")) or 7)

local function read(path)
  local file = assert(io.open(path, "rb"))
  local data = file:read("*a")
  file:close()
  return data
end

local gifts = {}
if os.getenv("DS_GIFTS") then gifts = require("src.link.Json").decode(read(os.getenv("DS_GIFTS"))) end

local function write(name, data)
  local file = assert(io.open(out .. "/" .. name, "wb"))
  file:write(data)
  file:close()
end

local function johto(rom, version, prefix)
  require("src.core.GameVersion").set(version)
  local cart = require("src.import.gen4.Cart").open(read(rom), version)
  local Adapter = require("src.save_convert.ds.HeartGoldMon")
  local Dialogue = require("src.core.game4.Dialogue")
  local Egg = require("src.core.game4.field.Egg")
  local EventMons = require("src.core.game4.EventMons")
  local Identity = require("src.core.game4.Identity")
  local Loan = require("src.core.game4.field.Loan")
  local Maps = require("src.core.game4.Maps")
  local Memo = require("src.core.game4.summary.Memo")
  local Modes = require("src.core.game4.battle.Modes")
  local MysteryGift = require("src.core.game4.MysteryGift")
  local Profile = require("src.core.game4.Profile")
  local Rng = require("src.core.game4.Rng")
  local Roster = require("src.core.game4.battle.Roster")
  local SaveCheck = require("src.core.game4.SaveCheck")
  local Wild = require("src.core.game4.battle.Wild")
  local dialogue = Dialogue.new(cart)

  local function player()
    local p = Profile.new(0, "ETHAN")
    p.trainerId, p.secretId = 23516, 41021
    SaveCheck.prepare(cart, p)
    p.vars, p.flags = p.vars or {}, p.flags or {}
    return p
  end
  local function dump(name, p, record)
    local data, field, detail = Adapter.pack(cart, p, record)
    if data then write(prefix .. "_" .. name .. ".pk4", data) else print("FAILED", name, field, detail) end
  end

  local p = player()
  p.starter, p.map = 155, 60
  p.party[1] = EventMons.starter(cart, p, 155)
  Roster.prepare(cart, p)
  dump("starter", p, p.party[1])
  local function wild(name, species, level, map, ball, how)
    p.map = map
    while #p.party > 1 do table.remove(p.party) end
    local battle = Modes.wild(cart, p, species, level, function() end, how)
    battle.terrain = how and how.ground or 7
    dump(name, p, assert(Roster.keep(battle, ball or 4)))
  end
  local spots = {}
  for map, data in pairs(Maps) do
    if type(map) == "number" and map ~= 357 and map ~= 487 and data.land and data.land < 255 then spots[#spots + 1] = map end
  end
  table.sort(spots)
  for i, map in ipairs(spots) do
    local ok, tables = pcall(Wild.table, cart, Maps[map].land)
    for _, way in ipairs({ "land", "surf", "rod" }) do
      local species, level
      for _ = 1, ok and 200 or 0 do
        if way == "rod" then species, level = Wild.fish(cart, tables, Rng.random, 12, 1 + i % 3, {})
        else species, level = Wild.roll(cart, tables, Rng.random, 12, { surf = way == "surf" }) end
        if species and species ~= 201 then break end
      end
      if species and species ~= 201 then
        wild(("wild_%s%03d"):format(way, map), species, level, map, 4, { ground = way ~= "land" and 7 or (map == 117 or Maps[map].backdrop >= 6 and Maps[map].backdrop <= 11) and 5 or 2 })
      end
    end
  end
  wild("wild_gyarados", 130, 30, 88, 2, { shiny = true, scripted = true })
  while #p.party > 1 do table.remove(p.party) end
  Egg.make(cart, p, 175, "togepi")
  dump("egg_togepi", p, p.party[2])
  Egg.open(cart, p, p.party[2])
  dump("hatched_togepi", p, p.party[2])
  for _, index in ipairs({ 0, 1, 2, 3, 5, 6, 7, 8, 9, 10, 11, 12 }) do
    local loaned = index == 6 or index == 7
    local record = Loan.record(cart, dialogue, index, loaned and 20 or 35)
    p.party[2], p.map = record, index == 6 and 75 or index == 7 and 39 or 60
    if loaned then Memo.met(p, record) end
    Roster.prepare(cart, p)
    dump(("trade%02d"):format(index), p, record)
  end
  p.party[2] = nil
  for _, row in ipairs(gifts) do
    local gift = row.gift
    if row.family == "hgss" and gift.kind == 1 then
      local record = MysteryGift.mon(cart, p, gift)
      p.party[2] = record
      Roster.prepare(cart, p)
      dump(("gift%03d"):format(gift.id), p, record)
    end
  end
  p.party[2] = nil
  local BugContest = require("src.core.game4.field.BugContest")
  local BugBattle = require("src.core.game4.battle.BugContest")
  local DayCare = require("src.core.game4.field.DayCare")
  local Evolution = require("src.core.game4.Evolution")
  local Headbutt = require("src.core.game4.field.Headbutt")
  local RockSmash = require("src.core.game4.field.RockSmash")
  local Rules = require("src.core.game4.battle.Rules")
  local SafariBattle = require("src.core.game4.battle.Safari")
  local Zone = require("src.core.game4.safari.Zone")
  for map, data in pairs(Maps) do
    if type(map) == "number" and map > 0 then
      local tree = Headbutt.table(cart, map)
      for kind, slots in pairs(tree and { common = tree.common, rare = tree.rare, secret = tree.secretSlots } or {}) do
        local species, level = Headbutt.roll(cart, slots, { ability = 0 }, Rng.random)
        if species and species > 0 then
          wild(("tree%03d_%s_%d"):format(map, kind, species), species, level, map, 4,
            { ground = map == 117 and 5 or map == 460 and 2 or Modes.terrain(0, data.backdrop) })
        end
      end
      local rocks = data.land and data.land < 255 and RockSmash.encounterTable(cart, data.land)
      local species, level
      for _ = 1, rocks and rocks.rate > 0 and 60 or 0 do
        species, level = RockSmash.rollEncounter(cart, rocks, { ability = 0 }, 0, Rng.random)
        if species then break end
      end
      if species then
        wild(("rock%03d"):format(map), species, level, map, 4, { ground = Modes.terrain(0, data.backdrop) })
      end
    end
  end
  p.map = Zone.map
  local wet = { [1] = true, [4] = true, [5] = true, [7] = true, [8] = true }
  for area = 0, Zone.areas - 1 do
    for how = 0, wet[area] and 4 or 0 do
      local list = Zone.encounters(cart, { levels = {} }, { area = area, objects = {} }, how, area % 3)
      while #p.party > 1 do table.remove(p.party) end
      local slot = list[Rng.random(10)]
      local battle = SafariBattle.new(cart, p, slot.species, slot.level, function() end)
      battle.terrain = how == 0 and 2 or 7
      dump(("safari%02d_%d"):format(area, how), p, assert(Roster.keep(battle, Zone.ball)))
    end
  end
  p.map = 487
  for _, national in ipairs({ false, true }) do
    for _, day in ipairs(national and { 2, 4, 6 } or { 2 }) do
      p.contest = { balls = 20, day = day, national = national, held = {}, slot = 1 }
      for i = 1, 10 do
        local species, level = BugContest.wild(cart, p, Rng.random, {})
        local battle = BugBattle.new(cart, p, species, level, function() end)
        battle.terrain = 2
        while #p.party > 1 do table.remove(p.party) end
        dump(("contest%s%d_%02d"):format(national and "n" or "", day, i), p, assert(Roster.keep(battle, BugContest.ball)))
      end
      p.contest = nil
    end
  end
  p.map = 60
  for _, pair in ipairs({ { 16, 16 }, { 29, 132 }, { 32, 132 }, { 133, 132 }, { 161, 161 }, { 183, 183 },
    { 194, 194 }, { 215, 132 }, { 246, 132 }, { 280, 132 }, { 374, 132 }, { 403, 403 }, { 443, 443 } }) do
    do
      while #p.party > 1 do table.remove(p.party) end
      local a = { species = pair[1], level = 40, gender = pair[2] == pair[1] and 1 or nil }
      local b = { species = pair[2], level = 40, gender = pair[2] == pair[1] and 0 or nil }
      for _, m in ipairs({ a, b }) do m.moves, m.pp = Rules.learnset(cart, m.species, m.level), {} end
      p.daycare = { mons = { a, b } }
      DayCare.prepare(cart, p)
      p.daycare.egg = Identity.word(Rng.random)
      local egg = DayCare.give(cart, p)
      if egg then
        dump("bred_egg" .. egg.species, p, egg)
        Egg.open(cart, p, egg)
        dump("bred_hatched" .. egg.species, p, egg)
        for _ = 1, 3 do
          local target, method
          for level = egg.level, 60 do
            egg.level, egg.experience = level, nil
            Roster.prepare(cart, p)
            Roster.recount(cart, egg)
            target, method = Evolution.target(cart, p, egg)
            if target then break end
          end
          if not target then break end
          Evolution.change(cart, p, egg, target)
          Evolution.after(cart, p, egg, method)
          dump("evolved" .. target, p, egg)
        end
      else print("FAILED", "bred", pair[1]) end
    end
  end
  p.party[2], p.map = nil, 117
  dump("spiky_pichu", p, EventMons.spikyEared(cart, p))
end

local function unova(rom, version)
  require("src.core.GameVersion").set(version)
  local cart = require("src.import.gen5.Cart").open(read(rom), version)
  local Adapter = require("src.save_convert.ds.BlackMon")
  local Breeding = require("src.core.game5.Breeding")
  local Identity = require("src.core.game5.Identity")
  local Members = require("src.core.game5.script.Members")
  local MysteryGift = require("src.core.game5.MysteryGift")
  local Progression = require("src.core.game5.Progression")
  local C = require("src.core.game5.script.Commands")
  local g = { player = require("src.core.game5.Profile").new(version), field = require("src.core.game5.Field").new(cart),
    battle = require("src.core.game5.Battle").new(cart) }
  g.battle.game, g.text, g.cart = g, g.battle.data.text, cart
  local p, data = g.player, g.battle.data
  p.name, p.trainerId, p.secretId, p.services = "HILBERT", 23516, 41021, { visited = {}, claimed = {}, care = {}, objects = {} }
  local function zone(id) p.map = g.field:mapName(id) return g.field:zone(p.map) end
  local function dump(name, record)
    assert(data:valid(record), name .. " cannot be saved")
    local bytes, field, detail = Adapter.pack(data, p, record)
    if bytes then write((version == "white" and "w_" or "bw_") .. name .. ".pk5", bytes) else print("FAILED", name, field, detail) end
  end
  local function call(op, args)
    local at = 0
    local function value() at = at + 1 return args[at] end
    p.party = {}
    C[op]({ g = g, player = p, word = value, value = value, write = function() end, slots = {} })
    return p.party[#p.party]
  end
  local function caught(name, options)
    local lead = data:mon(504, 40)
    p.party = { lead }
    g.battle.p, g.battle.season = p, options.season or 1
    local mon = Identity.encounter(g.battle, options)
    if not mon then return end
    Identity.met(g, p, mon)
    mon.ball = options.ball or 4
    dump(name, mon)
    return mon
  end
  zone(391)
  for _, id in ipairs({ 495, 498, 501 }) do
    local mon = Identity.gift(g.battle, p, id, 5)
    Identity.met(g, p, mon)
    dump("starter" .. id, mon)
  end
  local seen = {}
  for id = 0, 426 do
    local at = zone(id)
    if at and at.encounter and at.encounter ~= 65535 and not seen[at.encounter] then
      seen[at.encounter] = true
      for method = 1, 7 do
        for season = 1, 4, 3 do
          caught(("wild_%03d_%d_%d"):format(id, method, season), { area = at.encounter, method = method, season = season })
        end
      end
    end
  end
  for _, row in ipairs({ { 156, 640, 42 }, { 182, 637, 70 }, { 229, 639, 42 }, { 234, 646, 75 }, { 335, 638, 42 },
    { 376, 645, 70 } }) do
    zone(row[1])
    caught("battle" .. row[2], { species = row[2], level = row[3] })
  end
  zone(152)
  for _, id in ipairs({ 511, 513, 515 }) do dump("gift" .. id, call(0x10c, { 0, id, 0, 10 })) end
  zone(263)
  dump("gift129", call(0x10c, { 0, 129, 0, 5 }))
  zone(47)
  dump("gift570", call(0x10e, { 0, 570, 0, 10, 2, 0, 0, 0, 4 }))
  zone(388)
  local egg = call(0x10f, { 0, 636, 0 })
  dump("egg636", egg)
  Breeding.hatch(data, p, egg, g)
  dump("hatched636", egg)
  zone(28)
  for id = 0, cart:archive("a/1/6/5").count - 1 do
    local ok, mon = pcall(Members.traded, { g = g }, id)
    if ok then
      Identity.met(g, p, mon)
      mon.metLocation = 30002
      dump("trade" .. id, mon)
    else print("trade", id, mon) end
  end
  local function pair(a, b)
    local one, two = data:mon(a, 30), data:mon(b, 30)
    one.gender, two.gender = data:personal(a).genderRatio < 255 and 1 or nil, data:personal(b).genderRatio < 255 and 0 or nil
    return one, two
  end
  for _, id in ipairs({ 504, 506, 519, 529, 554, 570, 610, 633 }) do
    local a, b = pair(id, id)
    local child = Breeding.create(data, a, b, p)
    dump("bred_egg" .. id, child)
    Breeding.hatch(data, p, child, g)
    dump("bred_hatched" .. id, child)
  end
  caught("wild_deerling", { area = zone(326) and zone(326).encounter, method = 1, season = 1 })
  local grown = {}
  for id = 0, 426 do
    local at = zone(id)
    for method = 1, at and at.encounter and at.encounter ~= 65535 and 3 or 0 do
      local species = data:wildSlot(1, at.encounter, method, 1)
      if species and not grown[species] then
        grown[species] = true
        local mon = caught("before" .. species, { area = at.encounter, method = method, season = 1 })
        for _ = mon.level + 1, 60 do
          if mon.level >= 100 or Progression.level(data, p, mon) and mon.id ~= species then break end
        end
        for _, move in ipairs(mon.moves) do move.pp = math.min(move.pp, data:pp(move)) end
        if mon.id ~= species then dump("evolved" .. species, mon) end
      end
    end
  end
  for index, species in ipairs({ 641, 642 }) do
    zone(326)
    local mon = Identity.gift(g.battle, p, species, 40)
    Identity.met(g, p, mon)
    dump("roamer" .. index, mon)
  end
  for _, row in ipairs(gifts) do
    if row.family == "bw" then
      local card = MysteryGift.card(row.gift.card)
      if not card then print("unreadable card", row.key)
      elseif card.kind == 1 then
        local mon = MysteryGift.build(data, p, card)
        dump(("card%03d_%d"):format(card.id, card.species), mon)
      end
    end
  end
end

local function rom(version)
  return (not wanted or wanted == version) and os.getenv(version:upper() .. "_ROM")
end
if rom("heartgold") then johto(rom("heartgold"), "heartgold", "hg") end
if rom("soulsilver") then johto(rom("soulsilver"), "soulsilver", "ss") end
if rom("black") then unova(rom("black"), "black") end
if rom("white") then unova(rom("white"), "white") end
