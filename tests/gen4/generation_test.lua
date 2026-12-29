package.path="./?.lua;./?/init.lua;"..package.path
local Johto=require("tests.gen4.support.johto")
local T=require("tests.harness").suite(Johto.label.." generation")
local Rng=require("src.core.game4.Rng")
local Identity=require("src.core.game4.Identity")

Rng.seed(0)
T.same({Rng.next(),Rng.next(),Rng.next(),Rng.next()},{0,0xE97E,0x5271,0x31B0},"the numbers after 0")
Rng.seed(1234)
local before=Rng.state()
T.eq(Rng.random(29,29),29,"one level to choose from")
T.check(Rng.state()~=before,"still takes a number")

local words={0x1111,0x2222,0x7FFF,0x0C41}
local at=0
local id=Identity.new({member=function() return ("\0"):rep(16).."\127" end},1,function() at=at+1 return words[at] end)
T.eq(id.pid,0x22221111,"the low half comes first")
T.same(id.ivs,{31,31,31,1,2,3},"then two words of IVs")
T.eq(at,4,"four numbers in all")

local cart=Johto.open()
if not cart then return T.finish() end
love=setmetatable({},{__index=require("tests.love_stub")})
local EventMons=require("src.core.game4.EventMons")
local HeartGoldMon=require("src.save_convert.ds.HeartGoldMon")
local Mon=require("src.save_convert.ds.Mon")
local Modes=require("src.core.game4.battle.Modes")
local Profile=require("src.core.game4.Profile")
local Roster=require("src.core.game4.battle.Roster")
local SaveCheck=require("src.core.game4.SaveCheck")
local Shiny=require("src.core.game4.battle.Shiny")

local function player()
  local p=Profile.new(0,"ETHAN",cart.version)
  SaveCheck.prepare(cart,p)
  p.map=60
  return p
end

do
  local seen,different={},0
  for _=1,20 do
    local p=player()
    T.check(p.secretId>=0 and p.secretId<=65535 and p.secretId%1==0,"a new game has a hidden number")
    if not seen[p.secretId] then seen[p.secretId]=true different=different+1 end
  end
  T.check(different>10,"not always the same")
  local p=player()
  p.trainerId,p.secretId=1,nil
  T.check(Shiny.native(p,{pid=1*65536}),"a save without one keeps the colours it had")
  p.secretId=4000
  T.check(not Shiny.native(p,{pid=1*65536}) and Shiny.native(p,{pid=4001}),"a save with one counts it")
end

do
  local ivs={}
  for i=1,10 do
    local p=player()
    local mon=EventMons.starter(cart,p,155)
    ivs[table.concat(mon.ivs,",")]=true
    T.check(mon.level==5 and mon.isStarter and mon.metLocation==126 and mon.pid~=nil,"starter "..i)
  end
  local n=0
  for _ in pairs(ivs) do n=n+1 end
  T.check(n>=9,"starters differ")
end

do
  local p=player()
  p.party[1]=EventMons.starter(cart,p,155)
  Roster.prepare(cart,p)
  for seed=1,30 do
    Rng.seed(seed)
    local battle=Modes.wild(cart,p,16,5,function() end)
    battle.terrain=2
    local mon=battle.foe
    Rng.seed(seed)
    local nature=Rng.next()%25
    local pid
    repeat pid=Rng.next() pid=pid+Rng.next()*65536 until pid%25==nature
    T.eq(mon.pid,pid,"nature first, then personalities until one has it, "..seed)
    local a,b=Rng.next(),Rng.next()
    T.same(mon.ivs,{a%32,math.floor(a/32)%32,math.floor(a/1024)%32,b%32,math.floor(b/32)%32,math.floor(b/1024)%32},
      "and the IVs right after, "..seed)
    local kept=assert(Roster.keep(battle,4))
    T.eq(kept.metTerrain,2,"it remembers the grass")
    local data,raw=HeartGoldMon.pack(cart,p,kept)
    T.eq(#data,136,"a Box record")
    local again=Mon.decode(Mon.unpack(data,4),4)
    T.check(again.pid==pid and again.otId==p.secretId*65536+p.trainerId and again.terrain==2,"its numbers are written")
    T.eq(Mon.pack(Mon.encode(again)),data,"and read back the same")
    local home=HeartGoldMon.fromRaw(cart,p,raw)
    local origin=cart.version=="soulsilver" and 8 or 7
    T.eq(again.origin,origin,"native catch uses its own cartridge")
    T.eq(home.metGame,nil,"native origin stays implicit")
    raw.origin=15-origin
    local visitor=HeartGoldMon.fromRaw(cart,p,raw)
    T.eq(visitor.metGame,raw.origin,"a traded catch retains its original edition")
    T.eq(HeartGoldMon.toRaw(cart,p,visitor).origin,raw.origin,"origin survives another export")
    for _,key in ipairs({"species","pid","level","item","ball","metLocation","metLevel","metDate","metTerrain","otId","nature"}) do
      T.eq(home[key],kept[key],"after a cartridge: "..key)
    end
    T.same(home.ivs,kept.ivs,"after a cartridge: IVs")
    T.same(home.moves,kept.moves,"after a cartridge: moves")
    while #p.party>1 do table.remove(p.party) end
  end
end
T.finish()
