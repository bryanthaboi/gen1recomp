-- HEARTGOLD_ROM=/path/to/your.nds luajit tests/gen4/safari_rules_test.lua
-- What lives in the Safari Zone, how objects and days change it, Baoba's calls
-- about that, and the rules of a battle there.
local T=require("tests.harness").suite("HeartGold Safari Zone rules")
local rom=os.getenv("HEARTGOLD_ROM")
if not rom or rom=="" then T.finish();return end
local file=assert(io.open(rom,"rb"))
local cart=require("src.import.gen4.Cart").open(file:read("*a"))
file:close()
require("tests.gen4.support.regions")
local Maps=require("src.core.game4.Maps")
for id,name in pairs(Maps.region) do if name=="safari" then Maps[id]=Maps.all[id] end end
local Binary=require("src.import.gen5.Binary")
local Fled=require("src.core.game4.battle.Safari")
local Profile=require("src.core.game4.Profile")
local Roster=require("src.core.game4.battle.Roster")
local Wild=require("src.core.game4.battle.Wild")
local Zone=require("src.core.game4.safari.Zone")
local check,eq=T.check,T.eq
math.randomseed(11)

local function player(unlock)
  local p=Profile.new(0,"Ethan")
  p.party={{species=155,level=20,moves={33}}}
  Roster.prepare(cart,p)
  p.trainerId,p.map,p.x,p.z,p.dir,p.flags=12340,357,80,88,"up",p.flags or {}
  p.safari={unlock=unlock or 0,levels={},sets={{}}}
  for i=1,6 do p.safari.sets[1][i]={area=i-1,objects={}} end
  return p
end
local function names(list)
  local s={}
  for i,mon in ipairs(list) do s[i]=mon.species.."/"..mon.level end
  return table.concat(s," ")
end

-- ------- the first visit

local fresh={trainerId=1,flags={}}
local state=Zone.state(cart,fresh,function(n) eq(n,10,"ten sets") return 10 end)
eq(#state.sets[1],6,"six areas")
for i,place in ipairs(state.sets[1]) do check(place.area>=0 and place.area<12 and #place.objects==0,"area "..i) end
local before=state.sets[1]
eq(Zone.state(cart,fresh,function() error("again") end).sets[1],before,"only laid out once")
for i,at in ipairs({{33,33},{70,40},{100,63},{40,64},{64,94},{127,95}}) do eq(Zone.index(at[1],at[2]),i-1,"place "..i) end
eq(Zone.index(80,99),0,"by the entrance the first one counts")

-- ------- the lists

-- Every area, every way and every time of day has ten Pokémon.
local dex=function(s) return s>=1 and s<=493 end
for area=0,11 do
  for how=0,4 do for period=0,2 do
    local list=Zone.encounters(cart,{levels={}},{area=area,objects={}},how,period)
    local good=#list==10
    for _,mon in ipairs(list) do good=good and dex(mon.species) and mon.level>=1 and mon.level<=100 end
    check(good,"area "..area.." way "..how.." time "..period)
  end end
end
-- An object of the right type brings another Pokémon to the front, sooner the
-- longer the area has been there. All of it is read from the cartridge again.
local byType={}
for id=0,23 do local o=Zone.object(cart,id) byType[o.type]=byType[o.type] or id end
local changed=0
for area=0,11 do
  local r=Binary.reader(cart:member("a/2/3/0",area))
  local count,extra=r.u8(0),8+120
  for i=0,count-1 do
    local needs=extra+12*count+4*i
    local place={area=area,objects={}}
    for k=0,2,2 do
      if r.u8(needs+k)>0 then
        for _=1,r.u8(needs+k+1) do place.objects[#place.objects+1]={id=byType[r.u8(needs+k)],x=0,y=0,z=0} end
      end
    end
    if #place.objects<=30 then
      local list,species=Zone.encounters(cart,{levels={}},place,0,1),r.u16(extra+4*(count+i))
      local found
      for _,mon in ipairs(list) do found=found or mon.species==species end
      -- Those that ask for less come first and can fill all ten places.
      local earlier=0
      for j=0,i-1 do
        local n=extra+12*count+4*j
        local s=Zone.strength(cart,{levels={}},place)
        if s[r.u8(n)]>=r.u8(n+1) and (r.u8(n+2)==0 or s[r.u8(n+2)]>=r.u8(n+3)) then earlier=earlier+1 end
      end
      check(found or earlier>=10,"area "..area.." extra "..i)
      changed=changed+1
    end
  end
end
check(changed>40,"enough of them can be had with fresh objects: "..changed)
local one={area=0,objects={{id=0}}}
eq(Zone.strength(cart,{levels={}},one)[1],1,"new objects count once")
local last=1
for days=0,255 do
  local n=Zone.strength(cart,{levels={["0"]=days}},one)[1]
  check(n>=last and n<=7,"older areas count more: "..days)
  last=n
end
eq(last,7,"up to seven times")
eq(Zone.strength(cart,{levels={["0"]=255}},one,false)[1],1,"a friend's areas have no days")

-- ------- days

local p=player(0)
Zone.days(cart,p,3)
eq(next(p.safari.levels),nil,"without objects no day counts")
p=player(1)
Zone.days(cart,p,3)
eq(p.safari.levels["0"],3,"three days")
eq(p.safari.levels["7"],nil,"only for those that are out")
Zone.enter(cart,p,0)
Zone.days(cart,p,2)
eq(p.safari.levels["0"],3,"not while the player is inside")
Zone.leave(cart,p)
eq(p.safari.levels["0"],5,"but on the way out")
eq(p.safari.passed,nil,"once")
Zone.days(cart,p,400)
eq(p.safari.levels["0"],255,"it stops there")
-- Baoba calls when something else appears.
local called
for need=1,30 do
  p=player(4)
  p.safari.sets[1][1].objects={}
  for i=1,need do p.safari.sets[1][1].objects[i]={id=0,x=0,y=0,z=0} end
  Zone.days(cart,p,1)
  check(not p.calls or not p.calls["6"] or #p.phone.areas>0,"no call without news")
  Zone.days(cart,p,250)
  if p.calls and p.calls["6"] then called=p.phone.areas end
end
check(called and called[1]==0,"news of the Plains")

-- ------- meeting them

p=player(0)
Zone.enter(cart,p,0)
local function fixed(value) return function(n) return math.min(n,value) end end
local list=Zone.encounters(cart,p.safari,p.safari.sets[1][5],0,1)
local at=setmetatable({x=80,z=90},{__index=p})
for i=1,10 do
  local species,level=Zone.wild(cart,at,80,90,fixed(i),12,0,{},{attracted=function() end,scared=function() end,raises={}})
  eq(species.."/"..level,list[i].species.."/"..list[i].level,"slot "..i.." is as likely as the rest")
end
eq(Zone.wild(cart,at,80,90,fixed(1),12,0,{repel=list[1].level+1},{attracted=function() end,scared=function() end,raises={}}),
  nil,"Repel works")
-- From a step in the grass and from the rod, through Wild.lua.
local land=assert(Maps[357].land,"the map has encounters")
local row=Wild.table(cart,land)
local function step(context)
  context.safari=at
  local seen
  for _=1,400 do
    local ok,species=pcall(Wild.roll,cart,row,math.random,12,context)
    if not ok then return ok,species end
    seen=seen or species
  end
  return true,seen
end
local ok,species=step({lead={ability=0,level=5},turns=9})
check(ok,"a step: "..tostring(species))
if species then
  local inside
  for _,mon in ipairs(list) do inside=inside or mon.species==species end
  check(inside,"what lives in that area")
end

-- Every rod has its own list.
for rod=1,3 do
  local seen,inside=nil,true
  local list=Zone.encounters(cart,p.safari,p.safari.sets[1][5],1+rod,1)
  for _=1,200 do
    local species=Wild.fish(cart,row,math.random,12,rod,{lead={ability=0,level=5},safari=at})
    if species then
      local known
      for _,mon in ipairs(list) do known=known or mon.species==species end
      seen,inside=true,inside and known
    end
  end
  check(seen and inside,"rod "..rod)
end

-- ------- on the water

do
  local Place=require("src.core.game4.safari.Place")
  local world=require("src.core.game4.World").new(cart)
  local p=player(4)
  p.travel="surf"
  Zone.enter(cart,p,0)
  Zone.arrange(world,p)
  local seen={}
  for z=65,94 do for x=97,126 do
    local kind=world:tile(357,x,z)
    if kind<0x8000 and (kind%256==16 or kind%256==21) then
      p.x,p.z,p.y=x,z,nil
      local spots=Place.spots(world,p)
      if spots["2x2"] and not seen[kind%256] then seen[kind%256]=spots.y end
    end
  end end
  eq(seen[16],8,"room for the Fountain in a pond")
  eq(seen[21],248,"and on the sea, where a byte is too small for how low that is")
  p.safari.sets[1][6].objects={{id=10,x=3,y=seen[21],z=3}}
  local valid=Profile.fields.safari.valid
  check(valid(p.safari),"which can be saved")
end

-- ------- a battle

local function fight(species,balls)
  local p=player(0)
  Zone.enter(cart,p,0)
  p.safari.balls=balls or 30
  local b=Fled.new(cart,p,species,16,function() end)
  b.animated=false
  b:_choose()
  return b,p
end
local stages,rates=Binary.reader(cart:table("safari.catchStages")),Binary.reader(cart:table("safari.fleeRates"))
local b=fight(74)
local rate=b.foe.catchRate
eq(b.safari.grip,6,"in the middle")
eq(stages.u8(12)/stages.u8(13),1,"which changes nothing")
local function go(b,cursor,roll)
  b.random=function(low,high)
    if not low then return roll end
    if high then return low end
    -- The first is whether it flees, the next what bait or mud do.
    if low==255 then return 255 end
    return low==10 and roll or low
  end
  b.menu,b.cursor="command",cursor
  b:_select()
  for _=1,200 do
    if b.phase=="choose" or b.result then return end
    b:keypressed("z")
    b:update(0.1)
  end
end
go(b,2,5)
eq(b.safari.grip..b.safari.wary,"55","bait: harder to catch, slower to flee")
go(b,2,1)
eq(b.safari.grip..b.safari.wary,"54","one in ten only calms it")
go(b,4,5)
eq(b.safari.grip..b.safari.wary,"65","mud: the other way round")
go(b,4,1)
eq(b.safari.grip..b.safari.wary,"75","one in ten only makes it easier")
eq(b.foe.catchRate,math.floor(stages.u8(14)*rate/stages.u8(15)),"the rate at stage 7")
for _=1,9 do go(b,4,5) end
eq(b.safari.grip..b.safari.wary,"1212","never over 12")
for _=1,15 do go(b,2,5) end
eq(b.safari.grip..b.safari.wary,"00","nor below 0")
eq(Zone.balls(b.player),30,"all without a Ball")
-- It flees if a number from 0 to 254 isn't over the rate.
for _,wild in ipairs({74,113,123,129,147}) do
  local b=fight(wild)
  local flee=cart:member("a/0/0/2",wild):byte(25)
  local limit=math.floor(rates.u8(12)*flee/rates.u8(13))
  for _,roll in ipairs({limit,limit+1}) do
    if roll>=0 and roll<255 then
      local b=fight(wild)
      b.random=function(low,high) if not low then return 0 end if low==255 then return roll+1 end return high and low or low end
      b.menu,b.cursor="command",4
      b:_select()
      for _=1,200 do
        if b.phase=="choose" or b.result then break end
        b:keypressed("z")
        b:update(0.1)
      end
      eq(b.result=="fled",roll<=limit,"species "..wild.." with "..roll.." of "..limit)
    end
  end
end
-- Balls.
b=fight(74,2)
b.random=function(low,high) if not low then return 0.999 end return high or low end
b.menu,b.cursor="command",1
b:_select()
eq(Zone.balls(b.player),1,"one is thrown")
for _=1,200 do if b.phase=="choose" or b.result then break end b:keypressed("z") b:update(0.1) end
eq(b.result,nil,"it goes on")
b.menu,b.cursor="command",1
b:_select()
local out
for _=1,200 do
  if b.result then break end
  out=out or (b.message or ""):find("out of",1,true)
  b:keypressed("z")
  b:update(0.1)
end
eq(b.result,"fled","over with the last one")
check(out,"and it says why")
T.finish()
