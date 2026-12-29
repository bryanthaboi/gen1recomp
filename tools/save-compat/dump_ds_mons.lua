package.path = "./?.lua;" .. package.path
local out, wanted = arg[1], arg[2]
assert(out, "usage: HEARTGOLD_ROM=... BLACK_ROM=... luajit tools/save-compat/dump_ds_mons.lua OUT [heartgold|black]")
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

local function heartgold(rom)
  local cart = require("src.import.gen4.Cart").open(read(rom))
  local Adapter = require("src.save_convert.ds.HeartGoldMon")
  local Dialogue = require("src.core.game4.Dialogue")
  local Egg = require("src.core.game4.field.Egg")
  local EventMons = require("src.core.game4.EventMons")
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
    if data then write("hg_" .. name .. ".pk4", data) else print("FAILED", name, field, detail) end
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
    if type(map) == "number" and map ~= 357 and data.land and data.land < 255 then spots[#spots + 1] = map end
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
  p.party[2], p.map = nil, 117
  dump("spiky_pichu", p, EventMons.spikyEared(cart, p))
end

if wanted ~= "black" and os.getenv("HEARTGOLD_ROM") then heartgold(os.getenv("HEARTGOLD_ROM")) end
