-- HEARTGOLD_ROM=/path/to/your.nds luajit tests/gen4/saffron_test.lua
-- Saffron City with the real maps, scripts and messages: the Gym and its
-- panels, the Magnet Train both ways, the Fighting Dojo with all sixteen Gym
-- Leaders, Silph Co. with Steven, the Copycat and the rest. Battles return the
-- result the test asks for. The maps are opened for this test even while their
-- region file is shut. TRACE=1 lists every message by bank and number.
local T=require("tests.harness").suite("HeartGold Saffron City")
local rom=os.getenv("HEARTGOLD_ROM")
if not rom then T.finish();return end
local Maps=require("src.core.game4.Maps")
local mine={}
for id,row in pairs(Maps.all) do
  if Maps.region[id]=="saffron" then mine[id]=row end
  -- The panels, escalators and stations elsewhere are tried as well. The room
  -- behind Silph Co. stays as it is.
  if id~=403 then Maps[id]=row end
end
local file=assert(io.open(rom,"rb"))
local cart=require("src.import.gen4.Cart").open(file:read("*a"))
file:close()
local Calls=require("src.core.game4.Calls")
local Phone=require("src.core.game4.field.Phone")
local Profile=require("src.core.game4.Profile")
local Roster=require("src.core.game4.battle.Roster")
local Run=require("tests.gen4.support.field_run")
local Script=require("src.core.game4.field.Script")
local Scripts=require("tests.gen4.support.scripts")
local TrainRide=require("src.core.game4.TrainRide")
local World=require("src.core.game4.World")
local base=require("tests.gen4.support.goldenrod_save")
local trace=os.getenv("TRACE")
local check,eq=T.check,T.eq

local SEVEN,CITY,DOJO,PSYCHIC,STATION,ARRIVALS=15,59,398,399,400,401
local SILPH,HOUSE,ROOM,MART,GYM,LIFT=402,404,405,409,410,445
local JOHTO,JOHTO_UP,LEAVE_JOHTO,LEAVE_KANTO=197,198,519,520
local POWER,GATE,TRAIN_EAST,TRAIN_WEST=0x118,0x411D,0x411F,0x411E
local PASS,LOST_ITEM,UPGRADE,TM29,TM48=480,479,252,356,375
local STEVEN,RED=0x4130,0x40FD

local date,today,hour=os.date,{wday=4,day=20270106},12
os.date=function(format,time)
  if time then return date(format,time) end
  if format=="%Y%m%d" then return tostring(today.day) end
  if format=="*t" then
    local now=date(format)
    now.wday,now.hour,now.min=today.wday,hour,0
    return now
  end
  return date(format)
end

local function start(change,sprite)
  local p=base(sprite or 0,155)
  p.map,p.x,p.z,p.dir=CITY,1290,210,"down"
  p.badges,p.badgeSet=0,{}
  for i=0,7 do Profile.giveBadge(p,i) end
  p.flags[tostring(0x964)]=true
  if change then change(p) end
  local r
  r=Run.new(cart,p,{onMessage=function(s,b,i,text)
    if trace then print("",b.."/"..i,"map "..s.p.map,"event "..tostring(s.ev and s.ev.id),(text:gsub("%s"," "))) end
    s.question=b.."/"..i
    s.said[#s.said+1]=s.question
  end})
  r.said,r.no={},{}
  r.refuse=setmetatable({},{__index=function() return r.no[r.question] end})
  return r
end
local function forget(r) r.messages,r.said,r.sounds={},{},{} end
local function heard(r,list,name) eq(table.concat(r.said," "),list,name) end
local function saved(r,name) check(r:continue(),"Continue keeps everything: "..name) end
local function mon(species,extra)
  local m={species=species,level=30,moves={33},pp={["33"]=35}}
  for k,v in pairs(extra or {}) do m[k]=v end
  return m
end
local function party(r,list)
  r.p.party=list
  Roster.prepare(cart,r.p)
end
local empty={flags={},vars={},trainers={},map=CITY,x=0,z=0}

-- 1. Every script of these maps can run. The desks upstairs in the Pokémon
-- Center and the deliverymen are the ones of every town.
do
  local world=World.new(cart)
  local services={[10200]=true,[10201]=true,[10202]=true}
  local n=0
  for map in pairs(mine) do
    for _,s in ipairs(Scripts.of(world,cart,map)) do
      if s.id>0 and s.id<65535 and not services[s.id] and map~=407 and map~=408 then
        n=n+1
        local missing=Script.missing(cart,map,s.id)
        check(missing and not missing[1],("map %d %s, script %d misses %s"):format(map,s.what,s.id,
          tostring(missing and table.concat(missing," "))))
      end
    end
  end
  check(n>70,"scripts read: "..n)
end

-- 2. Every panel leads to its partner and back, here and in the Bell Tower.
-- So do the escalators of Celadon City and the way out of the caves at 460.
do
  local world=World.new(cart)
  world:setPlayer(empty)
  local count={}
  local function pairs_of(map,kind)
    world:allObjects(map)
    for i,a in ipairs(world.events[map].warps) do
      if world:tile(map,a.x,a.z)%256==kind then
        count[map]=(count[map] or 0)+1
        local there=world:warp(map,a.x,a.z,{y=0})
        local name=("map %d warp %d"):format(map,i-1)
        check(there,name.." can be used")
        if there then
          local b=world.events[there.map].warps[a.anchor+1]
          eq(b.map..":"..b.anchor,map..":"..i-1,name.." has a partner")
          if kind==103 then
            check(there.panel and there.x==b.x and there.z==b.z,name.." ends on it")
          else eq(math.abs(there.x-b.x)+math.abs(there.z-b.z),1,name.." ends beside it") end
        end
      end
    end
  end
  pairs_of(GYM,103)
  for _,map in ipairs({337,338,339}) do pairs_of(map,103) end
  for map=370,375 do pairs_of(map,107) end
  eq(count[GYM],30,"panels in the Gym")
  eq(count[337]+count[338]+count[339],16,"panels in the Bell Tower")
  local escalators=0
  for map=370,375 do escalators=escalators+count[map] end
  eq(escalators,10,"escalators")
  local out=world:warp(460,19,20,{y=0})
  check(out and out.map==122 and world.events[122].warps[6].map==460,"out of 460")

  -- On foot, one after the other, with the partner of every panel.
  local r=start(function(p) for _,id in ipairs({230,368,369,415}) do p.trainers[tostring(id)]=true end end)
  r:go(GYM,15,26,"up")
  local panels={}
  for _,w in ipairs(r.w.events[GYM].warps) do panels[#panels+1]={x=w.x,z=w.z,anchor=w.anchor} end
  for i=2,#panels do
    local a,b=panels[i],panels[panels[i].anchor+1]
    r:go(GYM,a.x,a.z+1,nil)
    r:press("up")
    check(r:at(GYM,b.x,b.z),("panel %d takes the player along"):format(i-1))
  end
end

-- 3. The Gym. Its four trainers look out, Sabrina gives the Badge and a TM.
do
  local r=start()
  check(r:walk(GYM,15,26),"in through the door")
  r:walk(GYM,16,24,"up")
  heard(r,"531/6","the guide")
  forget(r)
  r:walk(GYM,15,14,"up")
  check(r.battles[258]==1,"Sabrina can be reached")
  check(Profile.hasBadge(r.p,13) and r.p.badges==9,"the Marsh Badge")
  eq(r:count(TM48),1,"her TM")
  check(r:flag(0x182) and r:flag(0x998) and r:var(0x4135)==1,"her flags")
  for _,id in ipairs({230,368,369,415}) do check(r.p.trainers[tostring(id)],"trainer "..id.." is done") end
  eq(table.concat(r.said," "):match("531/.*"),table.concat(r.said," "):match("531/0.*"),"nothing else first")
  forget(r)
  r:talk("up")
  heard(r,"531/5","afterwards")
  r:go(GYM,16,24,"up")
  check(r.messages["531/7"],"the guide afterwards")
  r:go(GYM,13,24,"up")
  check(r.messages["531/9"],"her sign names the player")
  saved(r,"the Gym")
  -- A lost battle leaves everything as it was.
  r=start(function(p) for _,id in ipairs({230,368,369,415}) do p.trainers[tostring(id)]=true end end)
  r.lose[258]=true
  r:go(GYM,15,14,"up")
  check(r.blackouts==1 and not Profile.hasBadge(r.p,13),"a loss")
  -- No room for the TM: it waits.
  r=start(function(p) p.inventory[tostring(TM48)]=99 end)
  r:go(GYM,15,14,"up")
  check(Profile.hasBadge(r.p,13) and not r:flag(0x182),"no room for the TM")
  r.p.inventory[tostring(TM48)]=nil
  r:talk("up")
  eq(r:count(TM48),1,"it is there later")
  -- The spot that sends everybody back.
  r=start(function(p) for _,id in ipairs({230,368,369,415}) do p.trainers[tostring(id)]=true end end)
  r:go(GYM,12,18)
  r:press("up")
  check(r:at(GYM,15,23),"spun back to the entrance")
  -- When she is out: on Fridays, after her number is known on Mondays, and
  -- while she waits in the Dojo.
  local function away(day,badge,number,waits)
    today.wday=day+1
    local s=start(function(p)
      if badge then Profile.giveBadge(p,13) end
      if number then p.contacts["35"]=true end
      if waits then Calls.seek(p,35,true) end
    end)
    s:go(GYM,15,23)
    today.wday=4
    return not s:shown(5)
  end
  for day=0,6 do
    check(not away(day),"Sabrina is there before the battle, day "..day)
    eq(away(day,true),day==5,"with the Badge, day "..day)
    eq(away(day,true,true),day==1,"with her number, day "..day)
    check(away(day,true,true,true),"in the Dojo instead, day "..day)
  end
end

-- 4. The Magnet Train.
do
  -- Without power the attendant stands in front of the gate.
  local r=start(function(p) p.inventory[tostring(PASS)]=1 end)
  r:walk(STATION,14,18)
  check(not r:reaches(STATION,14,7) and not r:reaches(LEAVE_KANTO,20,14),"no way to the train")
  r:walk(STATION,14,10,"up")
  heard(r,"535/0","the attendant")
  -- With power, but without the Pass.
  r=start(function(p) p.flags[tostring(POWER)]=true end)
  r:walk(STATION,14,18)
  forget(r)
  r:walk(STATION,14,8)
  r:press("up")
  heard(r,"535/1 535/2","no Pass")
  check(r:at(STATION,14,9) and r:var(GATE)==0,"two steps back")
  forget(r)
  r:walk(STATION,14,8)
  r:press("up")
  heard(r,"535/3 535/2","the second time")
  check(not r:reaches(LEAVE_KANTO,20,14) or r:var(GATE)==0,"the gate stays shut")
  -- With both.
  r.p.inventory[tostring(PASS)]=1
  r:walk(STATION,14,8)
  forget(r)
  r:press("up")
  heard(r,"535/3 535/4","through the gate")
  eq(r:var(GATE)..r:var(TRAIN_EAST),"11","the train is about to leave")
  saved(r,"behind the gate")
  r:walk(STATION,3,3)
  check(r.p.map==STATION,"the player is at the stairs")
  forget(r)
  local films={}
  local begin=TrainRide.start
  TrainRide.start=function(game,way,...)
    local film=begin(game,way,...)
    films[#films+1]={way=way,ids=table.concat(film.ids," ")}
    return film
  end
  r:press("left")
  check(r.p.map==JOHTO,"Goldenrod City, on map "..r.p.map)
  eq(#films==1 and films[1].way,1,"with the film of the way west")
  eq(films[1].ids,"30 42 54","by day")
  check(r.sounds[1750] and r.sounds[1778] and r.sounds[1776] and r.sounds[1095],"its sounds")
  check(r.sounds[2142],"the bell of the station")
  check(r.messages["588/0"],"We have arrived")
  eq(r:var(TRAIN_WEST),0,"the other train is not waiting")
  saved(r,"Goldenrod station")
  -- And back, at night.
  hour=20
  r:go(LEAVE_JOHTO,11,14)
  eq(#films,1,"no train without the gate")
  r.p.vars[tostring(TRAIN_WEST)]=1
  forget(r)
  r:go(LEAVE_JOHTO,11,14)
  check(r.p.map==STATION and films[2].way==0,"Saffron City")
  eq(films[2].ids,"6 18 27","by night")
  check(r.messages["536/0"] and r.sounds[1749],"the arrival")
  eq(r:var(TRAIN_EAST),0,"and it's over")
  check(r:at(STATION,14,9),"behind the gate, at "..r.p.x..","..r.p.z)
  hour=12
  TrainRide.start=begin

  -- The pictures: which ones, and how long. Evening is night.
  local function film(way,sprite,at)
    hour=at
    local game={cart=cart,player={sprite=sprite},effects={},songs={}}
    function game.effect(_,id) game.effects[#game.effects+1]=id end
    game.audio={play=function(_,id) game.songs[#game.songs+1]=id end}
    local f=TrainRide.start(game,way)
    local ticks,n={},0
    while game.pc do
      local before=#game.effects
      f:advance()
      n=n+1
      if #game.effects>before then ticks[#ticks+1]=n end
    end
    hour=12
    return table.concat(f.ids," "),n,table.concat(ticks," "),table.concat(game.effects," "),table.concat(game.songs," ")
  end
  for _,row in ipairs({
    {0,0,12,"0 12 24"},{0,97,12,"3 15 24"},{0,0,17,"6 18 27"},{0,97,3,"9 21 27"},
    {1,0,4,"30 42 54"},{1,97,16,"33 45 54"},{1,0,22,"36 48 57"},{1,97,19,"39 51 57"},
  }) do
    local ids,length,ticks,effects,songs=film(row[1],row[2],row[3])
    eq(ids,row[4],"pictures at "..row[3])
    eq(length,618,"ticks")
    eq(ticks,"1 99 407","every shot starts with a sound")
    eq(effects,row[1]==0 and "1749 1779 1777" or "1750 1778 1776","which")
    eq(songs,"1095","and the last with a song")
  end
end

-- 5. Lt. Surge in the station.
do
  local r=start(function(p) p.contacts["36"]=true end)
  r:go(STATION,14,18)
  check(r:shown(4),"Lt. Surge, once his number is known")
  party(r,{mon(155),mon(16)})
  r.no["535/12"]=true
  r:go(STATION,19,11,"up")
  heard(r,"535/12 535/15","not now")
  forget(r)
  r.no={}
  local choice
  local menu=r.menu
  r.menu=function(self,m) m.cursor=choice;m.game=self.game;self.game.menu=nil;self.ev.value=choice-1 end
  choice=2
  r:talk("up")
  heard(r,"535/12 535/14 535/17","not a Pikachu")
  r.p.party[2]=mon(25,{level=17})
  Roster.prepare(cart,r.p)
  forget(r)
  r:talk("up")
  check(r.messages["535/16"] and r:flag(0x162),"traded")
  local got=r.p.party[2]
  check(got.species==25 and got.level==17 and got.ot and got.nickname,"his Pikachu: "..tostring(got.nickname))
  check(not r:shown(4),"he leaves")
  r:go(STATION,14,18)
  check(not r:shown(4),"for good")
  r.menu=menu
  r=start(function(p) p.contacts["36"]=true;Calls.seek(p,36,true) end)
  r:go(STATION,14,18)
  check(not r:shown(4),"not while he waits in the Dojo")
end

-- 6. The Fighting Dojo: each Leader comes at one hour of one day of the week,
-- with sixteen Badges, and goes after the battle.
local leaders={
  {18,712,0x2C0,11},{34,713,0x2BE,9},{17,714,0x2B5,1},{37,715,0x2C2,13},{32,718,0x2BC,7},{38,717,0x2C3,14},
  {39,716,0x2C4,15},{27,719,0x2B7,3},{33,720,0x2BD,8},{29,721,0x2B9,5},{36,722,0x2C1,12},{28,723,0x2B8,4},
  {26,724,0x2B6,2},{35,725,0x2BF,10},{30,726,0x2BA,6},{31,727,0x2BB,16},
}
do
  local text=require("src.core.game4.Dialogue").new(cart)
  local class={}
  for _,l in ipairs(leaders) do
    local contact,trainer,flag=l[1],l[2],l[3]
    local entry=Calls.entry(cart,contact)
    local name=text:message(720,trainer) or tostring(contact)
    local r=start(function(p) for i=8,15 do Profile.giveBadge(p,i) end;p.contacts[tostring(contact)]=true end)
    local agreed={}
    for day=0,6 do for _,at in ipairs({5,12,21}) do
      today.wday,hour=day+1,at
      Calls.seek(r.p,contact,false)
      local call=Calls.new(cart,r.p,{contact=contact},r.game.dialogue)
      local event=call:next()
      while event do event=call:next(event.menu and 1 or nil) end
      if Calls.seeking(r.p,contact) then agreed[#agreed+1]=day..":"..Calls.time(at) end
    end end
    today.wday,hour=4,12
    eq(table.concat(agreed," "),entry.day..":"..entry.time,name.." agrees once a week")
    check(not class[agreed[1]],name.." has that hour alone")
    class[agreed[1] or 0]=true
    Calls.seek(r.p,contact,false)
    r:go(DOJO,7,13)
    local id
    for _,o in ipairs(r.w:allObjects(DOJO)) do if o.flag==flag then id=o.id end end
    check(id and not r:shown(id),name.." isn't there without a call")
    Calls.seek(r.p,contact,true)
    check(Phone.rematch(cart,r.p,contact)~=0,name.." has a team")
    r:go(DOJO,7,13)
    local here={}
    for _,o in ipairs(r.w:objects(DOJO)) do here[#here+1]=o.id end
    eq(#here,2,name.." and the Karate King")
    local o=r.w:object(DOJO,id)
    check(r:walk(DOJO,o.x,o.z+1,"up"),"on the way to "..name)
    check(r.battles[trainer]==1,name.." fights with team "..trainer)
    check(not Calls.seeking(r.p,contact) and not r:shown(id),name.." goes home")
    r:go(DOJO,7,13)
    check(not r:shown(id),name.." is gone")
    -- After a loss the Leader still waits.
    Calls.seek(r.p,contact,true)
    r.lose[trainer]=true
    r:go(DOJO,o.x,o.z+1,"up")
    check(r.battles[trainer]==2 and r.blackouts==1 and Calls.seeking(r.p,contact),name.." waits after a loss")
  end
  -- Several at once, and the King himself.
  local r=start()
  for _,l in ipairs(leaders) do Calls.seek(r.p,l[1],true) end
  r:go(DOJO,7,13)
  eq(#r.w:objects(DOJO),17,"a full Dojo")
  forget(r)
  r:go(DOJO,7,5,"up")
  local first=table.concat(r.said," ")
  r.p.flags[tostring(0x10D)]=true
  forget(r)
  r:talk("up")
  check(#first>0 and first~=table.concat(r.said," "),"the Karate King: "..first.." and "..table.concat(r.said," "))
end

-- 7. Silph Co.
do
  local r=start()
  r:walk(SILPH,11,12)
  check(not r:shown(2) and r:shown(0) and r:shown(1),"the guards, no Steven")
  r:walk(SILPH,5,4,"left")
  check(r:count(UPGRADE)==1 and r:flag(0x130),"the Up-Grade")
  forget(r)
  r:talk("left")
  heard(r,"537/2","once")
  check(not r:reaches(LIFT,3,6),"the lift is out of reach without a Rotom")
  saved(r,"Silph Co.")
  -- Steven comes when Red is beaten. 0x4130 is his story.
  local function silph(stage,change)
    return start(function(p)
      p.vars[tostring(RED)],p.vars[tostring(STEVEN)]=1,stage
      if change then change(p) end
    end)
  end
  for stage,there in pairs({[0]=false,[1]=false,[2]=true,[4]=false,[5]=true,[6]=true}) do
    r=silph(stage)
    r:go(SILPH,11,12)
    eq(r:shown(2),there,"Steven at "..stage)
  end
  r=silph(2,function(p) p.vars[tostring(RED)]=0 end)
  r:go(SILPH,11,12)
  check(not r:shown(2),"not before Red")
  local steven
  local function find()
    r:go(SILPH,11,12)
    steven=r.w:object(SILPH,2)
    r:walk(SILPH,steven.x,steven.z+1)
    forget(r)
  end
  for n,species in ipairs({252,255,258}) do
    r=silph(2)
    party(r,{mon(155),mon(16)})
    find()
    r.choose=function(_,list) for i,item in ipairs(list.items) do if item.value==n-1 then return i end end end
    if n==1 then r.no["537/25"]=true else r.names.pokemon="Rocky" end
    r:talk("up")
    local got=r.p.party[3]
    check(got and got.species==species and got.level==5,"a Pokémon from Hoenn: "..species)
    eq(got.nickname,n>1 and "Rocky" or nil,"its nickname")
    check(r:flag(0x177) and r:var(STEVEN)==4 and not r:shown(2),"Steven leaves")
    saved(r,"with "..species)
    r:go(SILPH,11,12)
    check(not r:shown(2),"and is away")
  end
  r=silph(2)
  party(r,{mon(155),mon(16),mon(16),mon(16),mon(16),mon(16)})
  find()
  r.choose=function() return 1 end
  r:talk("up")
  check(#r.p.party==6 and r.messages["537/23"] and r:shown(2) and r:var(STEVEN)==3,"no room")
  table.remove(r.p.party)
  forget(r)
  r.choose=function() return 4 end
  r:talk("up")
  check(r.messages["537/24"] and r.messages["537/28"] and #r.p.party==5,"undecided")
  r:go(SILPH,11,12)
  check(r:shown(2),"he waits")
  r.choose=function() return 2 end
  r:walk(SILPH,steven.x,steven.z+1,"up")
  eq(r.p.party[6] and r.p.party[6].species,255,"the next time")
  -- Later he trades a Beldum for a Forretress.
  for _,love in ipairs({120,220}) do
    r=silph(5,function(p) p.flags[tostring(0x177)]=true end)
    party(r,{mon(155),mon(16),mon(205,{friendship=love,level=41})})
    find()
    local choice=2
    r.menu=function(self) self.game.menu=nil;self.ev.value=choice-1 end
    r:talk("up")
    heard(r,"537/7 537/9 537/11","not a Forretress")
    forget(r)
    choice=3
    r:talk("up")
    heard(r,"537/8 537/9 "..(love>=200 and "537/13" or "537/12"),"with friendship "..love)
    local got=r.p.party[3]
    check(got.species==374 and got.level==41 and r:var(STEVEN)==7 and r:flag(0x167),"the Beldum")
    check(not r:shown(2),"he leaves for good")
  end
  -- A Rotom brings the lift within reach. Its room isn't there yet, so the
  -- lift doesn't work, as for anybody whose Rotom doesn't lead.
  local before=Maps[403]
  for _,first in ipairs({true,false}) do
    r=start(function(p) p.starter=479 end)
    party(r,first and {mon(479),mon(155)} or {mon(155),mon(479)})
    r:go(SILPH,11,12)
    check(not r:shown(0) and not r:shown(1),"no guard in the way")
    forget(r)
    r:walk(SILPH,3,3)
    r:press("up")
    if not before or not first then
      eq(r.p.map,SILPH,"back in the office")
      heard(r,"539/1","the lift doesn't work")
    else eq(r.p.map,403,"up to Rotom's room") end
  end
end

-- 8. The Copycat, her doll and the Pass.
do
  for _,girl in ipairs({false,true}) do
    local r=start(nil,girl and 97 or 0)
    r:walk(HOUSE,7,8)
    r:go(ROOM,6,7,"left")
    eq(r.w:object(ROOM,3).sprite,girl and 97 or 0,"she looks like the player")
    check(r:shown(0) and not r:shown(3),"and herself again")
    heard(r,(girl and "541/1" or "541/0").." 541/2","without power")
    forget(r)
    -- The Power Plant's scene takes the doll away.
    r.p.flags[tostring(POWER)],r.p.flags[tostring(0x2FB)]=true,true
    r:go(ROOM,6,7,"left")
    heard(r,(girl and "541/4" or "541/3").." 541/5","the doll is lost")
    check(r:flag(0x119),"the search begins")
    check(not r:shown(1),"no doll yet")
    r.p.inventory[tostring(LOST_ITEM)]=1
    forget(r)
    -- The doll isn't there before she has seen it.
    local advance,early=r.game.advance
    r.game.advance=function(...)
      if r.question=="541/6" then early=early or r:shown(1) end
      return advance(...)
    end
    r:talk("left")
    r.game.advance=advance
    eq(early,false,"the doll while she speaks")
    heard(r,"541/6 40/28 40/89 541/8","the doll is back")
    check(r:count(PASS)==1 and r:count(LOST_ITEM)==0,"the Pass for it")
    check(r:shown(1) and r:var(0x40FF)==2 and r:flag(0x87),"the doll sits beside her")
    forget(r)
    r:talk("left")
    heard(r,(girl and "541/10" or "541/9").." 541/11","afterwards")
    saved(r,"the Copycat's room")
    r:go(ROOM,9,7,"up")
    check(r.messages["541/12"],"the doll that isn't one")
    forget(r)
    r:talk("up")
    heard(r,"541/13","Banette")
    r:go(HOUSE,6,8)
    r:go(CITY,1324,221)
    r:go(CITY,1293,221,"up")
    check(r.messages["529/2"],"the news in the city")
  end
end

-- 9. The rest of the town: gifts, shops, gates, signs, Cameron.
do
  local r=start()
  r:walk(PSYCHIC,9,5,"left")
  eq(r:count(TM29),1,"TM29 from Mr. Psychic")
  forget(r)
  r:talk("left")
  heard(r,"534/1","once")
  r:go(SEVEN,1263,227,"up")
  eq(r.p.taken["15:0"],true,"the item on Route 7")
  local shops={}
  r.menu=function(self,m) shops[#shops+1]=m.items and #m.items or 0;self.game.menu=nil end
  r:go(MART,4,6,"left")
  r:go(MART,4,4,"left")
  eq(#shops,2,"both counters of the Mart")
  r:walk(390,5,6)
  r:walk(493,6,6)
  for _,s in ipairs({{CITY,1321,243},{CITY,1306,235},{CITY,1292,211},{CITY,1303,211},{CITY,1323,209},
    {CITY,1330,209},{SEVEN,1260,249},{SEVEN,1261,248},{DOJO,6,3},{DOJO,8,3},{SILPH,5,3},
    {STATION,7,10},{GYM,17,24}}) do
    forget(r)
    r:go(s[1],s[2],s[3],"up")
    check(#r.said>0,("sign at %d %d,%d"):format(s[1],s[2],s[3]))
  end
  for day=0,6 do
    today.wday=day+1
    r:go(CITY,1290,212)
    eq((r:shown(8) and "a" or "")..(r:shown(9) and "b" or ""),
      (day>=1 and day<=3) and "a" or day>=5 and "b" or "","Cameron on day "..day)
  end
  today.wday=4
  -- Everybody has something to say.
  for map in pairs(mine) do
    local world=World.new(cart)
    world:setPlayer(empty)
    for _,o in ipairs(world:allObjects(map)) do
      if o.script>0 and o.script<100 and map~=DOJO and map~=GYM and map~=408 and map~=407 then
        r=start(function(p) p.flags[tostring(POWER)]=true end)
        r.menu=function(self) self.game.menu=nil;self.ev.value=255 end
        r:go(map,o.x,o.z+1)
        local person=r.w:object(map,o.id)
        if r:shown(o.id) then
          forget(r)
          r.game.world.random=function(a,b) return b or a end
          r.ev:begin(o.script,person)
          r:drain()
          check(#r.said>0 or map==MART,("person %d on map %d speaks"):format(o.id,map))
        end
      end
    end
  end
end

os.date=date
T.finish()
