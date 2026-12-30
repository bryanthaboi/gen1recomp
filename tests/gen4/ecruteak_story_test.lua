-- HEARTGOLD_ROM=/path/to/your.nds luajit tests/gen4/ecruteak_story_test.lua
-- Ecruteak City with the real maps, scripts and messages: the Burned Tower,
-- the Dance Theater and Morty. Battles return the result a test asks for.
-- TRACE=1 lists every message by bank and number.
local T=require("tests.harness").suite("HeartGold Ecruteak story")
local rom=os.getenv("HEARTGOLD_ROM")
if not rom then T.finish();return end
local file=assert(io.open(rom,"rb"))
local cart=require("src.import.gen4.Cart").open(file:read("*a"))
file:close()
local Run=require("tests.gen4.support.field_run")
local goldenrod=require("tests.gen4.support.goldenrod_save")
local Profile=require("src.core.game4.Profile")
local Gym=require("src.core.game4.EcruteakGym")
local trace=os.getenv("TRACE")
local check,eq=T.check,T.eq

-- Whitney beaten and the way past Route 36 open.
local function start(sprite,starter)
  local p=goldenrod(sprite,starter)
  Profile.giveBadge(p,2)
  for _,id in ipairs({0x85,0x89,0x8A,0x1C2,0x318}) do p.flags[tostring(id)]=true end
  p.vars[tostring(0x410A)]=2
  p.map,p.x,p.z,p.dir=78,397,185,"down"
  return Run.new(cart,p,{onMessage=function(s,b,i)
    if trace then print("",b.."/"..i,"map "..s.p.map,"event "..tostring(s.ev and s.ev.id)) end
  end})
end
local function saved(r,name) check(r:continue(),"Continue keeps everything: "..name) end

-- 1. The Burned Tower: Eusine, the rival and the three beasts.
for _,who in ipairs({{0,155,270,16},{97,152,267,17},{0,158,263,16}}) do
  local r=start(who[1],who[2])
  r:walk(78,376,184)
  r:press("up")
  check(r:at(78,376,184) and r:var(0x4079)==0,"the Gym is closed before the Burned Tower")
  saved(r,"turned away from the Gym")
  r:walk(7,19,23)
  eq(r:var(0x40A2),1,"Eusine introduces himself")
  r.lose[who[3]]=true
  r:walk(7,22,19)
  check(r.blackouts==1 and r:var(0x40A6)==0,"losing to the rival changes nothing")
  r.lose={}
  r:walk(7,22,19)
  check(r.battles[who[3]]==2 and r:var(0x40A6)==1 and not r:shown(0),"the rival leaves once beaten")
  saved(r,"after the rival")
  r:walk(217,21,who[4])
  check(r:shown(0) and r:shown(1) and r:shown(2),"the beasts sleep below")
  local suicune,update,rise=r.w:object(217,2),r.ev.update,0
  r.dt=0.05
  r.ev.update=function(...) rise=math.max(rise,suicune.jump or 0);return update(...) end
  r:press("left")
  r.dt,r.ev.update=nil,nil
  check(rise>14,"they leap away")
  check(not r:shown(0) and not r:shown(1) and not r:shown(2) and not r:shown(3),"the beasts are gone, and Eusine after them")
  check(r:var(0x40A1)==1 and r:var(0x4079)==2,"the scene is over")
  local a,b=r.p.roamers["0"],r.p.roamers["1"]
  check(a.species==243 and b.species==244 and a.level==40 and b.level==40 and a.active and b.active and a.hp>0,"Raikou and Entei roam")
  saved(r,"after the beasts")
  r:walk(7,22,17)
  r:walk(217,20,who[4])
  check(r.p.roamers["0"].pid==a.pid and not r:shown(0),"the scene doesn't come back")
  r:walk(80,16,52)
  check(r:var(0x4079)==2,"the Gym is open")
end

-- 2. The Dance Theater and HM03.
do
  local r=start(97,155)
  local seen
  local place=r.w
  r:walk(78,397,174)
  r.dt=0.05
  local update=r.ev.update
  r.ev.update=function(...)
    if place.focus then seen=math.min(seen or 99,place.focus.z) end
    return update(...)
  end
  r:press("up")
  r.dt,r.ev.update=nil,nil
  check(r:var(0x410C)==1 and seen and seen<9 and not place.focus,"the camera shows the stage and comes back")
  saved(r,"after the first scene")
  r.lose[601]=true
  r:walk(86,7,7,"up")
  check(r.blackouts==1 and r:var(0x410C)==1,"a loss to the Rocket")
  r.lose={}
  r:walk(86,7,7,"up")
  check(r:var(0x410C)==2 and not r:shown(9) and not r:shown(12),"the Rocket flees")
  saved(r,"after the Rocket")
  r:walk(86,3,8)
  check(r:count(422)==1 and r:flag(0xA2) and r:var(0x410C)==3,"HM03")
  saved(r,"HM03")
  r:walk(86,11,8)
  check(r:count(422)==1,"only one HM03")
end

-- 3. The Gym's hidden floor, its candles and Morty.
do
  local r=start(0,158)
  r.p.vars[tostring(0x4079)]=2
  r.p.flags[tostring(0x247)]=true -- set along with it by the beasts' scene
  r:go(80,16,52)
  r:walk(80,16,45)
  r:press("right")
  check(r:at(80,16,49),"off the path the floor lets go")
  r:walk(80,16,40,nil,true)
  -- Scene draws what Gym.light returns for each trainer.
  local sizes,update={},r.ev.update
  check(Gym.light(r.w,2)==1,"the first light burns")
  r.dt=0.02
  r.ev.update=function(...)
    local size=Gym.light(r.w,2) or 0
    if sizes[#sizes]~=size then sizes[#sizes+1]=size end
    return update(...)
  end
  r:walk(80,16,39,"right",true)
  r.dt,r.ev.update=nil,nil
  T.same(sizes,{1,1/2,1/3,1/4,0},"it shrinks once its owner is beaten")
  check(r.battles[494]==1 and not Gym.light(r.w,2),"and stays out")
  saved(r,"between two candles")
  check(not Gym.light(r.w,2) and Gym.light(r.w,3)==1,"the lights stay as they were")
  for _,id in ipairs({46,89,493}) do r.p.trainers[tostring(id)]=true end
  r.lose[31]=true
  r:walk(80,10,9,"up",true)
  check(r.blackouts==1 and not Profile.hasBadge(r.p,3),"a loss to Morty")
  r.lose={}
  r:go(80,16,52)
  check(Gym.light(r.w,2)==1,"the lights are back on the next visit")
  r:walk(80,10,9,"up",true)
  check(Profile.hasBadge(r.p,3) and r.p.badges==4 and r:count(357)==1 and r:flag(0xA6),"Fog Badge and TM30")
  saved(r,"Fog Badge")
  r:talk("up")
  check(r.battles[31]==2 and r:count(357)==1 and r.p.badges==4,"Morty gives nothing twice")
  r:walk(78,376,185)
  saved(r,"outside the Gym")
end

-- 4. The Pokémon Center and the Dowsing Machine.
do
  local r=start(0,152)
  r:walk(81,8,13)
  eq(r.p.spawn,8,"a blackout comes back here")
  r:walk(84,5,6,"up")
  check(r:count(471)==1,"Dowsing Machine")
  r:talk("up")
  eq(r:count(471),1,"only one Dowsing Machine")
  saved(r,"Dowsing Machine")
end

T.finish()
