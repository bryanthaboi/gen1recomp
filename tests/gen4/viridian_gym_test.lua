-- HEARTGOLD_ROM=/path/to/your.nds luajit tests/gen4/viridian_gym_test.lua
-- Viridian Gym and its Leader, with the real maps, scripts and messages: the
-- man at the door, Blue and what comes after him, where Blue is on which day,
-- his number and the rematch in the Dojo. The maps are opened for this test
-- even while the region files keep them shut. The spinners are in spin_test.
-- TRACE=1 lists every message by bank and number.
local T=require("tests.harness").suite("HeartGold Viridian Gym")
local rom=os.getenv("HEARTGOLD_ROM")
if not rom then T.finish();return end
local Maps=require("src.core.game4.Maps")
for id,row in pairs(Maps.all) do
  local region=Maps.region[id]
  if region=="viridian" or region=="cinnabar" or region=="saffron" then Maps[id]=row end
end
local file=assert(io.open(rom,"rb"))
local cart=require("src.import.gen4.Cart").open(file:read("*a"))
file:close()
local Run=require("tests.gen4.support.field_run")
local goldenrod=require("tests.gen4.support.goldenrod_save")
local Profile=require("src.core.game4.Profile")
local Calls=require("src.core.game4.Calls")
local trace=os.getenv("TRACE")
local check,eq=T.check,T.eq

-- Days count from Sunday, 0.
local date,today,hour=os.date,1,12
os.date=function(format,time)
  local now=date(format,time)
  if format=="*t" and not time then now.wday,now.hour,now.min=today+1,hour,0 end
  return now
end

local CITY,GYM,ISLAND,HOUSE,DOJO=50,496,57,504,398
local BLUE,AGAIN,TM92,CONTACT,EARTH=261,727,419,31,15
local ASIDE,PARTNER,RED,GROOMED=0x4127,0x13A,0x40FD,0x4122
local pupils={681,682,683,684}

-- Seven Badges of Kanto and all of Johto. Blue's is the last.
local function start(change)
  local p=goldenrod(0,155)
  for i=2,14 do Profile.giveBadge(p,i) end
  p.vars[tostring(0x4135)]=7
  p.flags[tostring(0x129)],p.flags[tostring(0x128)]=true,true
  p.map,p.x,p.z,p.dir=GYM,5,47,"up"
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
local function forget(r) r.messages,r.said={},"" end
local function flag(id) return tostring(id) end
local function saved(r,name)
  local place=r.game.place
  r.game.place=function(game) game.place=nil;return game:place(true) end
  local same=r:continue()
  r.game.place=place
  check(same,"Continue keeps everything: "..name)
end

-- 1. The man with the sunglasses. He walks over once, from every column.
for _,column in ipairs({1,2,3,4,5,6,8,9}) do
  local r=start(function(p) p.x=column end)
  check(not r.p.recalled and r:var(ASIDE)==0,"the partner may come in, column "..column)
  local man=r.w:object(GYM,4)
  local reach,partner,update=nil,nil,r.ev.update
  r.dt=1/30
  r.ev.update=function(...)
    partner=partner or r.game.follower
    if not reach or math.abs(man.x-column)<math.abs(reach-column) then reach=man.x end
    return update(...)
  end
  r:press("up")
  r.dt,r.ev.update=nil,nil
  check(r:at(GYM,column,46) and r.said==" 454/8" and r:flag(PARTNER) and r:var(ASIDE)==1,"he speaks, column "..column)
  eq(math.abs(reach-column),1,"from the next tile, column "..column)
  eq(man.x..","..man.z..man.dir,"7,46down","and goes back, column "..column)
  eq(r.p.dir,column<7 and "right" or "left","the player turns to him, column "..column)
  check(partner and r.p.recalled and not r.game.follower,"the partner goes into its Ball, column "..column)
end
do
  local r=start()
  r:press("up")
  saved(r,"past the man")
  check(r.p.recalled and not r.game.follower,"the partner stays in its Ball")
  r:press("down");r:press("down")
  if r.p.map==GYM then r:press("down") end
  check(r.p.map==CITY and not r.p.recalled,"outside it may come out")
  r:go(GYM,5,47)
  forget(r)
  r:press("up")
  check(r.said=="" and r.p.recalled and not r.game.follower and r:var(ASIDE)==1,"next time without a word")
  -- Asked before the player walks past him.
  r=start(function(p) p.x=7 end)
  forget(r)
  r:talk("up")
  check(r.said==" 454/6" and r.p.recalled and r:var(ASIDE)==1 and not r:flag(PARTNER),"asked first, he says it his way")
  r.game:walk("left");r.game:updateMotion(5);r:drain()
  forget(r)
  r:press("up")
  eq(r.said,"","and does not come over")
end

-- 2. The statues at the entrance can only be read from the front. The man
-- stands before the right one, so that is never read.
do
  local r=start()
  r:go(GYM,3,46)
  forget(r)
  r:talk("up")
  eq(r.said," 454/9","the statue before Blue is beaten")
  Profile.giveBadge(r.p,EARTH)
  forget(r)
  r:talk()
  eq(r.said," 454/10","and afterwards")
  r:go(GYM,8,45)
  forget(r)
  r:talk("left")
  eq(r.said,"","nothing from the side")
end

-- 3. Blue.
do
  local r=start()
  local zapdos,man=0x2A2,0x1E3
  r:go(GYM,5,5)
  forget(r)
  r.lose[BLUE]=true
  r:talk("up")
  check(r.blackouts==1 and not Profile.hasBadge(r.p,EARTH) and r:count(TM92)==0,"a loss brings nothing")
  r.lose[BLUE]=nil
  r:go(GYM,5,5)
  for _,id in ipairs(pupils) do check(not r.p.trainers[flag(id)],"trainer "..id.." is still to be met") end
  local before={}
  for id,on in pairs(r.p.flags) do before[id]=on end
  forget(r)
  r:talk("up")
  eq(r.battles[BLUE],2,"the second battle")
  eq(r.said:match("^ 454/0 454/1 454/2 454/3")," 454/0 454/1 454/2 454/3","his words in order")
  check(r.messages["454/4"] and Profile.hasBadge(r.p,EARTH) and r:count(TM92)==1,"the Earth Badge and TM92")
  for _,id in ipairs(pupils) do check(r.p.trainers[flag(id)],"trainer "..id.." counts as beaten") end
  check(r:var(0x4135)==8 and r:var(0x4096)==1 and r:flag(0x998) and r:flag(0x97F),"what else hangs on the Badge")
  local cleared={}
  for id,on in pairs(before) do if on and not r.p.flags[id] then cleared[#cleared+1]=id end end
  check(#cleared<=1,"at most Zapdos appears, "..table.concat(cleared," "))
  forget(r)
  r:talk("up")
  check(r.said==" 454/5" and r.battles[BLUE]==2,"afterwards he only talks")
  saved(r,"with sixteen Badges")
  r:go(GYM,7,47)
  forget(r)
  r:talk("up")
  check(r.said==" 454/7" and not r.p.recalled,"the man at the door has nothing more to do")
  -- Without room for the TM he keeps it.
  r=start(function(p) p.inventory[flag(TM92)]=99 end)
  r:go(GYM,5,5)
  r:talk("up")
  check(Profile.hasBadge(r.p,EARTH) and r:count(TM92)==99 and not r.messages["454/4"],"no room for the TM")
  r.p.inventory[flag(TM92)]=nil
  forget(r)
  r:talk("up")
  check(r:count(TM92)==1 and r.said:find("454/4",1,true),"he hands it over later")
end

-- 4. Where Blue is. Fridays he is on Cinnabar once Red is beaten, and nowhere
-- but in the Dojo while a rematch is agreed.
local function where(day,red,waiting)
  today=day
  local r=start(function(p)
    p.vars[tostring(RED)]=red and 1 or 0
    Profile.giveBadge(p,EARTH)
    if waiting then p.contacts[flag(CONTACT)]=true;Calls.seek(p,CONTACT,true) end
  end)
  local gym=r:shown(5) and r:shown(0)
  eq(r:shown(5),r:shown(0),"Arabella leaves when he does, day "..day)
  r:go(ISLAND,1036,496)
  local island=r:shown(0)
  r:go(DOJO,7,12)
  return (gym and "gym " or "")..(island and "island " or "")..(r:shown(6) and "dojo" or ""),r
end
for day=0,6 do
  eq(where(day,false),"gym ","before Red, day "..day)
  eq(where(day,true),day==5 and "island " or "gym ","after Red, day "..day)
  eq(where(day,true,true),"dojo","with a rematch to come, day "..day)
end
do
  local _,r=where(5,true)
  r:go(ISLAND,1036,495)
  forget(r)
  r:talk("up")
  check(r.said:match("^ 519/"),"he has something to say on Cinnabar")
end

-- 5. His number comes from Daisy, after seven visits for tea at three.
do
  today,hour=1,15
  local r=start(function(p)
    Profile.giveBadge(p,EARTH)
    for i=#p.party,2,-1 do p.party[i]=nil end
    p.box,p.party[1].friendship={},70
  end)
  local function visit(at)
    hour=at
    r:go(HOUSE,6,7)
    forget(r)
    r:talk("up")
    return r.said
  end
  eq(visit(14)," 449/0","nothing at two")
  eq(visit(16)," 449/0","nor at four")
  for i=1,7 do
    local friendship=r.p.party[1].friendship
    eq(visit(15)," 449/1 449/3 449/4","she grooms the partner, visit "..i)
    check(r:var(GROOMED)==i and r.p.party[1].friendship>friendship,"which it likes, visit "..i)
    if i<7 then eq(visit(15)," 449/5","once a day") end
    r.p.flags[flag(0xAA8)]=nil
  end
  check(not r.p.contacts[flag(CONTACT)],"no number yet")
  r.no["449/8"]=true
  eq(visit(10)," 449/8 449/11","she offers it at any hour")
  check(not r.p.contacts[flag(CONTACT)],"no is no")
  r.no={["449/8"]=nil}
  r:talk("up")
  check(r.said:find("449/12 449/9 449/10",1,true) and r.p.contacts[flag(CONTACT)]==true,"she asks once more")
  eq(visit(10)," 449/0","and that is that")
  saved(r,"with Blue's number")

  -- 6. The rematch. He has time on Sunday nights, and only for sixteen Badges.
  local function call()
    local c=Calls.new(cart,r.p,{contact=CONTACT},r.game.dialogue)
    local event=c:next()
    while event do event=c:next(event.menu and 1 or nil) end
    local agreed=Calls.seeking(r.p,CONTACT)
    Calls.seek(r.p,CONTACT,false)
    return agreed
  end
  r:go(CITY,1040,300)
  local agreed={}
  for day=0,6 do for _,at in ipairs({8,12,21,23}) do
    today,hour=day,at
    if call() then agreed[#agreed+1]=day..":"..at end
  end end
  eq(table.concat(agreed," "),"0:21 0:23","when he agrees")
  r.p.badgeSet[tostring(3)]=nil
  r.p.badges=15
  today,hour=0,21
  check(not call(),"not with fifteen Badges")
  Profile.giveBadge(r.p,3)
  Calls.seek(r.p,CONTACT,true)
  r:go(GYM,5,5)
  check(not r:shown(5),"then he isn't in his Gym")
  r:go(DOJO,12,5,"up")
  eq(r.battles[AGAIN],1,"he waits in the Dojo")
  check(not Calls.seeking(r.p,CONTACT),"one battle for a call")
  r:go(GYM,5,5)
  check(r:shown(5),"and is back in Viridian afterwards")
end
os.date=date
T.finish()
