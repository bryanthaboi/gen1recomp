-- HEARTGOLD_ROM=/path/to/your.nds luajit tests/gen4/blackthorn_story_test.lua
-- Blackthorn City and its Gym up to the battle with Clair, with the real maps,
-- scripts and messages. Battles return the result a test asks for. The maps
-- are opened for this test even while the region file keeps them shut. What
-- the platforms do is in blackthorn_gym_test.
-- TRACE=1 lists every message by bank and number.
local T=require("tests.harness").suite("HeartGold Blackthorn story")
local rom=os.getenv("HEARTGOLD_ROM")
if not rom then T.finish();return end
local Maps=require("src.core.game4.Maps")
for id,row in pairs(Maps.all) do if Maps.region[id]=="blackthorn" then Maps[id]=row end end
local file=assert(io.open(rom,"rb"))
local cart=require("src.import.gen4.Cart").open(file:read("*a"))
file:close()
local Run=require("tests.gen4.support.field_run")
local goldenrod=require("tests.gen4.support.goldenrod_save")
local solve=require("tests.drivers.heartgold_route.platforms")
local Profile=require("src.core.game4.Profile")
local Mart=require("src.core.game4.Mart")
local Gym=require("src.core.game4.BlackthornGym")
local trace=os.getenv("TRACE")
local check,eq=T.check,T.eq

local date,day,weekday=os.date,20261227,1
os.date=function(format,time)
  if format=="%Y%m%d" then return tostring(day) end
  local now=date(format,time)
  if format=="*t" and not time then now.wday=weekday end
  return now
end

local CITY,GYM,CENTER,MART,WEST=89,141,293,292,289
local CLAIR,TM59,SAND,ASIDE,PARTNER=35,386,237,0x4120,0x138
local START="13,75,0 9,58,1 14,32,0"
local pupils={110,111,112,117,119}
local way={N="up",S="down",W="left",E="right"}

-- Seven Badges, and the Radio Tower free again: the guard stands beside the door.
local function start(sprite,starter,change)
  local p=goldenrod(sprite,starter)
  for i=2,6 do Profile.giveBadge(p,i) end
  p.flags["512"],p.flags["513"]=true,false
  p.map,p.x,p.z,p.dir=CITY,668,152,"up"
  if change then change(p) end
  local r
  r=Run.new(cart,p,{onMessage=function(s,b,i)
    if trace then print("",b.."/"..i,"map "..s.p.map,"event "..tostring(s.ev and s.ev.id)) end
    s.question=b.."/"..i
    s.said=(s.said or "").." "..b.."/"..i
  end})
  r.no={}
  r.refuse=setmetatable({},{__index=function() return r.no[r.question] end})
  return r
end
local function forget(r) r.messages,r.said,r.sounds={},"",r.sounds end
local function beat(r) for _,id in ipairs(pupils) do r.p.trainers[tostring(id)]=true end end
local function poses(p)
  local list={}
  for i,at in ipairs(p.blackthornGym) do list[i]=at.x..","..at.z..","..at.turn end
  return table.concat(list," ")
end
-- Continue, as the title starts it.
local function saved(r,name)
  local place=r.game.place
  r.game.place=function(game) game.place=nil;return game:place(true) end
  local same=r:continue()
  r.game.place=place
  check(same,"Continue keeps everything: "..name)
end
-- Over the platforms. Someone may come along and stay in the way, so it is
-- solved again after every battle.
local function fights(r)
  local n=0
  for _,times in pairs(r.battles) do n=n+times end
  return n
end
local function cross(r,x,z)
  for _=1,20 do
    if r:at(GYM,x,z) then return r end
    local keys=assert(solve(r.w,r.p,function(a,b) return a==x and b==z end),"No way to "..x..","..z)
    local before=fights(r)
    for letter in keys:gmatch(".") do
      r:press(way[letter])
      if r.p.map~=GYM then return end
      if fights(r)~=before then break end
    end
  end
  error("Never got to "..x..","..z)
end
local delta={up={0,-1},down={0,1},left={-1,0},right={1,0}}
local function meet(r,map,id)
  local o=r.w:object(map,id)
  for _,far in ipairs({1,2}) do
    for _,dir in ipairs({"up","left","right","down"}) do
      local x,z=o.x-far*delta[dir][1],o.z-far*delta[dir][2]
      if r.w:canStand(map,x,z) and r:reaches(map,x,z) then
        assert(r:walk(map,x,z))
        local _,_,found=r.ev:ahead({map=map,x=x,z=z,dir=dir,flags=r.p.flags})
        if found==r.w:object(map,id) then return r:talk(dir) end
      end
    end
  end
  error("No way to talk to person "..id.." on map "..map)
end

-- 1. The guard before the Gym.
do
  local r=start(0,155,function(p) p.flags["512"],p.flags["513"],p.z=false,true,153 end)
  check(r:shown(0) and not r:shown(6) and not r.w:step(CITY,668,153,"up",155,nil,{y=r.p.y}),"he blocks the door")
  r:talk("up")
  eq(r.said," 629/0","and says that Clair is away")
  r=start(0,155)
  check(not r:shown(0) and r:shown(6),"later he stands beside it")
  meet(r,CITY,6)
  check(r.messages["629/1"],"and lets the player in")
  r.p.flags["209"]=true
  r:talk()
  check(r.messages["629/2"],"after Clair he says something else")
end

-- 2. The man with the sunglasses has the partner go into its Ball, once with
-- a speech and then on every visit without one.
for column=12,14 do
  local r=start(column%2*97,155)
  r:press("up")
  check(r:at(GYM,13,87),"into the Gym")
  if column~=13 then r:press(column==12 and "left" or "right") end
  for _=1,4 do r:press("up") end
  check(r:at(GYM,column,83) and r.game.follower and not r.p.recalled,"the partner walks along, column "..column)
  local man=r.w:object(GYM,6)
  local places,update={},r.ev.update
  r.dt=1/30
  r.ev.update=function(...)
    local at=man.x..","..man.z..man.dir
    if places[#places]~=at then places[#places+1]=at end
    return update(...)
  end
  r:press("up")
  r.dt,r.ev.update=nil,nil
  check(r:at(GYM,column,82) and r.said==" 631/2" and r:flag(PARTNER) and r:var(ASIDE)==1,"he walks over, column "..column)
  eq(man.x..","..man.z..man.dir,"15,82down","and back again")
  local nearest=15
  for _,at in ipairs(places) do nearest=math.min(nearest,tonumber(at:match("^[%d.]+"))) end
  eq(nearest,column+1,"he comes right up to the player")
  eq(r.p.dir,"right","who turns to him")
  check(r.p.recalled and not r.game.follower,"the partner is in its Ball")
  r:press("up")
  check(r:at(GYM,column,81) and not r.game.follower,"and stays there")
  saved(r,"without a partner")
  r:press("up")
  check(r.p.recalled and not r.game.follower,"after Continue too")
  r:press("down");r:press("down")
  eq(r.said," 631/2","he says it once in a visit")
  for _=1,4 do r:press("down") end
  if column~=13 then r:press(column==12 and "right" or "left") end
  r:press("down");r:press("down")
  if r.p.map==GYM then r:press("down") end
  check(r.p.map==CITY and not r.p.recalled,"outside it may come out")
  r:press("down")
  check(r.game.follower~=nil,"and it does")
  r:walk(CITY,668,152)
  r:press("up")
  forget(r)
  for _=1,5 do r:press("up") end
  check(r:at(GYM,13,82) and r.said=="" and r.p.recalled and not r.game.follower,"next time without a word")
end
do
  local r=start(97,152)
  r:go(GYM,14,83)
  r:press("right")
  forget(r)
  r:talk("up")
  check(r.said==" 631/0" and r.p.recalled and r:var(ASIDE)==1,"asked first, he says the same thing his way")
  r:press("left")
  r:press("up")
  eq(r.said," 631/0","and does not come over")
  r.p.flags["209"]=true
  r:go(GYM,15,83)
  r:talk("up")
  check(r.messages["631/1"] and not r.p.recalled,"after Clair he only talks")
end

-- 3. A panel gives way: the player lands beside the entrance, and every
-- platform is back where it began.
do
  local r=start(97,155)
  beat(r)
  r:go(GYM,13,87)
  cross(r,4,62)
  check(poses(r.p)~=START and r.p.recalled,"on the island")
  r:press("left")
  check(r:at(GYM,8,83) and r.p.dir=="up","through the floor")
  check(r.sounds[1585],"with a sound")
  eq(poses(r.p),START,"the platforms start over")
  check(not r.p.recalled and r:var(ASIDE)==0,"and so does the man at the entrance")
  check(not r.p.hidden and r.p.x==8,"the player can be seen again")
  saved(r,"after the fall")
end

-- 4. A trainer who sees the player on a button comes first, and the button
-- does nothing. Without him it works.
for _,beaten in ipairs({true,false}) do
  local r=start(0,155)
  beat(r)
  r:go(GYM,13,87)
  cross(r,12,76)
  local paulo=r.w:object(GYM,1)
  paulo.x,paulo.z,paulo.dir,paulo.movement=16,75,"left",0
  r.p.trainers["110"]=beaten or nil
  r:press("up")
  if beaten then
    check(r:at(GYM,7,75) and poses(r.p)=="8,75,0 9,58,1 14,32,0","the left button carries the player five tiles")
  else
    check(r:at(GYM,12,75) and r.battles[110]==1,"Ace Trainer Paulo wants a battle")
    eq(poses(r.p),START,"and nothing moves")
    r:press("down");r:press("up")
    check(r:at(GYM,7,75),"after the battle it does")
  end
end
-- During a ride nobody speaks up, but where it ends they do.
do
  local r=start(97,155)
  beat(r)
  r:go(GYM,13,87)
  cross(r,12,76)
  local paulo=r.w:object(GYM,1)
  paulo.x,paulo.z,paulo.dir,paulo.movement=7,71,"down",0
  r.p.trainers["110"]=nil
  local spoken
  local update=r.ev.update
  r.dt=1/30
  local rides,seen=0,{}
  r.ev.update=function(...)
    local ride=r.w.ride
    local answer=update(...)
    if ride then
      rides=rides+1
      seen[#seen+1]=r.p.x
      if paulo.walk or paulo.x~=7 or paulo.z~=71 then spoken=true end
    end
    return answer
  end
  r:press("up")
  r.dt,r.ev.update=nil,nil
  -- Its first update runs when the step ends, before any time has passed.
  eq(rides,17,"a push takes seventeen updates")
  check(not spoken and seen[2]==11.5 and seen[#seen]==7,"and nobody interrupts it")
  check(r:at(GYM,7,75) and r.battles[110]==1,"Paulo speaks up right after it")
end

-- 5. Clair. Before her the player can lose, afterwards her pupils give up.
for _,who in ipairs({{0,155},{97,158}}) do
  local r=start(who[1],who[2])
  r:press("up")
  cross(r,12,4)
  local fought=0
  for _,id in ipairs(pupils) do fought=fought+(r.battles[id] or 0) end
  check(fought>0,"some of her pupils were in the way: "..fought)
  saved(r,"before Clair")
  r.lose[CLAIR]=true
  forget(r)
  r:talk("up")
  check(r.messages["631/3"] and r.battles[CLAIR]==1 and r.blackouts==1,"a loss to Clair")
  check(r.p.map~=GYM and not r:flag(209) and not r.p.recalled,"changes nothing")
  r.lose={}
  for _,id in ipairs(pupils) do r.p.trainers[tostring(id)]=nil end
  r:go(GYM,13,87)
  eq(poses(r.p),START,"the way begins again")
  cross(r,12,4)
  forget(r)
  r:talk("up")
  eq(r.said," 631/3 631/4","Clair does not take it well")
  check(r:flag(209) and not Profile.hasBadge(r.p,7) and r:count(TM59)==0,
    "no Badge and no TM yet")
  for _,id in ipairs(pupils) do check(r.p.trainers[tostring(id)],"pupil "..id.." gives up") end
  check(r:flag(514) and not r:flag(515),"the guard of the Dragon's Den steps aside")
  saved(r,"after Clair")
  forget(r)
  r:talk("up")
  check(r.said==" 631/5" and r.battles[CLAIR]==2,"she sends the player to the Dragon's Den")
  -- Nobody gets back over the magma from here. The floor behind Clair's
  -- pillar gives way instead.
  cross(r,5,8)
  r:press("down")
  check(r:at(GYM,8,83),"down through the floor")
  r:walk(GYM,13,87)
  r:press("down")
  eq(r.p.map,CITY,"out again")
  check(not r:shown(1) and r:shown(7),"the other guard has moved")
  r.p.flags[tostring(0xEA)]=true
  r:go(GYM,12,4)
  forget(r)
  r:talk("up")
  check(r:count(TM59)==1 and r.said:find("631/6",1,true) and r.said:find("631/7",1,true) and r.said:find("631/9",1,true),
    "TM59 for anyone who left the Den without it")
  forget(r)
  r:talk("up")
  check(r.said==" 631/9" and r:count(TM59)==1,"only once")
end
do
  local r=start(0,152)
  local before,after=false
  for _,b in ipairs(r.ev.data.background or {}) do before=before or b end
  r:go(GYM,13,87)
  local statue
  for _,b in ipairs(r.ev.data.background) do if b.id==6 then statue=b end end
  check(statue,"there is a statue")
  r:walk(GYM,statue.x,statue.z+1,"up")
  check(r.messages["631/10"],"without Clair's Badge")
  Profile.giveBadge(r.p,7)
  r:talk("up")
  check(r.messages["631/11"],"and with it")
end

-- 6. The town.
do
  local r=start(97,158)
  for _,who in ipairs({{WEST,0,"633/0"},{WEST,1,"633/2"},{MART,2,"630/1"},{MART,3,"630/0"},
      {CENTER,0,"632/0"},{CENTER,1,"632/1"},{CENTER,2,"632/2"},{CITY,2,"629/6"},
      {CITY,3,"629/7"},{CITY,4,"629/8"},{CITY,5,"629/9"}}) do
    meet(r,who[1],who[2])
    check(r.messages[who[3]],"someone says "..who[3])
  end
  r.p.vars[tostring(0x4077)]=2
  meet(r,CITY,2)
  check(r.messages["629/5"],"during the takeover he talks about the radio")
  -- The Dragon's Den lies behind the lake.
  check(not r:reaches(CITY,672,134),"its guard can't be reached on foot")
  r:go(CITY,672,134,"up")
  check(r.messages["629/3"],"and lets nobody in")
  r.p.flags["514"],r.p.flags["515"]=true,false
  r:go(CITY,673,134,"up")
  check(r.messages["629/4"],"after Clair he stands aside")
  local stock
  r.menu=function(run,menu) stock=Mart.stock(run.p,menu.clerk);menu.onClose() end
  r:go(MART,4,6,"left")
  check(stock and #stock>8,"the first counter sells the usual")
  stock=nil
  r:go(MART,4,4,"left")
  eq(table.concat(stock or {}," "),"146 6 13","Air Mail, Net Balls and Dusk Balls at the second")
  r:walk(CENTER,8,13,"up")
  eq(r.p.spawn,11,"a blackout comes back here")
  for _,at in ipairs({{692,170,10},{666,153,11},{661,176,12},{671,134,13},{653,171,14}}) do
    forget(r)
    r:go(CITY,at[1],at[2]+1,"up")
    check(r.messages["629/"..at[3]],"a sign says 629/"..at[3])
  end
  -- Cameron's days are Sunday and Tuesday. His camera is a piece of its own.
  check(r:shown(9),"Cameron is here on Sunday")
  weekday=2
  r:go(CITY,674,177)
  check(not r:shown(9),"and not on Monday")
  weekday=1
end

-- 7. Santos, on Saturdays.
do
  local r=start(0,155)
  check(not r:shown(8),"not on a Sunday")
  weekday=7
  r:go(CITY,674,164,"up")
  check(r:shown(8) and r:count(SAND)==1 and r:flag(0xD4),"on Saturday with Soft Sand")
  weekday=1
end

os.date=date
T.finish()
