-- HEARTGOLD_ROM=/path/to/your.nds luajit tests/gen4/vermilion_gym_test.lua
-- The bins and electric gates of Vermilion Gym, then the Gym itself with its
-- own script, map and people. The region is opened for this test only.
local T=require("tests.harness").suite("HeartGold Vermilion Gym")
local Gym=require("src.core.game4.VermilionGym")
local Profile=require("src.core.game4.Profile")
local check,eq=T.check,T.eq

-- 1. The bins, without the cartridge. pokeheartgold's sTrashCans.
local near={[0]="1 5","0 2 6","1 3 7","2 4 8","3 9","0 6 10","1 5 7 11","2 6 8 12","3 7 9 13","4 8 14",
  "5 11","6 10 12","7 11 13","8 12 14","9 13"}
for bin=0,14 do eq(table.concat(Gym.beside(bin)," "),near[bin],"beside bin "..bin) end
local firsts,pairs_={},{}
for n=1,1000 do
  local p={flags={},vars={}}
  Gym.reset(p)
  local s=p.vermilionGym
  check(Gym.valid(s) and s.open==0,"a layout with both gates on")
  -- Try the bins one by one, as a player does.
  local found
  for bin=0,14 do
    local got=Gym.search(p,bin)
    check(got==0 or got==1,"nothing opens the second gate first")
    if got==1 then check(not found,"one switch only");found=bin end
  end
  eq(found,s.first,"the first switch can be found")
  s.open=1
  local second
  for _,bin in ipairs(Gym.beside(found)) do
    local got=Gym.search(p,bin)
    check(got==2 or got==3,"the second search is right or wrong")
    if got==2 then second=bin end
  end
  eq(second,s.second,"the second switch is beside it")
  eq(Gym.search(p,found),3,"the first bin again is a mistake")
  s.open=2
  eq(Gym.search(p,n%15),4,"nothing more once both are off")
  firsts[found]=true;pairs_[found..","..second]=true
end
local kinds=0
for _ in pairs(pairs_) do kinds=kinds+1 end
for bin=0,14 do check(firsts[bin],"the first switch can be in bin "..bin) end
check(kinds==44,"every one of the 44 layouts comes up ("..kinds..")")
do
  local p={badgeSet={["10"]=true}}
  Gym.reset(p)
  check(Gym.search(p,0)==4 and Gym.off(p,199) and Gym.off(p,200),"with the Badge the gates stay off")
  p={vermilionGym={first=20,second=1,open=1}}
  check(Gym.state(p).first<=14 and Gym.state(p).open==0,"a broken state starts afresh")
  p.vermilionGym={first=1,second=2,open=1}
  check(Gym.off(p,199) and not Gym.off(p,200) and not Gym.off(p,41),"only the first gate is off")
end

local rom=os.getenv("HEARTGOLD_ROM")
if not rom or rom=="" then T.finish();return end
local Maps=require("src.core.game4.Maps")
for id,row in pairs(Maps.all) do if Maps.region[id]=="vermilion" then Maps[id]=row end end
local file=assert(io.open(rom,"rb"))
local cart=require("src.import.gen4.Cart").open(file:read("*a"))
file:close()
local Run=require("tests.gen4.support.field_run")
local Props=require("src.core.game4.Props")
local goldenrod=require("tests.gen4.support.goldenrod_save")
local GYM,CITY,CENTER=365,54,358
local SURGE,TM34,PUPILS=255,361,{232,337,396}

local date,weekday,hour=os.date,2,12
os.date=function(format,time)
  local now=date(format,time)
  if format=="*t" and not time then now.wday,now.hour=weekday,hour end
  return now
end

local function start(sprite,starter,change)
  local p=goldenrod(sprite,starter)
  for badge=0,7 do Profile.giveBadge(p,badge) end
  p.map,p.x,p.z,p.dir,p.spawn=GYM,6,21,"up",18
  p.flags["752"],p.flags["794"]=false,false
  if change then change(p) end
  return Run.new(cart,p)
end
-- The bins stand at z 13, 15 and 17 and x 2 to 10. People are searched from
-- below, as nobody can walk through them.
local function search(r,bin)
  local x,z=2+2*(bin%5),13+2*math.floor(bin/5)
  r:walk(GYM,x,z+1)
  r.messages={}
  r:talk("up")
end
local function blocked(r,z)
  for x=5,7 do if r.w:canStand(GYM,x,z) then return false end end
  return true
end
local function saved(r,name) check(r:continue(),"Continue keeps everything: "..name) end

do
  local at=cart:member("a/1/0/8",199)
  check(#at==24 and Props.clips(cart,false,199).flags==0 and #Props.clips(cart,false,199)==3
    and #Props.clips(cart,false,200)==3,"both gates crackle by themselves")
end

for _,who in ipairs({{0,155},{97,152},{0,158}}) do
  local r=start(who[1],who[2])
  for _,id in ipairs(PUPILS) do r.p.trainers[tostring(id)]=true end
  -- The Gym guide.
  r:walk(GYM,9,21,"up")
  check(r.messages["485/6"],"the guide warns of the traps")
  for _,x in ipairs({4,8}) do
    r:walk(GYM,x,21,"up")
    check(r.messages["485/13"],"the statue names the Gym")
  end
  for id=0,5 do check(not r:shown(id),"nobody sees the people in the gates") end
  -- The gates hum for whoever comes near, until both are off.
  local hums=0
  for z=5,22 do for x=1,11 do if r.w:soundplate(GYM,x,z)==15 then hums=hums+1 end end end
  check(hums>0,"plates for the hum")
  check(blocked(r,8) and blocked(r,10) and not r:reaches(GYM,6,5),"both gates are shut")
  local s=r.p.vermilionGym
  -- Continue finds the same switches.
  local text=r:save()
  check(r:continue(text) and r.p.vermilionGym.first==s.first,"Continue keeps the switches")
  s=r.p.vermilionGym
  s.first,s.second=6,7
  search(r,0)
  check(r.messages["485/8"] and not r.messages["485/9"] and s.open==0,"only trash")
  -- The first switch, timed.
  r.sounds={}
  r:walk(GYM,4,16)
  local update,ticks,at=r.ev.update,0
  r.dt=1/30
  r.ev.update=function(...)
    local answer=update(...)
    if r.messages["485/9"] and not r.game.dialog and not r.messages["485/11"] then
      ticks=ticks+1
      if s.open==1 then at=at or ticks end
    end
    return answer
  end
  r:talk("up")
  r.dt,r.ev.update=nil,nil
  check(r.messages["485/9"] and r.messages["485/11"] and s.open==1 and r.sounds[1571],"the first gate is off")
  check(at and at>=8 and at<=10,"after eight field updates ("..tostring(at)..")")
  check(blocked(r,8) and not blocked(r,10) and not r:reaches(GYM,6,5),"the second is still on")
  eq(r.w:object(GYM,3).x..r.w:object(GYM,4).x..r.w:object(GYM,5).x,"349","its people step aside")
  saved(r,"the first gate")
  s=r.p.vermilionGym
  check(s.open==1 and not blocked(r,10),"and it is still off")
  -- A wrong bin shuts it and hides the switches again.
  local rolls={3,1}
  Gym.random=function(n) local v=table.remove(rolls,1);assert(v and v<=n);return v end
  search(r,12)
  check(r.messages["485/10"] and s.open==0 and blocked(r,10) and blocked(r,8),"a wrong bin shuts the first gate")
  check(s.first==2 and s.second==1 and #rolls==0,"and moves both switches")
  eq(r.w:object(GYM,3).x..r.w:object(GYM,4).x..r.w:object(GYM,5).x,"567","its people are back")
  Gym.random=math.random
  search(r,6)
  check(r.messages["485/8"] and s.open==0,"the old switch is gone")
  search(r,2)
  check(s.open==1,"the new one opens the first gate")
  local hush
  r.game.audio.ambient=function(_,id) hush=hush or id==false end
  search(r,1)
  check(r.messages["485/9"] and r.messages["485/12"] and s.open==2 and hush,"both gates are off and silent")
  check(r:flag(0x9A6) and not blocked(r,8) and not blocked(r,10),"the way is free")
  search(r,1)
  check(r.messages["485/8"] and not r.messages["485/9"],"no switch any more")
  saved(r,"both gates")
  -- Surge wins, and next time everything starts over.
  r.lose[SURGE]=true
  for _,id in ipairs(PUPILS) do r.p.trainers[tostring(id)]=nil end
  r:walk(GYM,6,5)
  r:talk("up")
  check(r.battles[SURGE]==1 and r.blackouts==1 and r.p.map==CENTER and not Profile.hasBadge(r.p,Gym.badge),
    "a loss ends in Vermilion's Center")
  r:go(GYM,6,21,"up")
  check(r.p.vermilionGym.open==0 and blocked(r,8) and blocked(r,10) and not r:flag(0x9A6),"the gates are on again")
  -- Won.
  r.lose={}
  r:go(GYM,6,21)
  r.p.vermilionGym.first,r.p.vermilionGym.second=0,5
  search(r,0);search(r,5)
  local before=r:count(TM34)
  for _,id in ipairs(PUPILS) do r.p.trainers[tostring(id)]=nil end
  r:go(GYM,6,5)
  r.p.vermilionGym.open=2
  r:talk("up")
  check(Profile.hasBadge(r.p,Gym.badge) and r.p.badges==9 and r:var(0x4135)==1 and r:flag(794),"the Thunder Badge")
  check(r:count(TM34)==before+1 and r.messages["485/4"],"and TM34")
  for _,id in ipairs(PUPILS) do check(r.p.trainers[tostring(id)],"trainer "..id.." gives up") end
  for id=0,5 do check(not r:shown(id),"the people of the gates are gone") end
  saved(r,"the Thunder Badge")
  r.messages={}
  r:talk("up")
  check(r.messages["485/5"] and r:count(TM34)==before+1 and r.battles[SURGE]==2,"nothing twice")
  r:go(GYM,9,21,"up")
  check(r.messages["485/7"],"the guide is impressed")
  check(r.p.vermilionGym.open==2 and r:reaches(GYM,6,5),"the gates stay off")
  r:walk(GYM,4,21,"up")
  check(r.messages["485/14"],"the statue names the winner")
  r:walk(CITY,1295,320)
end

-- 2. With a full Bag the TM waits.
do
  local r=start(97,155,function(p) p.inventory[tostring(TM34)]=99 end)
  r:go(GYM,6,5)
  r:talk("up")
  check(Profile.hasBadge(r.p,Gym.badge) and not r:flag(0x181) and r:count(TM34)==99,"no room for TM34")
  local had=r.p.badges
  r.p.inventory[tostring(TM34)]=nil
  r:talk("up")
  check(r:count(TM34)==1 and r.battles[SURGE]==1 and r.p.badges==had,"he gives it later")
end

-- 3. His pupils look down their aisles.
do
  local r=start(0,155)
  r:walk(GYM,9,21)
  for _,at in ipairs({{5,14},{4,16},{9,14}}) do
    if not pcall(r.walk,r,GYM,at[1],at[2]) then break end
  end
  for _,id in ipairs(PUPILS) do check(r.battles[id]==1,"one battle with trainer "..id) end
end

-- 4. When Surge is out: once Zapdos is caught and until his number is known
-- from nine to noon, then on Fridays and Saturdays after his trade. During a
-- rematch he is in Saffron.
do
  local function here(change)
    local r=start(0,158,change)
    r:go(GYM,6,21)
    return r:shown(9)
  end
  local function after(p) Profile.giveBadge(p,10);p.flags["794"]=true;p.flags["330"]=true end
  hour=10
  check(here(),"in his Gym at ten")
  for h=8,12 do hour=h;eq(here(after),h==8 or h==12,"after Zapdos at "..h) end
  hour=12
  local function known(p) after(p);p.contacts["36"]=true end
  check(not here(known),"gone while he wants to trade")
  local function traded(p) known(p);p.flags["354"]=true end
  for day=1,7 do weekday=day;eq(here(traded),day~=6 and day~=7,"on day "..day) end
  weekday=2
  check(not here(function(p) traded(p);require("src.core.game4.Calls").seek(p,36,true) end),"gone for a rematch")
end

os.date=date
T.finish()
