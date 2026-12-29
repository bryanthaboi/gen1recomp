-- SOULSILVER_ROM=... [HEARTGOLD_ROM=...] luajit tests/gen4/soulsilver_field_test.lua
-- Script version, encounters and the legendary Pokémon of the two editions.
-- With both cartridges, trade the catches and follow Oak's Jade Orb quest.
local T = require("tests.harness").suite("SoulSilver field and trades")
local Commands = require("src.core.game4.field.Commands")
local CutIn = require("src.core.game4.field.CutIn")
local Art = require("src.core.game4.UiArt")
local RockSmash = require("src.core.game4.field.RockSmash")
local Maps = require("src.core.game4.Maps")
local Wild = require("src.core.game4.battle.Wild")
local Swarm = require("src.core.game4.field.Swarm")
local check, eq, same = T.check, T.eq, T.same

local function command(cart, op, party)
  local result
  local s = {cart=cart, p={party=party}, get=function(_, id) return id end,
    set=function(_, _, value) result=value end}
  Commands.run(s, op, 0, 0x800C)
  return result
end

-- Stop the first drawing at the banner, before a graphics device is needed.
local function banner(cart)
  local show = {game={cart=cart, player={sprite=0}}}
  function show:wait() self.pictures[1]:draw() end
  local oldLove, screen = love, Art.screen
  love = {graphics={}}
  function Art.screen(_, ...) coroutine.yield({...}) end
  local ok, spec = coroutine.resume(coroutine.create(CutIn.banner), show)
  love, Art.screen = oldLove, screen
  assert(ok, spec)
  return spec
end

for _, version in ipairs({"heartgold", "soulsilver"}) do
  local silver = version == "soulsilver"
  local cart = require("src.import.gen4.Cart").new(nil, version)
  eq(command(cart, 495), silver and 8 or 7, version.." script version")
  local pair = {{species=382}, {species=383}}
  eq(command(cart, 836, pair), false, version.." alone cannot supply both")
  local visitor = pair[silver and 1 or 2]
  visitor.metGame = silver and 7 or 8
  eq(command(cart, 836, pair), true, version.." with a visitor from the other game")
  visitor.eggLocation = 2001
  eq(command(cart, 836, pair), false, version.." Oak excludes hatched Pokémon")
  local first = silver and 3 or 0
  same(banner(cart), {"a/0/9/3", first, first+1, first+2}, version.." field move banner")

  local archive = silver and "a/1/3/6" or "a/0/3/7"
  local reads = 0
  function cart:member(path, id)
    if path == "a/2/5/3" then return string.char(100, 0, id == 113 and 1 or 2, 0) end
    eq(path, archive, version.." wild encounter archive")
    reads = reads + 1
    return string.rep("\0", 196)
  end
  Wild.table(cart, Maps[34].land)
  local function smash(map, roll)
    return {RockSmash.check({player={map=map}, cart=cart}, false, T.rng.seq(1, roll))}
  end
  same(smash(113, 50), {true, silver and 102 or 101}, version.." Ruins of Alph fossil")
  same(smash(342, 80), {true, silver and 99 or 100}, version.." Cliff Cave fossil")
  check(reads > 1, version.." Rock Smash checks the local encounter bank")
  local label = silver and "SoulSilver" or "HeartGold"
  function cart:member() return string.rep("\0", 16) end
  T.raises(function() require("src.core.game4.Font").new(cart) end,
    "Invalid "..label.." font", version.." font diagnostic")
  T.raises(function() require("src.core.game4.battle.Trainer").load(cart, {}, 0) end,
    "Invalid "..label.." trainer", version.." trainer diagnostic")
end

local rom = os.getenv("SOULSILVER_ROM")
if not rom or rom == "" then return T.finish() end
local silver = require("tests.gen4.support.johto").open()
local Run = require("tests.gen4.support.field_run")
local goldenrod = require("tests.gen4.support.goldenrod_save")
local Legend = require("tests.gen4.support.legend")
local Explore = require("tests.gen4.support.explore")

-- Steven releases Latios on leaving the Vermilion Pokémon Fan Club.
do
  local p = goldenrod(0, 155)
  p.version = silver.version
  local r = Run.new(silver, p)
  r.p.vars[tostring(0x4130)] = 1
  r:go(54, 1297, 310)
  local twin = r.p.roamers["3"]
  same({twin.species, twin.level, twin.gender}, {381, 35, 0}, "Latios roams Kanto")
  eq(r.p.roamers["2"], nil, "without Latias")
  eq(r:var(0x4130), 2, "Steven is done")
  check(r.messages["483/18"] and not r.messages["483/17"], "Steven's SoulSilver speech")
  check(r:continue(), "Continue keeps Latios")
end

local function battle(r, name, map, object, species, level, hide, caught)
  local e = Explore.new(r, function(id) return id == map end)
  Legend.battle(T, r, e, "caught", {name=name, map=map, object=object, species=species,
    level=level, hide=hide, caught=caught})
end

-- With the Rainbow Wing, Ho-Oh waits on Bell Tower at level 70.
do
  local r = Legend.start(silver, 340, 15, 17, "up", function(p)
    p.version = silver.version
    p.flags["578"], p.flags["580"], p.flags[tostring(0x93)] = false, true, true
  end)
  battle(r, "Ho-Oh", 340, 5, 250, 70, 578, 0x116)
end

local function tower(cart)
  local ss = cart.version == "soulsilver"
  local r = Legend.start(cart, 143, 4, 9, "up", function(p)
    p.version, p.nationalDex = cart.version, true
    -- Defeated Red, chosen a Kanto starter, ready to ask Mr. Pokémon.
    p.vars[tostring(0x40F9)] = 1
    for _, id in ipairs({0x964,0x12A,0x185,0x2CE,0x2D0,0x2D1,0x2D2,0x2D3,0x2D4,0x304}) do
      p.flags[tostring(id)] = true
    end
  end)
  eq(r:count(ss and 534 or 535), 1, cart.version.." receives its Orb")
  eq(r:count(ss and 535 or 534), 0, cart.version.." does not receive the other Orb")
  check(r:continue(), "Continue with the Orb")
  r:go(75, 172, 347)
  r:press("left")
  r:go(151, 87, 390)
  r:press("up")
  if ss then battle(r, "Groudon", 524, 0, 383, 50, 720, 0x179)
  else battle(r, "Kyogre", 525, 0, 382, 50, 721, 0x17A) end
  eq(r:var(0x40F9), 4, cart.version.." can now show the pair to Oak")
  return r
end
-- The two cartridges contain both encounter tables. Check actual exclusive
-- slots across the times of day, the radio, surfing and mass outbreaks.
local function encounters(cart)
  local ss = cart.version == "soulsilver"
  local function roll(map, slot, context)
    return Wild.roll(cart, Wild.table(cart, Maps[map].land), T.rng.seq(1,1,slot,1), 8, context)
  end
  eq(roll(34, 1), ss and 165 or 16, cart.version.." Route 30 morning encounter")
  eq(roll(487, 50, {radio="hoenn"}), ss and 13 or 10, cart.version.." National Park radio")
  eq(roll(95, 95, {surf=true}), ss and 73 or 226, cart.version.." Route 41 surfing")
  for seed, row in ipairs({{11,316,343},{17,303,302}}) do
    local p = {swarm={on=true, seed=seed}}
    local map, expected = row[1], ss and row[2] or row[3]
    same({Swarm.today(cart,p)}, {map,0,expected}, cart.version.." outbreak announcement "..seed)
    local bank = Swarm.table(cart,p,map,Wild.table(cart,Maps[map].land))
    for _, hour in ipairs({6,12,22}) do
      eq(Wild.roll(cart,bank,T.rng.fixed(1),hour), expected, cart.version.." outbreak at "..hour)
    end
  end
end
encounters(silver)
local ss = tower(silver)

local other = os.getenv("HEARTGOLD_ROM")
if not other or other == "" then return T.finish() end
local file = assert(io.open(other, "rb"))
local gold = require("src.import.gen4.Cart").open(file:read("*a"), "heartgold")
file:close()
encounters(gold)
local hg = tower(gold)
local Model = require("src.online.union.TradePrepModel")
local Datasets = require("src.online.xgen.Datasets")
local Txn = require("src.online.union.TradeTxn")
local data = {heartgold=assert(Datasets.build("heartgold", {cart=gold})),
  soulsilver=assert(Datasets.build("soulsilver", {cart=silver}))}

-- Each player has only their own edition imported. Both must still agree
-- about the origin of the catch and keep it through another trade.
local function trade(a, b, origin)
  local source, target = a.cart.version, b.cart.version
  local send, receive = Txn.newAdapter(a.game, source), Txn.newAdapter(b.game, target)
  local rec, old = send:pack(a.p.party[3]), Model.datasetSource
  Model.datasetSource = function(v) if v == source then return data[v] end end
  local sender = Model.convert(source, target, rec)
  Model.datasetSource = function(v) if v == target then return data[v] end end
  local receiver = Model.convert(source, target, rec)
  check(sender.ok and receiver.ok, source.." to "..target.." conversion")
  eq(sender.finalCanonical, receiver.finalCanonical, "both imports agree on the trade")
  local mon = assert(receive:native(receiver.final))
  eq(mon.metGame, origin, "keeps origin "..source)
  local back = Model.convert(target, source, receive:pack(mon))
  eq(back.final.metGame, origin, "returning the catch keeps its origin")
  Model.datasetSource = old
  assert(receive:put({where="party", index=2}, mon))
  b.choose = function(_, list) return #list.items end
  b:go(505, 8, 7, "up")
  same({b:var(0x40F9), b:count(532)}, {5, 1}, target.." Oak gives the Jade Orb")
  check(b:continue(), "Continue with both catches and the Jade Orb")
  b:go(151, 87, 390)
  b:press("up")
  eq(b.p.map, 526, "Embedded Tower opens for Rayquaza")
  check(b:shown(0), target.." Rayquaza appears")
end
trade(ss, hg, 8)
trade(hg, ss, 7)
T.finish()
