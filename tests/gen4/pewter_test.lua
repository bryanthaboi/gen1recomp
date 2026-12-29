-- Set SOULSILVER_ROM or HEARTGOLD_ROM before running this test.
-- From Diglett's Cave to Pewter City and Mt. Moon with the real maps, scripts
-- and messages: every person, sign and item, then the scenes one by one.
-- Battles return the result a test asks for. The maps are opened for this
-- test even while the region file keeps them shut. TRACE=1 lists messages.
local Johto=require("tests.gen4.support.johto")
local T=require("tests.harness").suite(Johto.label.." Pewter and Mt. Moon")
local cart=Johto.open()
if not cart then return T.finish() end
local silver=cart.version=="soulsilver"
local Maps=require("src.core.game4.Maps")
local mine={}
for id,row in pairs(Maps.all) do if Maps.region[id]=="pewter" then Maps[id]=row;mine[#mine+1]=id end end
table.sort(mine)
local Index=require("src.core.game4.field.ops.Index")
-- Whether the twin was caught, 588, comes with the roaming Pokémon. Until then
-- the battle with it can't be tested.
local waiting=not Index.ops[588]
local Run=require("tests.gen4.support.field_run")
local Scripts=require("tests.gen4.support.scripts")
local Script=require("src.core.game4.field.Script")
local HiddenItems=require("src.core.game4.field.HiddenItems")
local Inventory=require("src.core.game4.Inventory")
local Mart=require("src.core.game4.Mart")
local Profile=require("src.core.game4.Profile")
local Roster=require("src.core.game4.battle.Roster")
local goldenrod=require("tests.gen4.support.goldenrod_save")
local trace=os.getenv("TRACE")
local check,eq=T.check,T.eq

-- The clock: weekday 0 is Sunday.
local date,day,weekday,hour=os.date,20270301,3,12
os.date=function(format,time)
  if format=="%Y%m%d" and not time then return tostring(day) end
  local now=date(format,time)
  if format=="*t" and not time then now.wday,now.hour,now.min=weekday+1,hour,0 end
  return now
end

local R2EAST,R2,R2HOUSE,GATE,FOREST=414,10,417,418,147
local CITY,MUSEUM,GYM,MART,CENTER,R3,MOON,CAVE,SQUARE,DANCE,SHOP=51,471,473,474,475,11,107,448,449,513,518
local CARBOS,ELIXIR,DIREHIT,BLUEFLUTE,LEAFSTONE,TM77,GLASSES,BIGROOT=48,40,56,65,85,404,267,296
local BROCKPHONE,DENRIVAL,BIRD,SISTERS="33",0x2E0,silver and 578 or 579,silver and 580 or 581
local CRIES=6
local BROCK,WING,SACREDASH,NUGGET,MOONSTONE,TM80=253,silver and 483 or 482,44,92,81,407

local function start(change,starter,sprite)
  local p=goldenrod(sprite or 0,starter or 155)
  p.version=cart.version
  for i=2,7 do Profile.giveBadge(p,i) end
  p.flags["2404"]=true -- champion
  p.map,p.x,p.z,p.dir=R2EAST,1048,138,"down"
  if change then change(p) end
  local r
  r=Run.new(cart,p,{onMessage=function(s,b,i,text)
    if trace then print("",b.."/"..i,"map "..s.p.map,text) end
    s.question=b.."/"..i
    s.said=(s.said or "").." "..b.."/"..i
  end})
  local say=r.game.say
  r.game.say=function(game,text,...)
    if trace then print("","says",(tostring(text):gsub("%s"," "))) end
    r.texts[#r.texts+1]=text
    return say(game,text,...)
  end
  r.no,r.texts={},{}
  r.refuse=setmetatable({},{__index=function() return r.no[r.question] end})
  r.menu=function(run,menu)
    if menu.clerk or menu.actions then run.stock=Mart.stock(run.p,menu.clerk);return menu.onClose() end
    menu.cursor=run.pick
    menu:keypressed("z")
  end
  return r
end
local function said(r,want,what) eq(r.said or "",want,what);r.said="" end
local function saved(r,name)
  for _=1,20 do if r.game.motion then r.game:updateMotion(5);r:drain() end end
  local place=r.game.place
  r.game.place=function(game) game.place=nil;return game:place(true) end
  local same=r:continue()
  r.game.place=place
  check(same,"Continue keeps everything: "..name)
end
local delta={up={0,-1},down={0,1},left={-1,0},right={1,0}}
-- Puts the player before somebody or something and has them talk.
local function before(r,map,x,z,only)
  for _,far in ipairs({1,2}) do for _,dir in ipairs(only and {only} or {"up","left","right","down"}) do
    local a,b=x-far*delta[dir][1],z-far*delta[dir][2]
    if r.w:canStand(map,a,b) then
      local _,_,found=r.ev:ahead({map=map,x=a,z=b,dir=dir,flags=r.p.flags,vars=r.p.vars})
      if found and (found.x==nil or found.x==x and found.z==z) then
        r.p.x,r.p.z,r.p.dir,r.p.y=a,b,dir,nil
        r.game.follower=nil
        return dir
      end
    end
  end end
end
local function meet(r,map,id)
  if r.p.map~=map then r:go(map,r.p.x,r.p.z) end
  local o=r.w:object(map,id)
  local dir=assert(before(r,map,o.x,o.z),"No way to talk to person "..id.." on map "..map)
  r.said,r.texts="",{}
  return r:talk(dir)
end

-- 1. No script of these maps asks for a command the port doesn't have.
do
  local r=start()
  local n=0
  for _,map in ipairs(mine) do
    for _,s in ipairs(Scripts.of(r.w,cart,map)) do if s.id>0 and s.id<65535 then
      n=n+1
      local missing=Script.missing(cart,map,s.id)
      -- The desks of the Pokémon Centers and the men with gifts need the
      -- wireless commands, and keep silent until then.
      if waiting and missing and #missing==1 and tostring(missing[1]):match("588") then missing={} end
      local desk=s.id>=9000 and s.id<9300 or s.id==10201 or s.id==10202
      check(missing and (#missing==0 or desk),("map %d, %s, script %d: %s"):format(map,s.what,s.id,
        table.concat(missing or {"none"}," ")))
    end end
  end
  check(n>150,"scripts looked through: "..n)
end

-- 2. Everybody and every sign has something to say.
do
  local quiet={}
  for _,map in ipairs(mine) do
    local r=start(function(p)
      p.map=map
      for id=1,923 do p.trainers[tostring(id)]=true end
      for _,flag in ipairs({604,611}) do p.flags[tostring(flag)]=false end
      p.vars[tostring(0x40F5)]=1
    end)
    local warp=r.w.events[map].warps[1]
    r:go(map,warp.x,warp.z)
    local ids={}
    for _,o in ipairs(r.w:objects(map)) do if not o.item then ids[#ids+1]=o.id end end
    for _,id in ipairs(ids) do
      local o=r.w:object(map,id)
      if before(r,map,o.x,o.z) then
        meet(r,map,id)
        check(r.texts[1],"map "..map..", person "..id.." answers")
      else quiet[#quiet+1]=map..":"..id.."/"..o.script end
      if r.p.map~=map then r:go(map,warp.x,warp.z) end
    end
    for i,s in ipairs(r.ev.data.background) do if s.id>0 and s.kind~=2 then
      local x,z=s.x,s.z
      local dir
      for d,step in pairs(delta) do
        local a,b=x-step[1],z-step[2]
        if not dir and r.w:canStand(map,a,b) and r.ev:ahead({map=map,x=a,z=b,dir=d,flags=r.p.flags,vars=r.p.vars}) then
          dir,r.p.x,r.p.z,r.p.y=d,a,b,nil
        end
      end
      if dir then
        r.texts={}
        r:talk(dir)
        check(r.texts[1],"map "..map..", sign "..i.." can be read")
      else quiet[#quiet+1]=map..":sign"..i.."/"..s.id.." "..x..","..z end
    end end
  end
  if trace then print("nobody can talk to",table.concat(quiet,"  ")) end
end

-- 3. What lies on the ground, and what is hidden in it.
do
  local balls={{R2EAST,2,CARBOS},{R2,5,ELIXIR},{FOREST,1,DIREHIT},{FOREST,2,BLUEFLUTE},{FOREST,3,LEAFSTONE},
    {FOREST,4,TM77},{CITY,6,GLASSES},{R3,11,BIGROOT}}
  local seen=0
  for _,map in ipairs(mine) do
    local r=start()
    r.w:allObjects(map)
    r:go(map,r.w.events[map].warps[1].x,r.w.events[map].warps[1].z)
    for _,o in ipairs(r.w:allObjects(map)) do if o.item then
      seen=seen+1
      local want
      for _,ball in ipairs(balls) do if ball[1]==map and ball[2]==o.id then want=ball[3] end end
      eq(o.item,want,"map "..map..", ball "..o.id)
      local had=r:count(o.item)
      meet(r,map,o.id)
      eq(r:count(o.item),had+1,"picked up")
      check(not r:shown(o.id) and r:flag(o.flag),"and gone")
      r:go(map,r.p.x,r.p.z)
      check(not r:shown(o.id),"for good")
    end end
    -- Rocks out of the way.
    for _,o in ipairs(r.w:allObjects(map)) do if o.flag>=16 and o.flag<=22 then o.hidden=true end end
    for _,s in ipairs(r.ev.data.background) do if s.id>=8000 and s.id<8800 then
      local item=assert(HiddenItems[s.id],"hidden item "..s.id)
      local had=r:count(item)
      local dir=before(r,map,s.x,s.z)
      if not check(dir,"map "..map..": hidden item "..s.id.." can be reached") then dir=nil end
      if dir then
        r:talk(dir)
        eq(r:count(item),had+1,"map "..map..", hidden item "..item)
        r:talk(dir)
        eq(r:count(item),had+1,"only once")
      end
    end end
  end
  eq(seen,#balls,"every ball")
end

-- 4. Gifts of Route 2 and the wing in Pewter City. Without room the
-- giver keeps it.
do
  local gifts={{R2HOUSE,0,NUGGET,"322/0","322/2"},{GATE,0,SACREDASH,"323/0","323/2"},{CITY,0,WING,"460/2","460/5"}}
  for _,g in ipairs(gifts) do
    local r=start()
    meet(r,g[1],g[2])
    check(r.messages[g[4]] and r:count(g[3])==1,"a gift of item "..g[3])
    r.messages={}
    r:talk()
    check(r.messages[g[5]] and not r.messages[g[4]] and r:count(g[3])==1,"and only one")
    saved(r,"item "..g[3])
  end
  local r=start(nil,152,97)
  meet(r,GATE,0)
  check(r.messages["323/1"] and not r.messages["323/0"],"the aide has other words for a girl")
  -- The wing brings the other bird to its perch and sends the sisters away.
  local wing,other=silver and 0x93 or 0x94,silver and 0x94 or 0x93
  local had=r:flag(other)
  r.p.flags[tostring(BIRD)]=true
  meet(r,CITY,0)
  check(r:flag(wing) and r:flag(other)==had,"only the gift wing flag changes")
  check(not r:flag(BIRD) and r:flag(SISTERS),"the bird and the sisters")
end

-- 5. Fossils: the seven of them, one Pokémon at a time.
local fossils={{103,142},{101,138},{102,140},{99,345},{100,347},{104,410},{105,408}}
local function museum(change)
  local r=start(function(p)
    for i=#p.party,2,-1 do p.party[i]=nil end
    if change then change(p) end
  end)
  r:go(MUSEUM,10,18)
  return r
end
for _,f in ipairs(fossils) do
  local r=museum(function(p) Inventory.add(p,f[1],1) end)
  meet(r,MUSEUM,0)
  eq(r.said," 464/1 464/7 464/3","fossil "..f[1].." is taken in")
  check(r:count(f[1])==0 and r:var(0x407F)==f[2] and #r.p.party==1,"species "..f[2].." is on its way")
  r.said="";r:talk()
  eq(r.said," 464/3","he still works on it")
  saved(r,"fossil")
  -- Leaving the room is enough.
  r:go(CITY,1048,79);r:go(MUSEUM,10,18)
  r.names.pokemon="Rocky"
  meet(r,MUSEUM,0)
  eq(r.said," 464/4 464/8 464/9","the Pokémon is ready")
  local mon=r.p.party[2]
  check(mon and mon.species==f[2] and mon.level==20 and mon.nickname=="Rocky" and not mon.item,"level 20, with a name")
  eq(mon and mon.metLevel,20,"met at level 20")
  check(r:var(0x407F)==0 and r.p.caught[tostring(f[2])],"and in the Pokédex")
  saved(r,"species "..f[2])
  r.said="";r:talk()
  eq(r.said," 464/1 464/6","no fossil is left")
end
do -- No thanks, a full party, and no nickname.
  local r=museum(function(p) Inventory.add(p,103,2) end)
  r.no["464/7"]=true
  meet(r,MUSEUM,0)
  eq(r.said," 464/1 464/7 464/2","two of the same kind are asked for at once")
  check(r:count(103)==2 and r:var(0x407F)==0,"he takes nothing")
  r.no={["464/9"]=true}
  r:talk()
  eq(r:count(103),1,"one of the two")
  while #r.p.party<6 do r.p.party[#r.p.party+1]={species=16,level=5,moves={33},pp={}} end
  r:go(MUSEUM,10,18)
  meet(r,MUSEUM,0)
  eq(r.said," 464/4 464/5","no room in the party")
  eq(r:var(0x407F),142,"he keeps it")
  r.p.party[6]=nil
  r.said="";r:talk()
  eq(r.said," 464/4 464/8 464/9","until there is room")
  check(#r.p.party==6 and r.p.party[6].species==142 and not r.p.party[6].nickname,"no nickname")
end
do -- Several kinds: a list in the order of the cartridge.
  local r=museum(function(p) for _,f in ipairs(fossils) do Inventory.add(p,f[1],1) end end)
  local lines
  r.choose=function(_,list)
    lines={}
    for i,item in ipairs(list) do lines[i]=item.text end
    for i,item in ipairs(list.items or {}) do lines[i]=item.text end
    return r.want
  end
  local names={}
  for i,f in ipairs(fossils) do names[i]=r.game.dialogue:message(222,f[1]) end
  for i,f in ipairs(fossils) do
    r.want=i
    -- What was given away leaves the list.
    r.p.inventory={}
    for _,g in ipairs(fossils) do Inventory.add(r.p,g[1],1) end
    r:go(MUSEUM,10,18)
    meet(r,MUSEUM,0)
    eq(#lines,8,"seven fossils and a way out")
    check(lines[i]:upper()==names[i]:upper(),"line "..i..": "..lines[i].." is "..names[i])
    check(r:var(0x407F)==f[2] and r:count(f[1])==0,"the one picked, "..i)
    r.p.vars[tostring(0x407F)]=0
  end
  r.p.inventory={};Inventory.add(r.p,102,1);Inventory.add(r.p,104,3)
  r.want=2
  r:go(MUSEUM,10,18)
  meet(r,MUSEUM,0)
  eq(#lines,3,"two kinds")
  check(r:var(0x407F)==410 and r:count(104)==2,"the second is the Armor Fossil")
  r.p.vars[tostring(0x407F)]=0
  for _,want in ipairs({3,false}) do
    r.want=want or nil
    r:go(MUSEUM,10,18)
    meet(r,MUSEUM,0)
    check(r.messages["464/2"] and r:var(0x407F)==0 and r:count(102)==1,"none after all")
  end
end

-- 6. Brock.
do
  local r=start()
  r:go(GYM,7,26)
  meet(r,GYM,0)
  check(r.messages["462/6"],"the guide")
  r.lose[BROCK]=true
  meet(r,GYM,1)
  check(r.battles[BROCK]==1 and r.blackouts==1 and not Profile.hasBadge(r.p,8),"lost")
  r.lose={}
  local badges,var=r.p.badges,r:var(0x4135)
  r:go(GYM,7,26)
  r.p.inventory[tostring(TM80)]=99
  meet(r,GYM,1)
  check(Profile.hasBadge(r.p,8) and r.p.badges==badges+1 and r:var(0x4135)==var+1,"the Boulder Badge")
  check(r.p.trainers["308"] and r.p.trainers["685"],"his trainers have had enough")
  check(r.messages["462/3"] and not r.messages["462/4"] and not r:flag(0x17F),"in words for a boy")
  r.p.inventory[tostring(TM80)]=nil
  r.said="";r:talk()
  check(r:count(TM80)==1 and r.said:match("462/5$"),"TM80 once there is room")
  r.said="";r:talk()
  eq(r.said," 462/5","and no second one")
  saved(r,"Boulder Badge")
  r=start(nil,152,97)
  meet(r,GYM,1)
  check(r.messages["462/4"],"in words for a girl")
end
do -- He is out for lunch after the Earth Badge, and late in the day once his number is known.
  local function hours(change)
    local out={}
    for h=0,23 do
      hour=h
      local r=start(change)
      r:go(GYM,7,26)
      if not r:shown(1) then out[#out+1]=h end
    end
    hour=12
    return table.concat(out," ")
  end
  eq(hours(),"","before the Earth Badge he is always in")
  eq(hours(function(p) Profile.giveBadge(p,15) end),"12 13 14","lunch")
  eq(hours(function(p) Profile.giveBadge(p,15);p.contacts[BROCKPHONE]=true end),"17 18 19","with his number")
end

-- 7. The rival in Mt. Moon, by the player's starter.
for starter,id in pairs({[152]=286,[155]=287,[158]=285}) do
  local r=start(function(p)
    p.map,p.x,p.z=R3,1172,103
    p.flags["604"],p.vars[tostring(0x40F5)]=false,nil
  end,starter)
  r.lose[id]=true
  r:press("up")
  if r.p.map==R3 then r:press("up") end
  check(r.battles[id]==1 and r.blackouts==1 and r:var(0x40F5)==0,"lost to the rival, starter "..starter)
  r.lose={}
  r:go(R3,1172,103)
  r.said=""
  r:press("up")
  if r.p.map==R3 then r:press("up") end
  check(r.p.map==MOON and r.battles[id]==2,"he waits until he has lost")
  eq(r.said," 49/0 49/1","his words")
  check(r:var(0x40F5)==1 and r:var(0x40FC)==1 and r:flag(604) and r:flag(0xE3) and not r:shown(0),"and leaves")
  check(not r:flag(DENRIVAL),"for the Dragon's Den")
  eq(r.p.x..","..r.p.z,"5,4","one step back")
  saved(r,"rival")
  r:go(R3,1172,103);r:press("up")
  eq(r.battles[id],2,"once")
end

-- 8. Mt. Moon Square. The Clefairy dance on Monday from eight in the evening
-- and on Tuesday until four in the morning: one night. The shop is shut then.
local function night(d,h) weekday,hour=d,h end
local dancers={0,1,2,3,4,5}
-- Out of the cave onto the square, by the upper way or the lower one.
local function out(r,lower)
  r:go(CAVE,5,lower and 24 or 5)
  r:press("down");r:press("down")
end
do
  local found={}
  for d=0,6 do for h=0,23 do
    night(d,h)
    local r=start()
    out(r)
    if r.p.map==DANCE then
      found[#found+1]=d..":"..h
      check(r:shown(0) and r:shown(5) and r:var(0x40F6)==0,"they are here")
    else
      eq(r.p.map,SQUARE,"day "..d..", "..h.." o'clock")
      local shut=h>=20 or h<4
      local stop=r.w:object(SQUARE,0)
      eq(stop.x..","..stop.z,shut and "18,10" or "19,4","a notice in front of the shop, "..h)
      check(not r:shown(0),"that nobody sees")
      r:go(SQUARE,18,11)
      r.texts={}
      r:press("up")
      eq(r.p.map,shut and SQUARE or SHOP,"the door of the shop, "..h)
      if shut then
        r:talk("up")
        check(r.messages["50/1"],"closed for the day")
      end
    end
  end end
  eq(table.concat(found," "),"1:20 1:21 1:22 1:23 2:0 2:1 2:2 2:3","the nights of the dance")
end
for i,lower in ipairs({false,true}) do
  night(1,21)
  local r=start()
  out(r,lower)
  check(r.p.map==DANCE,"the square, by either way")
  local w=r.w.events[DANCE].warps[i]
  r:walk(DANCE,w.x,w.z+1)
  r:press("up")
  eq(r.p.map..":"..r.p.x..","..r.p.z,CAVE..":5,"..(lower and 25 or 6),"back in the cave without having seen them")
  check(not r:flag(0xAB5),"they are still there")
  r:press("down")
  eq(r.p.map,DANCE,"and can be gone to again")
end
do
  night(1,21)
  local r=start()
  out(r)
  check(not r:shown(6),"no Moon Stone yet")
  saved(r,"before the dance")
  local cries,update=0,r.ev.update
  r.game.audio.cry=function() cries=cries+1 end
  r.dt=1/30
  local ticks=0
  r.ev.update=function(...)
    ticks=ticks+1
    return update(...)
  end
  r:walk(DANCE,9,16)
  r.dt,r.ev.update=nil,nil
  eq(cries,CRIES,"cries")
  check(ticks/30>20 and ticks/30<30,"the dance lasts "..ticks/30 .." seconds")
  check(r:at(DANCE,9,16) and not r.w.focus,"the camera is back with the player")
  for _,id in ipairs(dancers) do check(not r:shown(id),"dancer "..id.." is gone") end
  check(r:shown(6) and r:flag(0xAB5) and r:var(0x40F6)==1,"and has left something")
  saved(r,"after the dance")
  check(r:shown(6) and not r:shown(0),"which is still there after Continue")
  local had=r:count(MOONSTONE)
  meet(r,DANCE,6)
  check(r:count(MOONSTONE)==had+1 and not r:shown(6),"a Moon Stone")
  eq(r.said," 51/2 51/3","found and put away")
  r:walk(DANCE,18,11)
  r.said="";r:talk("up")
  eq(r.said," 51/5","the shop is closed")
  -- Only once a day: the square is quiet for the rest of the evening.
  out(r)
  eq(r.p.map,SQUARE,"no second dance today")
  -- After midnight is another day.
  day=day+1;night(2,1)
  out(r)
  eq(r.p.map,DANCE,"but one after midnight")
  check(r:shown(0) and not r:shown(6),"with everybody back")
  -- Leaving the stone behind loses it.
  r:walk(DANCE,9,16)
  check(r:shown(6),"another stone")
  day=day+7;night(1,22)
  out(r)
  check(r.p.map==DANCE and r:shown(0) and not r:shown(6),"next week the old one is gone")
  -- With the Bag full of them it stays where it is.
  r:walk(DANCE,9,16)
  r.p.inventory[tostring(MOONSTONE)]=999
  meet(r,DANCE,6)
  check(r.messages["51/4"] and r:shown(6),"no room")
  -- The clock runs on while the player waits here.
  day=day+1;night(2,5)
  out(r)
  eq(r.p.map,SQUARE,"in the morning it's over")
  day=20270301
end
do -- Which Pokémon and people come on which days.
  local function on(map,x,z,id,change)
    local out={}
    for d=0,6 do
      night(d,12)
      local r=start(change)
      r:go(map,x,z)
      if r:shown(id) then out[#out+1]=d end
    end
    return table.concat(out," ")
  end
  eq(on(CITY,1048,79,7),"2 6","Cameron in Pewter City on Tuesdays and Saturdays")
  eq(on(MUSEUM,10,18,5),"0 1","and in the museum on Sundays and Mondays")
  eq(on(FOREST,32,76,0),"4","Bugsy in Viridian Forest on Thursdays")
  eq(on(FOREST,32,76,0,function(p) p.flags["2404"]=false end),"","not before the League")
  eq(on(FOREST,32,76,0,function(p) p.contacts["34"]=true end),"","nor once his number is known")
  night(4,12)
  local r=start()
  r:go(FOREST,32,76)
  r.no["132/0"]=true
  meet(r,FOREST,0)
  eq(r.said," 132/0 132/3","Bugsy's number: no")
  r.no={["132/4"]=true};r.said="";r:talk()
  eq(r.said," 132/4 132/3","he asks again")
  r.no={};r.said="";r:talk()
  eq(r.said," 132/4 132/1 132/2","yes")
  check(r.p.contacts["34"] and not r:shown(0) and r:flag(611),"and goes")
  saved(r,"Bugsy")
end

-- 9. The trade in the Pokémon Center: a Haunter for a Xatu.
do
  local r=start()
  r:go(CENTER,8,18)
  r.pick=1
  meet(r,CENTER,6)
  check(r.messages["463/5"] and not r:flag(0x133),"any other is not wanted")
  r.p.party[2]={species=93,level=31,moves={122,95},pp={}}
  Roster.prepare(cart,r.p)
  r.pick=2
  r.said="";r:talk()
  local xatu=r.p.party[2]
  check(r.messages["463/4"] and xatu.species==178 and xatu.level==31 and r:flag(0x133),"Xatu, at the level of the other")
  check(xatu.nickname and xatu.ot and xatu.ot~=r.p.name,"with a name and an owner of its own: "..tostring(xatu.nickname).." "..tostring(xatu.ot))
  r.said="";r:talk()
  eq(r.said," 463/7","once")
  saved(r,"Xatu")
end

-- 10. Shops.
do
  local r=start()
  r:go(MART,4,10)
  meet(r,MART,0)
  eq(table.concat(r.stock or {}," "),"142 8 15","the second counter")
  r.stock=nil
  meet(r,MART,1)
  check(#r.stock>8,"the usual")
  r.stock=nil
  r:go(SHOP,5,8)
  meet(r,SHOP,1)
  eq(table.concat(r.stock or {}," "),"63 30 31 32 79 143","Mt. Moon Square: Poké Dolls, drinks, Repels and Heart Mail")
  check(r.messages["435/5"] and not r:flag(0x18A),"with words of its own")
end

-- 11. Steven and the Enigma Stone, which only an event of Nintendo's gave.
local STONE,SOULDEW,TWIN=536,225,silver and 380 or 381
local twin,other=silver and 10 or 9,silver and 9 or 10
local function steven(p) p.vars[tostring(0x4043)]=0x06F2;Inventory.add(p,STONE,1) end
do
  local r=start(function(p) Inventory.add(p,STONE,1) end)
  r:go(MUSEUM,10,18)
  check(not r:shown(6) and r:var(0x4083)==0,"the stone alone is not enough")
end
for _,row in ipairs({{"won",4,{silver and "460/17" or "460/16","460/15"}},{"caught",5,{"460/14","460/15"}},
    {"fled",4,{silver and "460/13" or "460/12","460/18","460/15"}},{"lost",3,{}}}) do
  local how,after,words=unpack(row)
  local r=start(steven)
  r:go(MUSEUM,10,18)
  check(r:shown(6) and r:var(0x4083)==1,"Steven in the museum")
  r:walk(MUSEUM,24,6)
  r.said=""
  r:press("right")
  if r:var(0x4083)==1 then r:walk(MUSEUM,25,6) end
  eq(r.said," 464/14 464/15 464/16 464/17 464/18 464/19 40/25 40/30 464/21","the stone is looked at")
  check(r:count(STONE)==0 and r:count(SOULDEW)==1 and r:var(0x4083)==2 and not r:shown(6),"Soul Dew")
  saved(r,"Soul Dew")
  r:walk(MUSEUM,10,18)
  r.said=""
  r:press("down")
  if r.p.map==MUSEUM then r:press("down") end
  check(r.p.map==CITY and r:var(0x4083)==3 and r:shown(8) and r:shown(twin) and not r:shown(other),"the twin outside, with Steven")
  check(r.said:find(silver and "460/7 460/9" or "460/6 460/8",1,true),"his words")
  saved(r,"the twin")
  meet(r,CITY,8)
  check(r.messages["460/19"],"Steven waits")
  if not waiting then
    local met
    r.game.startBattle=function(_,species,level,done) met=species..":"..level;done(how) end
    r.texts,r.messages={},{}
    meet(r,CITY,twin)
    eq(met,TWIN..":40","the battle")
    eq(r:var(0x4083),after,"after "..how)
    for _,id in ipairs(words) do check(r.messages[id],how..": message "..id) end
    if how~="lost" then
      check(not r:shown(8) and not r:shown(twin) and not r:flag(0xA4),"both are gone")
      saved(r,"after the twin, "..how)
      r:go(CITY,1048,79)
      check(r:shown(twin)==(how~="caught") and not r:shown(8),"the twin comes back unless it was caught")
    end
  end
end
if waiting then print("the battle with the twin waits for command 588") end

-- 12. Four meteorites of Route 3 for Deoxys.
do
  local stones={{1093,115,0},{1102,115,1},{1100,122,3},{1094,121,2}}
  local r=start()
  for _,s in ipairs(stones) do
    r:go(R3,1096,118)
    local dir=before(r,R3,s[1],s[2])
    check(dir,"a way to the stone at "..s[1]..","..s[2])
    r:talk(dir)
    check(r.messages["326/1"],"nothing happens")
  end
  r.p.party[2]={species=386,level=50,moves={35},pp={}}
  Roster.prepare(cart,r.p)
  for lead=1,2 do for _,s in ipairs(stones) do
    if lead==2 and r.p.party[1].species~=386 then r.p.party[1],r.p.party[2]=r.p.party[2],r.p.party[1] end
    r:go(R3,1096,118)
    r.said=""
    r:talk(assert(before(r,R3,s[1],s[2])))
    local mon=r.p.party[3-lead]
    eq((mon.form or 0),s[3],"the look of Deoxys")
    check(r.p.map==R3 and r.said:match("326/%d"),r.said)
    saved(r,"Deoxys "..s[3])
  end end
end

T.finish()
