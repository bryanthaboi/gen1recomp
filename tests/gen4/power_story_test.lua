-- HEARTGOLD_ROM=/path/to/your.nds luajit tests/gen4/power_story_test.lua
-- The Power Plant's Machine Part with the real maps, scripts and messages:
-- Route 10, the Rocket in Cerulean Gym, Route 24 and the pool, Misty on Route
-- 25 and in her Gym, the EXPN Card, and Zapdos and Suicune afterwards. Battles
-- return the result a test asks for. The maps are opened for this test even
-- while the region files keep them shut. Everybody else who lives here is in
-- power_people_test.
-- TRACE=1 lists every message by bank and number.
local T=require("tests.harness").suite("HeartGold Power Plant story")
local rom=os.getenv("HEARTGOLD_ROM")
if not rom then T.finish();return end
local Maps=require("src.core.game4.Maps")
for id,row in pairs(Maps.all) do
  if Maps.region[id]=="lavender" or Maps.region[id]=="cerulean" then Maps[id]=row end
end
local file=assert(io.open(rom,"rb"))
local cart=require("src.import.gen4.Cart").open(file:read("*a"))
file:close()
local Index=require("src.core.game4.field.ops.Index")
local Run=require("tests.gen4.support.field_run")
local goldenrod=require("tests.gen4.support.goldenrod_save")
local Phone=require("src.core.game4.field.Phone")
local Profile=require("src.core.game4.Profile")
local Route=require("src.core.game4.field.Route")
local trace=os.getenv("TRACE")
local check,eq=T.check,T.eq
-- The Gym's music over the water belongs to ops/KantoRadio.lua.
Index.ops[814]=Index.ops[814] or {"SetFlag99A","",run=function() end}

local date,day,weekday,hour=os.date,20270104,2,12
os.date=function(format,time)
  if format=="%Y%m%d" then return tostring(day) end
  local now=date(format,time)
  if format=="*t" and not time then now.wday,now.hour=weekday,hour end
  return now
end

local ROUTE10,BROKEN,PLANT,GYM,CITY,BRIDGE,CAPE,TOWER=18,489,467,427,52,28,29,439
local PART,TM57,TM03,NUGGET=481,384,330,92
local STORY,POWER,EXPN,ZAPDOS,SUICUNE,SEEN,ENGAGED=0x120,0x118,0x11F,0x14A,0x175,0x14D,0xA4
local HALL,CALL,THIEF,DATE,WATER,BADGES=0x411B,0x411C,0x4087,0x4088,0x4089,0x4135
local GRUNT,MISTY,KEVIN
do
  -- The trainers by the scripts that fight them.
  local Binary=require("src.import.gen5.Binary")
  local function fights(bank)
    local r,list=Binary.reader(cart:member("a/0/1/2",bank)),{}
    for at=0,r.size-10 do
      if r.u16(at)==213 and r.u16(at+4)==0 and r.u16(at+6)==0 then list[#list+1]=r.u16(at+2) end
    end
    return list
  end
  GRUNT,MISTY,KEVIN=fights(215)[1],fights(760)[1],fights(216)[1]
end

local wild
local function start(sprite,starter,change)
  local p=goldenrod(sprite,starter)
  for i=2,7 do Profile.giveBadge(p,i) end
  p.flags["2404"]=true
  p.map,p.x,p.z,p.dir=ROUTE10,1423,186,"up"
  if change then change(p) end
  local r=Run.new(cart,p,{onMessage=function(s,b,i,text)
    if trace then print("",b.."/"..i,"map "..s.p.map,"event "..tostring(s.ev and s.ev.id),text:sub(1,60)) end
    s.question=b.."/"..i
    s.order=s.order or {}
    s.order[#s.order+1]=s.question
  end})
  r.no={}
  r.refuse=setmetatable({},{__index=function() return r.no[r.question] end})
  wild={result="won"}
  function r.game.startBattle(_,species,level,after)
    wild.fought={species,level}
    after(wild.result)
  end
  return r
end
local function saved(r,name) r.game.adopted=nil;check(r:continue(),"Continue keeps everything: "..name) end
local function forget(r) r.messages,r.order,r.sounds={},{},{} end
local function said(r) return table.concat(r.order or {}," ") end
-- Somebody who walks about: from whichever side is free.
local sides={{0,1,"up"},{0,-1,"down"},{1,0,"left"},{-1,0,"right"}}
local function meet(r,id)
  local o=r.w:object(r.p.map,id)
  for _=1,20 do
    for _,s in ipairs(sides) do
      if r:reaches(r.p.map,o.x+s[1],o.z+s[2]) then
        r:walk(r.p.map,o.x+s[1],o.z+s[2])
        if r:at(r.p.map,o.x+s[1],o.z+s[2]) then r:talk(s[3]);return true end
      end
    end
  end
end
local function where(o) return ("%d,%d %s"):format(o.x,o.z,o.dir) end

-- 1. Without power the door of the Plant leads to the dark hall. Its warp in
-- the map goes to the other one, so the trigger on the tile must come first.
for _,who in ipairs({{0,155},{97,152}}) do
  local r=start(who[1],who[2])
  r:press("up")
  check(r:at(ROUTE10,1423,185),"in front of the Plant")
  -- A tap on the door leads there too, and nobody rides a bicycle inside.
  local way=Route.plan(r.game,r.p,{map=ROUTE10,x=1423,z=184})
  check(not r.w:leadsOut(ROUTE10,1423,184) and way,"the door can be tapped")
  r.p.travel="bike"
  r:press("up")
  check(r:at(BROKEN,7,20) and r.p.dir=="up" and not r.p.travel,"into the hall without power")
  check(r.sounds[1538],"with the sound of a door")
  local exit=r.p.ropeExit
  check(exit and exit.map==ROUTE10 and exit.x==1423 and exit.z==185,"the Escape Rope leads out before the door")
  saved(r,"in the Plant")
  r:walk(BROKEN,12,19,"up")
  eq(said(r),"345/0","the guard, before the manager's story")
  forget(r)
  -- Nobody rings yet.
  r:walk(BROKEN,14,16)
  eq(said(r),"","no call yet")
  r:walk(BROKEN,13,7,"down")
  eq(said(r),"345/13","the manager tells his story")
  check(r:flag(STORY) and r:var(HALL)==1 and r:var(CALL)==0,"the Machine Part is gone")
  forget(r)
  r:talk("down")
  eq(said(r),"345/13","and tells it again")
  saved(r,"after the manager")
  forget(r)
  -- The call is for the guard. The player steps out of his way.
  local guard,seen=r.w:object(BROKEN,0),{}
  local update=r.ev.update
  r.dt=1/30
  r.ev.update=function(...)
    local at=where(guard)
    if seen[#seen]~=at then seen[#seen+1]=at end
    return update(...)
  end
  r:walk(BROKEN,14,15)
  r:press("down")
  r.ev.update,r.dt=nil,nil
  eq(said(r),"345/1 345/2","the phone rings at 14,16")
  eq(where(r.p),"14,15 down","one step out of the way")
  eq(where(guard),"12,18 down","the guard is back in his place")
  check(#seen>12,"after a walk to the telephone and back")
  check(r:var(HALL)==0 and r:var(CALL)==1 and not r:flag(596),"the Rocket is in Cerulean Gym")
  saved(r,"after the call")
  forget(r)
  r:walk(BROKEN,14,17)
  r:press("up")
  eq(said(r),"","it rings once")
  r:walk(BROKEN,12,19,"up")
  eq(said(r),"345/3","the guard afterwards")
  r:walk(BROKEN,7,20)
  r:press("down")
  check(r:at(ROUTE10,1423,185),"out again, past the trigger on the door's tile")
end

-- 2. Cerulean City's stories, in the order of the search.
local function hears(change)
  local r=start(0,155,function(p) p.map,p.x,p.z=CITY,1314,139;change(p) end)
  meet(r,3)
  return said(r)
end
eq(hears(function() end),"467/6","nothing happens in Cerulean")
eq(hears(function(p) p.vars[tostring(CALL)]=1 end),"467/7","somebody strange went into the Gym")
eq(hears(function(p) p.vars[tostring(CALL)]=2;p.vars[tostring(THIEF)]=1 end),"467/8","and came out")
eq(hears(function(p) p.vars[tostring(CALL)]=2;p.vars[tostring(THIEF)]=3 end),"467/9","off to the north")

-- 3. The Rocket runs into the player in the empty Gym.
for _,partner in ipairs({true,false}) do
  local r=start(97,158,function(p)
    p.map,p.x,p.z,p.vars[tostring(CALL)],p.flags["596"]=CITY,1318,136,1,false
    if not partner then p.starter=nil end
  end)
  local songs={}
  function r.game.audio.play(_,id) songs[#songs+1]=id end
  local man,far,partnerAt=nil,99,nil
  r:press("up")
  r.dt=1/30
  local update=getmetatable(r.ev).__index.update
  r.ev.update=function(...)
    man=man or r.w:object(GYM,6)
    if man.sprite and man.z then far=math.min(far,man.z) end
    return update(...)
  end
  if r.p.map~=GYM then r:press("up") end
  r.ev.update,r.dt=nil,nil
  check(r.p.map==GYM,"into the Gym")
  eq(said(r),"469/0 469/1 469/2 469/3","what the Rocket says")
  check(r:var(CALL)==2 and r:var(THIEF)==1 and r:var(DATE)==1,"he is off to Route 24")
  check(r:flag(596) and not r:flag(597) and not r:flag(598) and not r:flag(777),"others appear further north")
  check(not r:shown(6) and r:flag(595) and not r:shown(5),"the Gym is empty")
  check(r.p.x==9 and r.p.dir=="right","the player was pushed aside")
  saved(r,"in the empty Gym")
  forget(r)
  r:walk(GYM,8,22,"up")
  eq(said(r),"469/4","the statue on the left without Misty")
  forget(r)
  r:walk(GYM,12,22,"up")
  eq(said(r),"469/5","the statue on the right")
end

-- 4. The Rocket waits past the people on Route 24, whichever way the player
-- comes. Losing sends the player to a Center, and he is still there.
for _,from in ipairs({"south","north"}) do
  -- The bridge has water below, so the player walks onto it.
  local south=from=="south"
  local map,z=south and CITY or CAPE,south and 104 or 60
  local r=start(0,152,function(p)
    p.map,p.x,p.z=map,1326,z
    p.vars[tostring(CALL)],p.vars[tostring(THIEF)],p.vars[tostring(DATE)]=2,1,1
    p.flags["597"],p.flags["598"],p.flags["777"]=false,false,false
  end)
  r.p.vars[tostring(THIEF)]=0
  r:walk(BRIDGE,1326,south and 88 or 75)
  meet(r,0)
  meet(r,1)
  eq(said(r),"362/6 362/9","the two on the bridge before the Rocket sees anybody, from the "..from)
  forget(r)
  r:walk(BRIDGE,1326,south and 88 or 75)
  r.p.vars[tostring(THIEF)]=1
  -- Down the bridge, the first tile with a trigger stops the player.
  local rocket=r.w:object(BRIDGE,2)
  local dir=south and "up" or "down"
  for _=1,12 do
    r:press(dir)
    if r:var(THIEF)==2 then break end
  end
  check(r:var(THIEF)==2,"he sees the player from the "..from)
  eq(where(rocket),"1325,81 "..rocket.dir,"and runs up, from the "..from)
  saved(r,"face to face with him, from the "..from)
  rocket=r.w:object(BRIDGE,2)
  forget(r)
  meet(r,0)
  meet(r,1)
  eq(said(r),"362/4 362/7","the two while he is there, from the "..from)
  forget(r)
  r.lose[GRUNT]=true
  meet(r,2)
  check(r.blackouts==1 and r:var(THIEF)==2 and r.p.map~=BRIDGE,"beaten by him, from the "..from)
  r.lose[GRUNT]=nil
  r.p.party[1].hp=nil
  r:go(map,1326,z)
  r:walk(BRIDGE,1326,south and 88 or 75)
  eq(r:var(THIEF),1,"he takes his place again on the next visit")
  for _=1,12 do
    r:press(dir)
    if r:var(THIEF)==2 then break end
  end
  forget(r)
  meet(r,2)
  eq(said(r),"362/0 362/2 362/3","his words, from the "..from)
  check(r:var(THIEF)==3 and r:flag(597) and not r:flag(599) and not r:shown(2),"he runs, from the "..from)
  saved(r,"after the Rocket, from the "..from)
  forget(r)
  meet(r,0)
  meet(r,1)
  eq(said(r),"362/5 362/8","the two afterwards, from the "..from)
end

-- 5. The pool: two places on the water's edge hold the same thing.
for _,x in ipairs({3,4}) do
  local r=start(0,155,function(p)
    p.map,p.x,p.z=CITY,1318,134
    p.vars[tostring(CALL)],p.vars[tostring(THIEF)],p.vars[tostring(DATE)]=2,3,1
    for _,id in ipairs({598,599,777}) do p.flags[tostring(id)]=false end
  end)
  r:go(GYM,x,9)
  check(r.w:object(GYM,8).unseen and r.w:object(GYM,9).unseen,"nothing to see at the pool")
  r:talk("down")
  eq(r.order[1],"469/16","something under the water")
  check(r:count(PART)==1 and r:var(THIEF)==4 and r:flag(599),"the Machine Part, at "..x)
  check(not r:shown(8) and not r:shown(9),"and nothing more there")
  saved(r,"with the Machine Part")
end

-- 6. Misty and her friend on Route 25, from each of the three rows.
for row=40,42 do
  local r=start(row%2*97,155,function(p)
    p.map,p.x,p.z=CAPE,1416,row
    p.vars[tostring(CALL)],p.vars[tostring(THIEF)],p.vars[tostring(DATE)]=2,4,1
    for _,id in ipairs({598,599,777}) do p.flags[tostring(id)]=false end
  end)
  check(r:shown(8) and r:shown(9) and r:flag(595),"the two of them at the Cape")
  local misty,man=r.w:object(CAPE,8),r.w:object(CAPE,9)
  local update,near,far=r.ev.update,99,0
  r.dt=1/30
  r.ev.update=function(...)
    if misty.z==row then near=math.min(near,misty.x-r.p.x) end
    far=math.max(far,1421-man.x)
    return update(...)
  end
  r:walk(CAPE,1417,row)
  r:press("right")
  r.ev.update,r.dt=nil,nil
  eq(said(r),"363/0","Misty is cross, row "..row)
  check(r.sounds[1113] and r:at(CAPE,1418,row),"with music of her own, row "..row)
  eq(near,1,"she stops in front of the player, row "..row)
  check(far>=5,"he runs away, row "..row)
  check(r:var(DATE)==2 and r:flag(598) and r:flag(777) and not r:flag(595),"she is back in her Gym, row "..row)
  check(not r:shown(8) and not r:shown(9),"both have gone, row "..row)
  saved(r,"after Misty, row "..row)
  forget(r)
  r:walk(CAPE,1416,row)
  r:walk(CAPE,1418,row)
  eq(said(r),"","only once, row "..row)
end

-- 7. The part back in the Plant, with a new hall, TM57 and the power.
do
  local r=start(97,152,function(p)
    p.map,p.x,p.z,p.dir=ROUTE10,1423,185,"up"
    p.vars[tostring(CALL)],p.vars[tostring(THIEF)],p.vars[tostring(DATE)]=2,4,2
    p.flags[tostring(STORY)]=true
    p.inventory[tostring(PART)]=1
  end)
  r:press("up")
  r:walk(BROKEN,13,7,"down")
  eq(said(r),"345/14 345/15 345/16 40/25 40/89 345/17","the manager gets his part")
  check(r:at(PLANT,13,7) and r.p.dir=="down","in the Plant as it should be")
  check(r:count(PART)==0 and r:count(TM57)==1 and r:flag(POWER),"TM57 for the Machine Part")
  check(r:flag(600) and not r:flag(601) and r:flag(763) and not r:flag(764) and r:var(0x40FF)==1,
    "the Radio Tower and the Copycat follow")
  saved(r,"with power")
  forget(r)
  r:talk("down")
  eq(said(r),"344/3","he is happy")
  local tested={{12,19,"up"},{2,10,"up"},{18,13,"right"},{15,4,"up"},{18,8,"right"}}
  for _,at in ipairs(tested) do
    forget(r)
    if r:reaches(PLANT,at[1],at[2]) then r:walk(PLANT,at[1],at[2],at[3]) end
    check(#(r.order or {})==1 and r.order[1]:find("^344/"),"somebody at work at "..at[1]..","..at[2]..": "..said(r))
  end
  r:walk(PLANT,7,20)
  r:press("down")
  check(r:at(ROUTE10,1423,185),"out of the Plant")
  r:press("up")
  check(r:at(PLANT,7,20),"and into the same one")
  check(r.p.ropeExit and r.p.ropeExit.map==ROUTE10 and r.p.ropeExit.z==185,"the Escape Rope leads out before the door here too")
end

-- 8. The EXPN Card.
do
  local r=start(0,158,function(p)
    p.map,p.x,p.z,p.flags["600"],p.flags["601"]=TOWER,3,11,false,true
  end)
  check(r:shown(2) and not r:shown(5),"the manager without power")
  r:walk(TOWER,9,4,"up")
  eq(said(r),"482/3","he has no broadcasts")
  check(not r:flag(EXPN),"and no card")
  forget(r)
  r.p.flags["600"],r.p.flags["601"],r.p.flags[tostring(POWER)],r.p.flags["138"]=true,false,true,true
  r:go(TOWER,9,4,"up")
  check(r:shown(5) and not r:shown(2),"the manager with power")
  eq(said(r),"482/4 482/6 482/7","he thanks a boy")
  check(r:flag(EXPN) and r.sounds[1186],"with the EXPN Card")
  saved(r,"with the EXPN Card")
  forget(r)
  r:talk("up")
  eq(said(r),"482/7","afterwards")
end

-- 9. Misty. Any number of other Kanto Badges does, and only a player who met
-- Suicune on Route 14 is told where it went.
local function gym(change)
  return function(p)
    p.map,p.x,p.z=CITY,1318,134
    p.vars[tostring(CALL)],p.vars[tostring(THIEF)],p.vars[tostring(DATE)]=2,5,2
    p.flags["595"],p.flags["599"]=false,true
    if change then change(p) end
  end
end
for _,case in ipairs({{badges={},met=false},{badges={8,10,11,13},met=true}}) do
  local r=start(97,155,gym(function(p)
    for _,id in ipairs(case.badges) do Profile.giveBadge(p,id) end
    p.vars[tostring(BADGES)]=#case.badges
    if case.met then p.flags[tostring(SEEN)]=true end
  end))
  local name=", with "..#case.badges.." Badges of Kanto"
  r:go(GYM,13,20,"down")
  eq(said(r),"469/14","the guide"..name)
  for _,at in ipairs({{8,22},{12,22}}) do
    forget(r)
    r:walk(GYM,at[1],at[2],"up")
    eq(said(r),"469/6","a statue"..name)
  end
  forget(r)
  r:go(GYM,10,2)
  r.lose[MISTY]=true
  r:talk("up")
  check(r.blackouts==1 and not Profile.hasBadge(r.p,9) and r:var(BADGES)==#case.badges,"losing to Misty"..name)
  r.lose[MISTY]=nil
  forget(r)
  -- No room for the TM.
  r.p.inventory[tostring(TM03)]=99
  r:go(GYM,10,2,"up")
  local first=said(r)
  check(first:find("^469/8 469/9 469/10 469/11"),"the Cascade Badge: "..first)
  check(not first:find("469/12") and not r:flag(0x180),"but no room for TM03"..name)
  check(Profile.hasBadge(r.p,9) and r.sounds[1189] and r:var(BADGES)==#case.badges+1,"one more Badge"..name)
  for _,id in ipairs({297,298,676,677,678}) do check(r.p.trainers[tostring(id)],"nobody in the water challenges the player any more, "..id..name) end
  saved(r,"with the Cascade Badge"..name)
  r.p.inventory[tostring(TM03)]=nil
  forget(r)
  r:go(GYM,10,2,"up")
  check(said(r)=="40/25 40/89 469/12" and r:count(TM03)==1 and r:flag(0x180),"then TM03: "..said(r))
  forget(r)
  r:talk("up")
  eq(said(r),"469/13","and nothing more")
  forget(r)
  r:go(GYM,13,20,"down")
  r:walk(GYM,8,22,"up")
  eq(said(r),"469/15 469/7","the guide and the statue know"..name)
  check((r:var(WATER)==1)==case.met and (r:flag(673)==false)==case.met,"Suicune at the Cape or not"..name)
end

-- 10. Suicune at the Cape, with Eusine, from each row and with each ending.
local function cape(row,change)
  return start(row%2*97,158,function(p)
    p.map,p.x,p.z=CAPE,1416,row
    p.vars[tostring(CALL)],p.vars[tostring(THIEF)],p.vars[tostring(DATE)]=2,5,2
    p.vars[tostring(WATER)],p.flags["673"],p.flags[tostring(SEEN)]=1,false,true
    p.flags["684"]=false
    if change then change(p) end
  end)
end
for row=40,42 do
  for _,how in ipairs({"caught","won","fled","lost"}) do
    if row==41 or how=="caught" then
      local name=", row "..row..", "..how
      local r=cape(row)
      check(r:shown(12) and not r:shown(13) and not r:shown(14),"only Suicune"..name)
      r:walk(CAPE,1417,row)
      r:press("right")
      eq(said(r),"363/16 363/17","Eusine leaves it to the player"..name)
      check(r:at(CAPE,1421,40) and r.p.dir=="up" and r:shown(13),"next to Suicune"..name)
      check(r:var(WATER)==2 and r:flag(684),"the scene is over"..name)
      eq(where(r.w:object(CAPE,13)),"1422,40 up","and Eusine beside the player"..name)
      saved(r,"before Suicune"..name)
      forget(r)
      r:walk(CAPE,1422,41,"up")
      eq(said(r),"363/17","Eusine again"..name)
      -- Coming back, he stands there already.
      r:go(CAPE,1416,row)
      check(r:shown(14) and not r:shown(13),"Eusine on the next visit"..name)
      eq(where(r.w:object(CAPE,14)),"1422,40 up","in the same place"..name)
      r:walk(CAPE,1422,41,"up")
      forget(r)
      r:walk(CAPE,1421,38)
      wild.result=how
      r:talk("up")
      eq(table.concat({wild.fought[1],wild.fought[2]}," "),"245 40","Suicune at level 40"..name)
      if how=="lost" then
        check(r.blackouts==1 and r:var(WATER)==2 and not r:flag(673) and not r:flag(ENGAGED),"another try after a blackout"..name)
      else
        eq(said(r),how=="fled" and "363/19" or "363/18","Eusine's farewell"..name)
        check(r:flag(673) and r:var(WATER)==3 and not r:flag(ENGAGED),"Suicune has gone"..name)
        check(not r:shown(12) and not r:shown(13) and not r:shown(14),"and so has Eusine"..name)
        eq(r:flag(SUICUNE),how=="caught","kept for the Bell Tower"..name)
      end
      saved(r,"after Suicune"..name)
    end
  end
end

-- 11. Zapdos in front of the Plant.
for _,how in ipairs({"caught","won","fled","lost"}) do
  local r=start(0,152,function(p) p.map,p.x,p.z,p.flags["663"]=ROUTE10,1419,186,false end)
  check(r:shown(1),"Zapdos is there")
  r:walk(ROUTE10,1419,185)
  wild.result=how
  r:talk("up")
  eq(table.concat({wild.fought[1],wild.fought[2]}," "),"145 50","Zapdos at level 50")
  check(r.blackouts==(how=="lost" and 1 or 0) and r:flag(663)==(how~="lost") and not r:flag(ENGAGED),"gone unless it won, "..how)
  eq(r:flag(ZAPDOS),how=="caught","Lt. Surge hears of it, "..how)
  saved(r,"after Zapdos, "..how)
end

-- 12. Who is where at which hour, once the Earth Badge is won.
local function around(map,x,z,at,change)
  hour=at
  local r=start(0,155,gym(function(p)
    p.flags["595"],p.flags["612"],p.flags["717"]=false,true,true
    p.vars[tostring(WATER)]=3
    if change then change(p) end
  end))
  r:go(map,x,z)
  hour=12
  return r
end
local function earth(p) Profile.giveBadge(p,9);Profile.giveBadge(p,15) end
local function known(id) return function(p) earth(p);p.flags[tostring(ZAPDOS)]=true;p.contacts[tostring(id)]=true end end
for at=0,23 do
  local date=at==16 or at==17
  check(around(GYM,10,3,at,earth):shown(6)~=date,"Misty in her Gym at "..at)
  check(around(CAPE,1422,48,at,earth):shown(15)==date,"or at the Cape at "..at)
  date=at==14 or at==15
  check(around(GYM,10,3,at,known(29)):shown(6)~=date,"Misty in her Gym at "..at..", with her number")
  check(around(CAPE,1422,48,at,known(29)):shown(15)==date,"or at the Cape at "..at..", with her number")
  check(around(GYM,10,3,at):shown(6) and not around(CAPE,1422,48,at):shown(15),"always in her Gym before that, at "..at)
  local early=at>=9 and at<=11
  check(around(ROUTE10,1430,186,at,known(1)):shown(0)==early,"Lt. Surge in front of the Plant at "..at)
  check(not around(ROUTE10,1430,186,at,earth):shown(0),"but not before Zapdos is caught, at "..at)
end
-- Misty's number, and then her advice.
do
  hour=16
  local r=around(CAPE,1422,48,16,earth)
  r.no["363/1"],r.no["363/5"]=true,true
  meet(r,15)
  eq(said(r),"363/1 363/4","No to Misty")
  meet(r,15)
  eq(said(r),"363/1 363/4 363/5 363/4","and No again")
  r.no={}
  forget(r)
  meet(r,15)
  eq(said(r),"363/5 363/2 363/3","her number")
  check(Phone.has and Phone.has(r.p,29) or r.p.contacts["29"],"in the Pokégear")
  check(r.sounds[1206] and not r:shown(15) and r:flag(717),"and she leaves")
  saved(r,"with Misty's number")
end
for _,lead in ipairs({19,25}) do
  local r=around(ROUTE10,1430,186,9,function(p) known(1)(p);p.party[1].species=lead end)
  r.no["341/0"]=true
  meet(r,0)
  if lead==25 then
    eq(said(r),"341/0 341/3","No to Lt. Surge")
    r.no={}
    forget(r)
    meet(r,0)
    eq(said(r),"341/4 341/1 341/2","his number")
    check(r.p.contacts["36"] and not r:shown(0) and r:flag(612),"and he leaves")
    saved(r,"with Lt. Surge's number")
  else
    eq(said(r),"341/5","he wants to see a Pikachu")
  end
end
os.date=date
T.finish()
