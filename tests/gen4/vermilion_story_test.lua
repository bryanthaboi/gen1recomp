-- HEARTGOLD_ROM=/path/to/your.nds luajit tests/gen4/vermilion_story_test.lua
-- Vermilion City, Routes 5 and 6, the Underground Path and the near end of
-- Diglett's Cave with their own maps, scripts and messages. Battles return
-- the result a test asks for. The region is opened for this test only.
-- TRACE=1 lists every message by bank and number.
local T=require("tests.harness").suite("HeartGold Vermilion story")
local rom=os.getenv("HEARTGOLD_ROM")
if not rom or rom=="" then T.finish();return end
local Maps=require("src.core.game4.Maps")
for id,row in pairs(Maps.all) do if Maps.region[id]=="vermilion" then Maps[id]=row end end
local file=assert(io.open(rom,"rb"))
local cart=require("src.import.gen4.Cart").open(file:read("*a"))
file:close()
local Run=require("tests.gen4.support.field_run")
local Scripts=require("tests.gen4.support.scripts")
local World=require("src.core.game4.World")
local Profile=require("src.core.game4.Profile")
local Mart=require("src.core.game4.Mart")
local Script=require("src.core.game4.field.Script")
local Index=require("src.core.game4.field.ops.Index")
local Roster=require("src.core.game4.battle.Roster")
local goldenrod=require("tests.gen4.support.goldenrod_save")
local trace=os.getenv("TRACE")
local check,eq=T.check,T.eq

local date,weekday,hour=os.date,2,12
os.date=function(format,time)
  local now=date(format,time)
  if format=="*t" and not time then now.wday,now.hour=weekday,hour end
  return now
end

local CITY,CENTER,CLUB,MART,GYM=54,358,362,360,365
local ROUTE5,ROUTE6,PATH,CAVE=13,14,532,106
local delta={up={0,-1},down={0,1},left={-1,0},right={1,0}}

-- Off the ship after the League: eight Badges and the moves they allow.
local function start(sprite,starter,change)
  local p=goldenrod(sprite,starter)
  for badge=0,7 do Profile.giveBadge(p,badge) end
  p.flags["2404"]=true
  p.map,p.x,p.z,p.dir,p.spawn=CITY,1309,338,"up",18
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
-- Walk up to someone, also to the other side of a counter, and talk.
local function meet(r,map,id)
  local o=r.w:object(map,id)
  for _,far in ipairs({1,2}) do
    for _,dir in ipairs({"up","left","right","down"}) do
      local x,z=o.x-far*delta[dir][1],o.z-far*delta[dir][2]
      if r.w:canStand(map,x,z) and r:reaches(map,x,z) then
        r:walk(map,x,z)
        local _,_,found=r.ev:ahead({map=map,x=x,z=z,dir=dir,flags=r.p.flags})
        if found==r.w:object(map,id) then return r:talk(dir) end
      end
    end
  end
  error("No way to talk to person "..id.." on map "..map)
end

-- Read a sign by its script number.
local function sign(r,map,script)
  for _,b in ipairs(r.ev:mapData(map).background) do if b.id==script then
    for _,dir in ipairs({"up","left","right","down"}) do
      local x,z=b.x-delta[dir][1],b.z-delta[dir][2]
      if r.w:canStand(map,x,z) and r:reaches(map,x,z) then
        r.messages={}
        r:walk(map,x,z,dir)
        if next(r.messages) then return end
      end
    end
  end end
  error("No way to read sign "..script.." on map "..map)
end

-- 1. Every script of these maps can run, in all its branches. Only Cameron's
-- camera and album do nothing yet, as on every other map (615). 188 and 189
-- leave out some poses.
do
  local w,ids,idle=World.new(cart),{},{}
  for id in pairs(Maps.regions.vermilion.rows) do ids[#ids+1]=id end
  table.sort(ids)
  eq(#ids,18,"maps of the region")
  local count,silent=0,{}
  for _,map in ipairs(ids) do
    for _,s in ipairs(Scripts.of(w,cart,map)) do if s.id>0 and s.id<65535 then
      local ops,unknown=Scripts.read(cart,map,s.id)
      local where=("map %d, %s, script %d"):format(map,s.what,s.id)
      check(ops,"there is a "..where)
      if s.id<8000 then
        count=count+1
        check(not next(unknown or {}),"no unknown command: "..where)
        local missing=Script.missing(cart,map,s.id)
        check(missing and not missing[1],"and the game agrees: "..where)
      elseif next(unknown or {}) then silent[s.id]=true end
      for op in pairs(ops or {}) do if Index.waiting[op] then idle[op]=true end end
    end end
  end
  check(count>=89,"scripts of their own ("..count..")")
  -- The desks of the link rooms, shared with every other Center.
  for id in pairs(silent) do check(id>=9000 and id<9300 or id>=10200 and id<10300,"a shared desk still silent: "..id) end
  local list={}
  for op in pairs(idle) do list[#list+1]=op end
  table.sort(list)
  for _,op in ipairs(list) do check(op==188 or op==189 or op==615,"command without effect: "..op) end
  if trace then print("silent",next(silent),"idle",table.concat(list," ")) end
end

-- 2. Everyone and every sign in town.
do
  local r=start(0,155)
  for _,who in ipairs({{CITY,0,"483/1"},{CITY,2,"483/0"},{CITY,3,"483/3"},{CITY,4,"483/2"},
      {CENTER,4,"486/0"},{CENTER,5,"486/2"},{CENTER,6,"486/3"},{MART,2,"484/1"},{MART,3,"484/0"},
      {361,0,"487/0"},{361,1,"487/1"},{CLUB,1,"488/8"},{CLUB,2,"488/14"},{CLUB,4,"488/16"},
      {363,0,"489/0"},{363,1,"489/1"},{364,0,"490/0"}}) do
    meet(r,who[1],who[2])
    check(r.messages[who[3]],"someone says "..who[3])
  end
  r:walk(CENTER,8,13,"up")
  check(r.p.spawn==18,"a blackout comes back here")
  r:walk(CITY,1297,295)
  check(r:flag(0x9B5),"Vermilion is on the Fly map")
  for script,line in pairs({[6]="483/10",[8]="483/12",[9]="483/13"}) do
    sign(r,CITY,script)
    check(r.messages[line],"a sign says "..line)
  end
  for script,line in pairs({[7]="488/18",[6]="488/17"}) do
    sign(r,CLUB,script)
    check(r.messages[line],"a poster says "..line)
  end
  saved(r,"a walk through town")
  r.p.flags[tostring(0x173)]=true
  forget(r)
  meet(r,CENTER,4)
  check(r.messages["486/1"] and not r.messages["486/0"],"once Snorlax has gone")
end

-- 3. The man who counts Kanto Badges, and PP Max.
do
  local r=start(97,158)
  for badges,line in pairs({[0]=4,[1]=5,[4]=5,[5]=6,[7]=6}) do
    r.p.vars[tostring(0x4135)]=badges
    forget(r)
    meet(r,CITY,1)
    check(r.messages["483/"..line],"with "..badges.." Kanto Badges he says "..line)
  end
  r.p.vars[tostring(0x4135)]=8
  r.p.inventory["53"]=999
  meet(r,CITY,1)
  check(not r:flag(0xF7) and r:count(53)==999,"no room for PP Max")
  r.p.inventory["53"]=nil
  r:talk()
  check(r:count(53)==1 and r:flag(0xF7) and r.messages["483/8"],"PP Max for all eight")
  r:talk()
  check(r:count(53)==1 and r.messages["483/9"],"only once")
end

-- 4. Things to find. Rock Smash and Cut are needed for some of them.
do
  local r=start(0,158,function(p) p.party[1].moves={15,249,57,33} end)
  for _,at in ipairs({{CITY,12,319},{CITY,13,288},{ROUTE6,5,389},{CAVE,2,53},{CAVE,3,315}}) do
    local o=r.w:object(at[1],at[2])
    r:go(at[1],o.x,o.z+1,"up")
    check(r:count(at[3])==1,"item "..at[3].." on map "..at[1])
    r:go(at[1],o.x,o.z+1,"up")
    check(r:count(at[3])==1,"is gone afterwards")
  end
  local HiddenItems=require("src.core.game4.field.HiddenItems")
  local found=0
  for _,map in ipairs({CITY,PATH,CAVE}) do
    r:go(map,map==CITY and 1309 or map==PATH and 5 or 36,map==CITY and 338 or map==PATH and 10 or 6)
    local spots={}
    for _,b in ipairs(r.ev.data.background) do if b.id>=8000 then spots[#spots+1]=b end end
    for _,b in ipairs(spots) do
      local item=HiddenItems[b.id]
      local before,done=r:count(item),false
      for dir,d in pairs(delta) do
        local x,z=b.x-d[1],b.z-d[2]
        -- One lies behind a rock, one is only in reach of a surfer.
        local surf=b.id==8168 and {travel="surf"} or nil
        if b.id==8103 and dir=="down" then
          r:go(CITY,1324,304,"down")
          r:walk(CITY,1324,305,"down")
          done=r:count(item)==before+1 and r:flag(b.id-7200)
        elseif not done and r.w:canStand(map,x,z,nil,surf) then
          r.p.travel=surf and "surf" or nil
          r:go(map,x,z,dir)
          r.p.travel=nil
          done=r:count(item)==before+1 and r:flag(b.id-7200)
        end
      end
      check(done,"hidden item "..b.id.." on map "..map)
      found=found+(done and 1 or 0)
    end
  end
  eq(found,9,"hidden items")
end

-- 5. The Gym is behind that tree.
do
  local r=start(0,155,function(p) p.party[1].moves={15,33} end)
  check(not r:reaches(CITY,1295,320),"without Cut nobody gets to the Gym")
  r:walk(CITY,1300,318,"down")
  check(r:reaches(CITY,1295,320),"with it the way is free")
  sign(r,CITY,7)
  check(r.messages["483/11"],"the sign of the Gym")
  r:walk(GYM,6,21)
end

-- 6. The Fan Club: a Rare Candy for a listener, and the lost Poke Doll.
for _,sprite in ipairs({0,97}) do
  local r=start(sprite,152)
  r.no={["488/0"]=true}
  meet(r,CLUB,0)
  check(r.messages["488/6"] and r:count(50)==0,"no time for the Chairman")
  r.no={}
  r.p.inventory["50"]=999
  forget(r)
  r:talk()
  check(r.messages["488/7"] and not r:flag(0xF8),"no room for his Rare Candy")
  r.p.inventory["50"]=nil
  r:talk()
  check(r:count(50)==1 and r:flag(0xF8) and r.messages["488/3"],"a Rare Candy")
  forget(r)
  r:talk()
  check(r:count(50)==1 and r.messages["488/"..(sprite==97 and 5 or 4)],"he goes on about it")
  -- 488/9 before the power is back, 10 after, 11 once the girl in Saffron asked.
  check(not r:shown(5),"no Doll while the power is out")
  meet(r,CLUB,3)
  check(r.messages["488/9"],"the big man likes Clefairy")
  r.p.flags[tostring(0x118)],r.p.flags["764"]=true,false
  r:go(CLUB,7,11)
  check(r:shown(5),"a Doll lies on the table")
  meet(r,CLUB,3)
  check(r.messages["488/10"] and r:count(479)==0,"it is his")
  forget(r)
  sign(r,CLUB,8)
  check(r.messages["488/15"],"it looks like a Clefairy")
  r.p.flags[tostring(0x119)]=true
  meet(r,CLUB,3)
  check(r:count(479)==1 and r:flag(764) and not r:shown(5) and r:var(0x4130)==1 and not r:flag(765),"the Lost Item")
  saved(r,"the Lost Item")
  forget(r)
  r:talk()
  check(r:count(479)==1 and r.messages["488/13"],"he hopes for a real one")
  r.p.inventory["479"],r.p.inventory["480"]=nil,1
  forget(r)
  r:talk()
  check(r.messages["488/13"] and r:count(479)==0,"also when the girl has it back")
  r.p.inventory["479"],r.p.inventory["480"]=1,nil
  -- 7. Steven waits outside the Club.
  forget(r)
  r.p.party[1].species=r.p.party[1].species
  r:walk(CLUB,7,11)
  local people,cry={},nil
  r.game.audio.cry=function(_,id) cry=id end
  r:walk(CITY,1293,311)
  for _,n in ipairs({16,17,19,21,23}) do check(r.messages["483/"..n],"Steven says 483/"..n) end
  check(not r.messages["483/18"] and not r.messages["483/20"],"nothing of Latios in HeartGold")
  local latias=r.p.roamers and r.p.roamers["2"]
  check(latias and latias.species==380 and latias.level==35 and latias.active and not r.p.roamers["3"],"Latias is out there")
  check(r:var(0x4130)==2 and r:flag(765) and not r:shown(18),"and he has left")
  saved(r,"Steven")
  forget(r)
  r:go(CITY,1293,311)
  check(not r.messages["483/16"],"he doesn't come back")
end

-- 8. Suicune on the quay, from each of the nine tiles that start it.
for i,at in ipairs({{1323,331},{1323,332},{1323,333},{1324,323},{1325,323},{1326,323},{1334,326},{1334,327},{1334,328}}) do
  local r=start(i%2*97,155,function(p)
    p.vars[tostring(0x4070)],p.vars[tostring(0x4071)],p.flags["671"]=1,1,false
    p.party[1].moves={57}
    p.x,p.z=at[1]-(at[1]==1323 and 1 or 0)+(at[1]==1334 and 1 or 0),at[2]-(at[2]==323 and 1 or 0)
  end)
  local suicune=r.w:object(CITY,15)
  check(r:shown(15) and not r:shown(16) and not r:shown(17),"Suicune waits alone")
  local cries,places,update=0,{},r.ev.update
  r.game.audio.cry=function(_,id) if id==245 then cries=cries+1 end end
  r.dt=1/30
  r.ev.update=function(...)
    if (suicune.jump or 0)==0 and suicune.x%1==0 and suicune.z%1==0 then
      local now=suicune.x..","..suicune.z
      if places[#places]~=now then places[#places+1]=now end
    end
    return update(...)
  end
  r:press(at[2]==323 and "down" or at[1]==1323 and "right" or "left")
  r.dt,r.ev.update=nil,nil
  local where=at[1]..","..at[2]
  check(cries==1 and r.messages["483/14"] and r.messages["483/15"],"Suicune and Eusine from "..where)
  check(not r:shown(15) and not r:shown(16) and not r:shown(17),"both have gone")
  check(r:flag(671) and r:flag(676) and r:flag(692) and not r:flag(672),"it is on Route 14 next")
  check(r:var(0x4070)==0 and r:var(0x4071)==0 and r:var(0x4086)==1,"the story goes on")
  -- From the west Suicune runs off over the sea, from the east it leaves
  -- southwards.
  eq(table.concat(places," "),at[1]==1334 and
    "1330,328 1330,329 1330,330 1330,331 1330,333 1330,334 1330,335 1330,336 1330,338 1330,340"
    or "1330,328 1334,328 1338,328 1342,328","its way from "..where)
  eq(r.p.x..","..r.p.z,at[1]==1334 and where or at[2]==323 and "1326,327" or "1326,329","the player ends at the quay")
  saved(r,"Suicune from "..where)
  forget(r)
  r:go(CITY,at[1],at[2])
  check(not r.messages["483/14"],"only once")
end

-- 9. Cameron comes on Thursdays and Sundays.
for day=1,7 do
  weekday=day
  local r=start(0,152)
  eq(r:shown(14),day==5 or day==1,"Cameron on day "..day)
  if day==5 then
    for _,no in ipairs({true,false}) do
      r.no=no and setmetatable({},{__index=function() return true end}) or {}
      forget(r)
      meet(r,CITY,14)
      check(next(r.messages),"he offers a photo")
    end
    check(not r:flag(0x189) and r:shown(14),"and stays")
    saved(r,"the photo")
  end
end
weekday=2

-- 10. Route 6, the Underground Path and Route 5.
do
  local r=start(97,155,function(p) p.party[2]={species=17,level=40,moves={16}} end)
  check(r:reaches(59,1300,250),"a way to Saffron")
  r:walk(ROUTE6,1307,285)
  for _,id in ipairs({0,1,2}) do meet(r,ROUTE6,id) end
  for trainer,name in pairs({[599]="Virgil",[600]="Selina",[598]="Day and Dani"}) do
    eq(r.battles[trainer],1,"one battle with "..name)
  end
  meet(r,389,0)
  check(r.messages["335/0"],"the guard misses the Magnet Train")
  r.p.flags[tostring(0x118)]=true
  r:talk()
  check(r.messages["335/1"],"and is proud of it again")
  r.p.flags[tostring(0x118)]=nil
  check(not r:reaches(470,5,8),"a man bars the Underground Path")
  meet(r,ROUTE6,4)
  check(r.messages["334/0"],"until the power is back")
  sign(r,ROUTE6,2)
  check(r.messages["334/1"],"the sign tells where it leads")
  saved(r,"Route 6")
  r.p.flags[tostring(0x118)],r.p.flags["600"]=true,true
  r:go(ROUTE6,1307,285)
  check(r:reaches(PATH,5,20) and r:reaches(ROUTE5,1306,188),"with the power back the path is open")
  -- Uncle Rage in the Underground Path.
  meet(r,PATH,0)
  check(r.messages["331/0"] and r:count(391)==0,"Uncle Rage watches")
  r.p.inventory["504"]=1
  r.no={["331/2"]=true}
  r:talk()
  check(r.messages["331/1"] and r.messages["331/8"] and r:count(504)==1 and r:var(0x4000)==1,"no RageCandyBar for him")
  r.no={}
  r.p.inventory["391"]=99
  forget(r)
  r:talk()
  check(not r.messages["331/1"] and r.messages["331/9"] and r:count(504)==1,"no room for TM64")
  r.p.inventory["391"]=nil
  r:talk()
  check(r:count(391)==1 and r:count(504)==0 and r:flag(0x164) and r.messages["331/6"],"TM64 for a RageCandyBar")
  forget(r)
  r:talk()
  check(r.messages["331/5"] and not r.messages["331/7"] and r:count(391)==1,"he counts down again")
  r:walk(469,5,8)
  meet(r,469,0)
  check(r.messages["330/0"],"the woman at the north end")
  meet(r,PATH,0)
  check(r.messages["331/7"] and r:count(391)==1,"and has calmed down by the next visit")
  -- Route 5.
  sign(r,ROUTE5,2)
  check(r.messages["329/1"],"a sign for the path")
  -- The house stands behind ledges: the way there leads through Cerulean.
  check(r:reaches(517,4,7),"only that way")
  r:go(517,4,7)
  meet(r,517,0)
  check(r:count(224)==1 and r:flag(0x131) and r.messages["333/1"],"a Cleanse Tag")
  forget(r)
  r:talk()
  check(r:count(224)==1 and not r.messages["333/0"],"only one")
  meet(r,517,1)
  check(r.messages["333/2"],"her granddaughter apologises")
  r:go(391,4,7)
  meet(r,391,0)
  check(r.messages["332/0"],"the guard at the north gate")
  check(not r:reaches(52,1309,155),"Cerulean comes with its own region")
  saved(r,"Route 5")
  -- From the north the man stands at the other end.
  r.p.flags["600"]=nil
  r:go(ROUTE5,1306,188)
  meet(r,ROUTE5,0)
  check(r.messages["329/0"] and not r:reaches(469,5,8),"the man on Route 5")
end

-- 11. The Mart: a rich shelf, and Balls and Air Mail at the other clerk.
do
  local r=start(0,155)
  local stock
  r.menu=function(run,menu) stock=table.concat(Mart.stock(run.p,menu.clerk)," ");menu.onClose() end
  meet(r,MART,1)
  eq(stock,"146 8 13 15","the second clerk")
  stock=nil
  meet(r,MART,0)
  check(stock and #stock>30 and not stock:find("146"),"the first clerk")
end

-- 12. Diglett's Cave.
do
  local r=start(0,158)
  r:go(CAVE,4,5)
  meet(r,CAVE,0)
  check(r.messages["47/0"],"a hiker got a fright")
  check(r:reaches(CAVE,37,9) and not r:reaches(19,1400,300),"the cave can be walked through")
  check(not r:shown(1),"Brock isn't here")
  r:walk(CAVE,37,9)
  saved(r,"Diglett's Cave")
  -- With all Badges he is there from noon to three, and trades numbers.
  Profile.giveBadge(r.p,15)
  for h=10,20 do hour=h;r:go(CAVE,37,9);eq(r:shown(1),h>=12 and h<=14,"Brock at "..h) end
  hour=13
  r:go(CAVE,37,9)
  r.no={["47/1"]=true,["47/5"]=true}
  meet(r,CAVE,1)
  check(r.messages["47/1"] and r.messages["47/4"] and not r.p.contacts["33"],"no number for him")
  forget(r)
  r:talk()
  check(r.messages["47/5"] and not r.messages["47/1"],"he asks again")
  r.no={}
  r:talk()
  check(r.p.contacts["33"] and r.messages["47/3"] and not r:shown(1),"his number")
  saved(r,"Brock's number")
  for h=10,20 do hour=h;r:go(CAVE,37,9);eq(r:shown(1),h>=17 and h<=19,"Brock's friend at "..h) end
  hour=18
  -- Mondays, Thursdays and Saturdays he wants a Bonsly.
  for day=1,7 do
    weekday=day
    r:go(CAVE,37,9)
    forget(r)
    r.no=setmetatable({},{__index=function() return true end})
    meet(r,CAVE,1)
    local trade=day==2 or day==5 or day==7
    eq((r.messages["47/11"] or r.messages["47/12"])~=nil,trade,"a trade on day "..day)
    eq(r.messages["47/6"]~=nil,not trade,"a photo on day "..day)
    if trade then
      forget(r)
      r:talk()
      check(r.messages["47/15"],"he asks again on the same visit")
    end
  end
  weekday,r.no=2,{}
  r:go(CAVE,37,9)
  r.p.party={r.p.party[1],{species=438,level=23,moves={88}}}
  Roster.prepare(cart,r.p)
  local pick=1
  r.menu=function(run,menu)
    if menu.onTarget then menu.onTarget(pick) else error("Unexpected menu") end
  end
  forget(r)
  meet(r,CAVE,1)
  check(r.messages["47/18"] and r.p.party[1].species~=111 and not r:flag(0x165),"that is no Bonsly")
  pick=2
  r:talk()
  local mon=r.p.party[2]
  check(mon.species==111 and mon.level==23 and mon.moves[1]==422 and r:flag(0x165) and r.messages["47/16"],"Rhyhorn with Thunder Fang")
  check(mon.nickname=="Hornlette" and mon.item==185 and mon.ot=="Brock","its name, its Berry and its trainer")
  forget(r)
  r:talk()
  check(r.messages["47/17"],"he is proud of it")
  saved(r,"the trade")
  r:go(CAVE,37,9)
  meet(r,CAVE,1)
  check(r.messages["47/6"],"from now on it's photos")
  hour=12
end

os.date=date
T.finish()
