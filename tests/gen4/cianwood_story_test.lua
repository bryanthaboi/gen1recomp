-- Set SOULSILVER_ROM or HEARTGOLD_ROM before running this test.
-- Routes 40 and 41, Cianwood City and its Gym with the real maps, scripts and
-- messages. Battles return the result a test asks for. The maps are opened
-- for this test even while the region files keep them shut.
-- TRACE=1 lists every message by bank and number.
local Johto=require("tests.gen4.support.johto")
local T=require("tests.harness").suite(Johto.label.." Cianwood story")
local cart=Johto.open()
if not cart then return T.finish() end
local silver=cart.version=="soulsilver"
local Maps=require("src.core.game4.Maps")
for id,row in pairs(Maps.all) do
  if Maps.region[id]=="olivine" or Maps.region[id]=="cianwood" then Maps[id]=row end
end
local Run=require("tests.gen4.support.field_run")
local goldenrod=require("tests.gen4.support.goldenrod_save")
local Profile=require("src.core.game4.Profile")
local Mart=require("src.core.game4.Mart")
local Gym=require("src.core.game4.CianwoodGym")
local Script=require("src.core.game4.field.Script")
local trace=os.getenv("TRACE")
local check,eq=T.check,T.eq

local date,day,weekday=os.date,20261227,1
os.date=function(format,time)
  if format=="%Y%m%d" then return tostring(day) end
  local now=date(format,time)
  if format=="*t" and not time then now.wday=weekday end
  return now
end

local CITY,GYM,PHARMACY,KIRK=75,139,233,232
local EUSINE,CHUCK,FLY,TM01,POTION=498,34,421,328,464
local CITYVAR,WIFE,SCENE42,BADGES,TAKEOVER,JASMINE=0x4076,0x4116,0x4092,0x4134,0x4077,0x40A5

-- Four Badges, the beasts awake and Surf from the Dance Theater. no lists the
-- messages answered with No.
local function start(sprite,starter,change)
  local p=goldenrod(sprite,starter)
  p.version=cart.version
  Profile.giveBadge(p,2)
  Profile.giveBadge(p,3)
  p.vars[tostring(CITYVAR)],p.vars[tostring(BADGES)],p.vars[tostring(0x4090)]=1,1,1
  p.flags["481"],p.flags["482"]=false,true
  p.map,p.x,p.z,p.dir=CITY,187,370,"down"
  if change then change(p) end
  local r
  r=Run.new(cart,p,{onMessage=function(s,b,i)
    if trace then print("",b.."/"..i,"map "..s.p.map,"event "..tostring(s.ev and s.ev.id)) end
    s.question=b.."/"..i
  end})
  r.no={}
  r.refuse=setmetatable({},{__index=function() return r.no[r.question] end})
  return r
end
local function saved(r,name) check(r:continue(),"Continue keeps everything: "..name) end
local function forget(r) r.messages={} end
-- Walk up to someone, also to the other side of a counter, and talk. A
-- trainer who sees the player first comes along and may stand in the way.
local delta={up={0,-1},down={0,1},left={-1,0},right={1,0}}
local function meet(r,map,id)
  local o=r.w:object(map,id)
  for _,far in ipairs({1,2}) do
    for _,dir in ipairs({"up","left","right","down"}) do
      local x,z=o.x-far*delta[dir][1],o.z-far*delta[dir][2]
      local seen=r.w:canStand(map,x,z) and r:reaches(map,x,z)
      if seen then
        local ok,why=pcall(r.walk,r,map,x,z)
        if o.trainer and r.p.trainers[tostring(o.trainer)] then return end
        assert(ok,why)
        local _,_,found=r.ev:ahead({map=map,x=x,z=z,dir=dir,flags=r.p.flags})
        if found==r.w:object(map,id) then return r:talk(dir) end
      end
    end
  end
  error("No way to talk to person "..id.." on map "..map)
end

-- 1. Without Surf a man keeps everyone off the beach of Route 40.
for column=0,3 do
  local r=start(column%2*97,155,function(p)
    p.vars[tostring(0x4090)]=0
    p.map,p.x,p.z=94,252+column,264
  end)
  local man=r.w:object(94,5)
  r.p.dir="down"
  r:press("down")
  check(r:at(94,252+column,264) and r.p.dir=="down" and r.messages["744/15"] and r.messages["744/16"],
    "sent back without turning around, column "..column)
  check(man.x==252 and man.z==271 and man.dir=="up","and the man walks back to his place")
  r.p.vars[tostring(0x4090)]=1
  r:press("down")
  check(r:at(94,252+column,265),"with Surf the way is free")
end

-- 2. Suicune springs past the player, then Eusine wants a battle.
for _,who in ipairs({{0,155},{97,152}}) do
  for _,result in ipairs({"won","lost"}) do
    local r=start(who[1],who[2])
    r:walk(CITY,176,335)
    local suicune,places,update,rise=r.w:object(CITY,5),{},r.ev.update,0
    check(r:shown(5) and not r:shown(6) and suicune.x==174 and suicune.z==330,"Suicune waits alone")
    r.dt=1/30
    r.ev.update=function(...)
      if not suicune.hidden then rise=math.max(rise,r.w:height(CITY,suicune.x,suicune.z)+(suicune.jump or 0)-16) end
      if (suicune.jump or 0)==0 and suicune.x%1==0 then
        local at=suicune.x..","..suicune.z
        if places[#places]~=at then places[#places+1]=at end
      end
      return update(...)
    end
    r.lose[EUSINE]=result=="lost"
    r:press("up")
    r.dt,r.ev.update=nil,nil
    eq(table.concat(places," "),"174,330 174,332 176,332 179,332 179,334 179,336 176,336 173,336 173,334 173,331 176,332 180,332 184,332 188,332",
      "each hop lands where the original's does")
    check(rise>15 and rise<=16,"they are a tile high")
    check(r.battles[EUSINE]==1 and r:var(CITYVAR)==2 and r:var(SCENE42)==1 and not r:flag(670),
      "Suicune moves on to Route 42, "..result)
    check(r:flag(481) and r:flag(482),"both have left, "..result)
    if result=="won" then
      check(r:at(CITY,178,334) and not r:shown(5) and not r:shown(6),"the player stands where the scene ends")
    else eq(r.blackouts,1,"a loss is a blackout") end
    saved(r,"after Eusine, "..result)
    r:go(CITY,176,335)
    r:press("up")
    check(r:at(CITY,176,334) and r.battles[EUSINE]==1,"the scene doesn't come back")
  end
end

-- 3. The winch, Chuck, and Fly from his wife.
local function toChuck(r) r:walk(GYM,13,11,"up") end
local function winch(r) r:walk(GYM,10,3,"up") end
for _,who in ipairs({{0,155},{97,152}}) do
  local r=start(who[1],who[2])
  toChuck(r)
  check(r.messages["574/9"] and not r.battles[CHUCK],"Chuck hears nobody under the waterfall")
  check(not Gym.isShut(r.p) and not Gym.clip(r.w,Gym.falls),"the water runs")
  r.no={["574/10"]=true}
  winch(r)
  check(r.messages["574/10"] and not r.messages["574/11"] and not Gym.isShut(r.p),"the winch is left alone")
  for id=1,4 do if not r.p.trainers[tostring(r.w:object(GYM,id).trainer)] then meet(r,GYM,id) end end
  for _,id in ipairs({156,157,159,251}) do check(r.battles[id]==1,"one battle with Black Belt "..id) end
  r.no={}
  r:walk(GYM,10,3)
  local update,ticks,far,wheel,falls=r.ev.update,0,0,{},{}
  local hush
  r.game.audio.ambient=function(_,id) hush=hush or id==false end
  r.dt=1/30
  r.ev.update=function(...)
    local answer=update(...)
    local focus=r.w.focus
    if focus then
      ticks=ticks+1
      far=math.max(far,(focus.x-r.p.x)*16+(focus.z-r.p.z)*16)
      check(focus.y==80,"the camera keeps the player's height")
      local prop,tick=Gym.clip(r.w,Gym.wheel)
      if prop then wheel[#wheel+1]=tick end
      falls[#falls+1]=select(2,Gym.clip(r.w,Gym.falls))
    end
    return answer
  end
  r:talk("up")
  r.dt,r.ev.update=nil,nil
  eq(ticks,170,"length of the scene")
  eq(far,108,"the camera goes 50 units east and 58 south")
  check(wheel[1]==0 and wheel[2]==1 and wheel[120]==119 and wheel[#wheel]==119 and #wheel==145 and #falls==145,
    "both props play their 120 pictures once and keep the last")
  check(not r.w.focus and not r.w.winch and Gym.isShut(r.p) and r:flag(0x981),"the water is off")
  check(r.sounds[1754] and r.sounds[2172] and hush,"with its sounds, and the waterfall falls silent")
  eq(select(2,Gym.clip(r.w,Gym.falls)),119,"the falls stay dry")
  check(not Gym.clip(r.w,172),"other props go their own way")
  saved(r,"the water is off")
  check(Gym.isShut(r.p) and Gym.clip(r.w,Gym.wheel)==175,"and it stays off")
  forget(r)
  r:talk("up")
  check(r.messages["574/12"] and not r.messages["574/10"],"the winch won't turn twice")
  r:walk(CITY,172,358)
  check(not r:flag(0x981) and r:var(WIFE)==0,"outside the water runs again")
  forget(r)
  toChuck(r)
  check(not Gym.isShut(r.p) and r.messages["574/9"] and not r.battles[CHUCK],"as does the Gym on the next visit")
  winch(r)
  r.lose[CHUCK]=true
  toChuck(r)
  check(r.blackouts==1 and r.battles[CHUCK]==1 and not Profile.hasBadge(r.p,4) and r:var(BADGES)==1,"a loss to Chuck")
  r.lose={}
  -- Beaten first, he makes his pupils give up.
  r:go(GYM,10,3)
  for _,id in ipairs({156,157,159,251}) do r.p.trainers[tostring(id)]=nil end
  r:talk("up")
  r:go(GYM,13,11)
  check(not Gym.isShut(r.p),"a fresh visit starts with the water on")
  r.p.vars[tostring(Gym.winch)]=1
  toChuck(r)
  check(Profile.hasBadge(r.p,4) and r.p.badges==5 and r:var(BADGES)==2 and r:var(WIFE)==1,"Storm Badge")
  check(r:count(TM01)==1 and r:flag(0xBA) and r:var(TAKEOVER)==0,"and TM01")
  for _,id in ipairs({156,157,159,251}) do check(r.p.trainers[tostring(id)],"Black Belt "..id.." gives up") end
  saved(r,"Storm Badge")
  forget(r)
  r:talk("up")
  check(r.messages["574/8"] and r:count(TM01)==1 and r.battles[CHUCK]==2,"Chuck gives nothing twice")
  local wife=r.w:object(CITY,0)
  r:walk(CITY,172,358)
  wife=r.w:object(CITY,0)
  check(r:count(FLY)==1 and r:flag(0xBB) and r:var(WIFE)==2,"HM02 from his wife")
  check(wife.x==173 and wife.z==360 and wife.dir=="up","who goes back to her place")
  check(r:var(TAKEOVER)==0 and r:var(BADGES)==2,"no call yet")
  saved(r,"HM02")
  forget(r)
  r:walk(CITY,173,361,"up")
  check(r.messages["572/5"] and r:count(FLY)==1,"only one HM02")
end

-- 4. The third Badge of the four warms up the Radio Tower, and the fourth
-- brings Elm's call as soon as Fly is handed over.
do
  local r=start(0,158,function(p) p.vars[tostring(BADGES)]=2 end)
  r:go(GYM,13,11)
  r.p.vars[tostring(Gym.winch)]=1
  toChuck(r)
  check(r:var(BADGES)==3 and r:var(TAKEOVER)==1,"the third Badge")
  r:walk(CITY,172,358)
  check(r:var(TAKEOVER)==1 and not r:flag(0x99B) and not r.messages["716/37"],"brings no call")
end
for _,sprite in ipairs({0,97}) do
  local r=start(sprite,158,function(p) p.vars[tostring(BADGES)],p.vars[tostring(TAKEOVER)]=3,1 end)
  r:go(GYM,13,11)
  r.p.vars[tostring(Gym.winch)]=1
  toChuck(r)
  check(r:var(BADGES)==4 and r:var(TAKEOVER)==1,"the fourth Badge")
  r:walk(CITY,172,358)
  check(r.messages["716/"..(sprite==97 and 38 or 37)],"Elm calls about the radio")
  check(r:var(BADGES)==5 and r:var(TAKEOVER)==2 and r:flag(0xC5) and r:flag(0x99B) and r:var(0x40F8)==2,"the takeover begins")
  saved(r,"the takeover")
end

-- 5. The Pharmacy: medicine for the Ampharos only once Jasmine has asked.
do
  local r=start(97,155)
  local stock
  r.menu=function(run,menu) stock=Mart.stock(run.p,menu.clerk);menu.onClose() end
  meet(r,PHARMACY,0)
  check(stock and r.messages["577/3"] and r:count(POTION)==0 and not r:flag(0x16F),"an ordinary shop before that")
  r.p.vars[tostring(JASMINE)]=1
  stock=nil
  r:talk("up")
  check(r:count(POTION)==1 and r:flag(0xB9) and not stock,"the SecretPotion")
  saved(r,"SecretPotion")
  r:talk("up")
  check(stock and r:count(POTION)==1,"and a shop again")
  eq(table.concat(stock," "),"17 26 25 27 28","what it sells")
  check(r.messages["435/7"] and r.messages["435/2"] and not r.messages["435/6"],"and its own words after that")
end

-- 6. Kirk lends his Shuckle.
do
  local r=start(0,152)
  local before=#r.p.party
  r.no={["576/0"]=true}
  meet(r,KIRK,0)
  eq(#r.p.party,before,"Kirk keeps Shuckle")
  r.no={}
  r:talk("up")
  local mon=r.p.party[#r.p.party]
  check(#r.p.party==before+1 and mon.species==213 and mon.level==20 and r:flag(0xBF) and r:flag(0xABD),"Shuckle on loan")
  r:talk("up")
  check(r.messages["576/6"],"not back on the same day")
  saved(r,"Shuckle on loan")
end

-- 7. Everyone else in town, the doors, and the way on.
do
  local r=start(97,158)
  for _,who in ipairs({{234,0,"578/0"},{235,0,"579/0"},{235,1,"579/2"},{235,2,"579/1"},{385,0,"580/0"},
      {236,5,"575/0"},{236,6,"575/2"},{CITY,1,"572/12"},{CITY,2,"572/13"},{CITY,3,"572/14"},{CITY,4,"572/17"},{CITY,0,"572/1"}}) do
    meet(r,who[1],who[2])
    check(r.messages[who[3]],"someone says "..who[3])
  end
  r:walk(236,8,13,"up")
  eq(r.p.spawn,5,"a blackout comes back here")
  r:walk(241,13,10)
  r:walk(CITY,187,370)
  for _,at in ipairs({{176,363,"18"},{175,359,"19"},{182,371,"20"},{179,355,"21"},{172,345,"22"}}) do
    r:walk(CITY,at[1],at[2],"up")
    check(r.messages["572/"..at[3]],"a sign says 572/"..at[3])
  end
  check(not r:reaches(342,40,21),"the cliffs wait for another day")
  check(Script.missing(cart,CITY,7) and not Script.missing(cart,CITY,7)[1],"Cameron has a script that runs")
end

-- The retired trainer in the north house recognizes this edition's wing
-- and bell, even with both sets in the Bag.
do
  local r=start(0,155)
  local wing,bell=silver and 482 or 483,silver and 503 or 474
  r.p.inventory[tostring(silver and 483 or 482)]=1
  r.p.inventory[tostring(silver and 474 or 503)]=1
  meet(r,385,0)
  check(r.messages["580/0"],"the other edition's wing and bell")
  r.p.inventory[tostring(wing)]=1
  r:talk()
  check(r.messages[silver and "580/2" or "580/1"],"the wing points to the right bell")
  r.p.inventory[tostring(bell)]=1
  r:talk()
  check(r.messages[silver and "580/4" or "580/3"],"the bell takes precedence")
end

-- 8. Monica sits on Route 40 on Mondays.
do
  local r=start(0,155,function(p) p.map,p.x,p.z=94,238,274 end)
  check(not r:shown(4),"not on a Sunday")
  weekday=2
  r:go(94,238,274,"up")
  check(r:shown(4) and r:count(244)==1 and r:flag(0xD7) and r:var(0x4094)==1,"on Monday with a Sharp Beak")
  weekday=1
end

-- 9. Swimmers see a surfer, and no one gets past a whirlpool.
do
  local r=start(0,155,function(p) p.map,p.x,p.z,p.travel=95,241,354,"surf" end)
  r:press("up")
  check(r.battles[99]==1 and r.p.travel=="surf","Matthew challenges a surfer")
  local pools,shut=0,true
  for x=192,255 do for z=320,383 do
    if (r.w:tile(95,x,z) or 0)%256==17 then
      pools=pools+1
      for dir,d in pairs({up={0,1},down={0,-1},left={1,0},right={-1,0}}) do
        if r.w:step(95,x+d[1],z+d[2],dir,155,nil,{travel="surf"}) then shut=false end
      end
    end
  end end
  check(pools==36 and shut,"the whirlpools stay shut")
  r:go(94,252,298)
  r.p.travel="surf"
  r:go(94,252,300)
end

-- 10. The sea off the eastern beach is Route 41 already.
do
  local r=start(0,158,function(p) p.party[1].moves={57};p.map,p.x,p.z=CITY,191,353 end)
  r:talk("right")
  r:press("right")
  check(r.p.travel=="surf" and r:at(95,193,353) and r.ev.map==95,"Surf from the beach to Route 41")
  r:press("left");r:press("left")
  check(not r.p.travel and r:at(CITY,191,353),"and back ashore")
  local sound="as it was"
  r.game.audio.ambient=function(_,...) sound=table.concat({...}," ") end
  local function at(map,x,z,flag)
    r.p.map,r.p.x,r.p.z,r.p.flags["2433"]=map,x,z,flag
    require("src.core.game4.field.Sound").ambient(r.game)
    return sound
  end
  eq(at(GYM,13,11),"2143 108 32","under the falls")
  eq(at(GYM,10,3),"2143 96 64","beside the winch")
  eq(at(95,247,346),"2144 96 32","at a whirlpool")
  sound="as it was"
  eq(at(GYM,13,11,true),"as it was","nothing changes in the Gym with the water off")
end

os.date=date
T.finish()
