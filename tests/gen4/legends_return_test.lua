-- Set SOULSILVER_ROM or HEARTGOLD_ROM before running this test.
-- Every legendary Pokémon that waits in one place, with its own script and a
-- real battle on its own map: whoever beats it or flees finds it gone, and
-- back after the next win at the League. Whoever caught it doesn't, and after
-- a defeat it is still there. The scripts of the Hall of Fame decide that
-- alone. Raikou, Entei and the roaming twin are in kanto_roamer_test.lua.
-- All maps are opened for this test. TRACE=1 lists every message.
local Johto=require("tests.gen4.support.johto")
local T=require("tests.harness").suite(Johto.label.." legendary Pokémon after the League")
local cart=Johto.open()
if not cart then return T.finish() end
local silver=cart.version=="soulsilver"
local Maps=require("src.core.game4.Maps")
for id,row in pairs(Maps.all) do Maps[id]=row end
local Index=require("src.core.game4.field.ops.Index")
local Explore=require("tests.gen4.support.explore")
local Legend=require("tests.gen4.support.legend")
local check,eq,same=T.check,T.eq,T.same

local HALL,EARTH=306,16
local ORB,BOTTLE=silver and 534 or 535,477

-- hide is the flag that keeps it away, caught the one that keeps it away for
-- good. needs are the commands its script can't do without, and more what the
-- player has done before.
local legends={
  {name="Ho-Oh",map=340,object=5,species=250,level=silver and 70 or 45,hide=578,caught=0x116,needs={774}},
  {name="Lugia",map=244,object=5,species=249,level=silver and 45 or 70,hide=579,caught=0x117,needs={774,814}},
  {name="Sudowoodo",map=40,object=4,species=185,level=20,hide=450,caught=0x169,more=function(p) p.inventory[tostring(BOTTLE)]=1 end},
  {name="the red Gyarados",map=88,object=3,species=130,level=30,hide=483,caught=0x16A},
  {name="Mewtwo",map=451,object=14,species=150,level=70,hide=773,caught=0x16B},
  {name="Articuno",map=456,object=2,species=144,level=50,hide=774,caught=0x16C},
  {name="Zapdos",map=18,object=1,species=145,level=50,hide=663,caught=0x14A},
  {name="Moltres",map=462,object=0,species=146,level=50,hide=775,caught=0x16D},
  {name="Snorlax",map=20,object=15,species=143,level=50,hide=795,caught=0x173,needs={779},
    more=function(p) p.flags[tostring(0xF9)]=true end},
  {name="Suicune",map=217,object=12,species=245,level=40,hide=782,caught=0x175,
    more=function(p) p.vars[tostring(0x4089)]=3 end},
  {name=silver and "Groudon" or "Kyogre",map=silver and 524 or 525,object=0,
    species=silver and 383 or 382,level=50,hide=silver and 720 or 721,caught=silver and 0x179 or 0x17A,
    more=function(p) p.inventory[tostring(ORB)]=1 end},
  {name="Rayquaza",map=526,object=0,species=384,level=50,hide=722,caught=0x17B},
}

-- The Hall of Fame from the door to the credits. The film and the credits
-- themselves are left out: the game ends there, and Continue starts elsewhere.
local function league(r)
  local over,p={},r.p
  local kept={[514]=Index.ops[514] or false,[163]=Index.ops[163] or false}
  for op in pairs(kept) do
    Index.ops[op]={"Show","h",run=function() if op==163 then error(over) end end}
  end
  p.map,p.x,p.z,p.y,p.travel,p.dir=HALL,8,20,nil,nil,"up"
  local _,why=pcall(r.load,r,p)
  for op,entry in pairs(kept) do Index.ops[op]=entry or nil end
  assert(why==over or tostring(why):find(tostring(over),1,true),why)
end

-- Beside it, by land or by water.
local function start(what,change)
  local r=Legend.start(cart,what.map,1,1,"up",function(p)
    p.version=cart.version
    p.flags[tostring(what.hide)]=false
    -- Use Surf first as Groudon is immune to Thunderbolt.
    if what.species==383 then p.party[1].moves={57,85,249,431} end
    if what.more then what.more(p) end
    if change then change(p) end
  end)
  -- Water for Sudowoodo.
  function r.choose() return 1 end
  local o=r.w:object(what.map,what.object)
  for _,d in ipairs({{0,1},{0,-1},{1,0},{-1,0},{0,2},{0,3}}) do
    local x,z=o.x+d[1],o.z+d[2]
    for _,travel in ipairs({false,"surf"}) do
      if r.w:canStand(what.map,x,z,nil,{travel=travel or nil}) then
        r.p.travel=nil
        r:go(what.map,x,z)
        r.p.travel=travel or nil
        return r,{x=x,z=z,travel=travel or nil}
      end
    end
  end
  error("Nowhere to stand beside "..what.name)
end

local function visit(r,what,at)
  r.p.party[1].hp=nil
  r.p.travel=nil
  r:go(what.map,at.x,at.z)
  r.p.travel=at.travel
  return r:shown(what.object)
end

-- The Poké Flute plays all the time.
local flute=Index.ops[779]
if flute then Index.ops[779]={flute[1],flute[2],run=function(s,_,to) s:set(to,true) end} end
for _,what in ipairs(legends) do
  if Legend.can(what.name,unpack(what.needs or {})) then
    for _,how in ipairs({"won","fled","caught","lost"}) do
      local label=what.name.." "..how
      local r,at=start(what)
      Legend.battle(T,r,Explore.new(r,function(map) return map==what.map end),how,what)
      eq(visit(r,what,at),how=="lost",label..": there on the next visit")
      league(r)
      local again=how~="caught"
      eq(visit(r,what,at),again,label..": there after the League")
      if again and how~="lost" then
        r:heard()
        Legend.battle(T,r,Explore.new(r,function(map) return map==what.map end),"caught",what)
        league(r)
        check(not visit(r,what,at),label..", then caught: not again")
      end
    end
  end
end
Index.ops[779]=flute

-- What the player must have done first.
local function returns(what,change)
  local r=Legend.start(cart,64,6,6,"down",function(p)
    p.version=cart.version
    p.flags[tostring(what.hide)]=true
    change(p)
  end)
  league(r)
  return not r:flag(what.hide)
end
local by={}
for _,what in ipairs(legends) do by[what.name]=what end
local function badge(p,on) if not on then p.badgeSet[tostring(EARTH-1)]=nil;p.badgeSet[EARTH-1]=nil end end
check(returns(by.Zapdos,function() end),"Zapdos comes with the Earth Badge")
check(not returns(by.Zapdos,function(p) badge(p,false) end),"and not without it")
check(returns(by.Suicune,function(p) p.vars[tostring(0x4089)]=3 end),"Suicune comes to the Burned Tower after Route 25")
for value=0,2 do
  check(not returns(by.Suicune,function(p) p.vars[tostring(0x4089)]=value end),"but not at "..value)
end
check(returns(by.Snorlax,function(p) p.flags[tostring(0xF9)]=true end),"Snorlax moves to Route 12 after Route 11")
check(not returns(by.Snorlax,function(p) p.flags[tostring(0xF9)]=nil end),"but only once it was met")

T.finish()
