-- HEARTGOLD_ROM=/path/to/your.nds luajit tests/gen4/kimono_story_test.lua
-- From the Rising Badge to the foot of the Bell Tower's roof, with the real
-- maps, scripts and messages: the Master Ball, the rival before the Dance
-- Theater, the five Kimono Girls, the Bellchime Trail and the climb. Battles
-- return the result a test asks for. The maps are opened for this test even
-- while the region file keeps them shut. The roof has hooh_scene_test.
-- TRACE=1 lists every message by bank and number.
local T=require("tests.harness").suite("HeartGold Kimono Girls story")
local rom=os.getenv("HEARTGOLD_ROM")
if not rom then T.finish();return end
local Maps=require("src.core.game4.Maps")
for id,row in pairs(Maps.all) do if Maps.region[id]=="belltower" then Maps[id]=row end end
local file=assert(io.open(rom,"rb"))
local cart=require("src.import.gen4.Cart").open(file:read("*a"))
file:close()
local Run=require("tests.gen4.support.field_run")
local goldenrod=require("tests.gen4.support.goldenrod_save")
local Events=require("src.core.game4.field.Events")
local HiddenItems=require("src.core.game4.field.HiddenItems")
local Profile=require("src.core.game4.Profile")
local Index=require("src.core.game4.field.ops.Index")
local trace=os.getenv("TRACE")
local check,eq=T.check,T.eq
-- The wing's picture is a piece of its own. Until it is there, only the script
-- runs that it shows itself over (Task_ShowLegendaryWing).
if not Index.ops[774] then
  Index.ops[774]={"ShowLegendaryWing","h",run=function(s) s:flush();s:execute(3,1) end}
end

local date,day,weekday,hour=os.date,20261228,2,nil
os.date=function(format,time)
  if format=="%Y%m%d" then return tostring(day) end
  local now=date(format,time)
  if format=="*t" and not time then now.wday,now.hour=weekday,hour or now.hour end
  return now
end

local LAB,NEWBARK,CITY,THEATER,STATION,HALL,TRAIL,ROOF=61,60,78,86,83,216,6,340
local MORTY="37"
local floors={111,332,333,334,335,336,337,338,339,341}
local ELM,EAST,FRIEND,RIVAL,GIRLS,TOWER,MONK=0x4108,0x4081,0x407B,0x4079,0x410C,0x40FA,0x40F3
local WING,BELL,BIRD,CAUGHT=0x93,0x103,0x108,0x116
local MASTER_BALL,CLEAR_BELL=1,474
-- Zuki, Naoko, Miki, Sayo and Kuni, as they come.
local sisters={162,160,164,161,163}
local order=table.concat(sisters," ")
local delta={up={0,-1},down={0,1},left={-1,0},right={1,0}}

-- All eight Badges, the Den and the Radio Tower behind the player: what the
-- Shrine's script leaves (scr_seq_D44R0103), and Ecruteak's story done.
local function start(sprite,starter,change)
  local p=goldenrod(sprite,starter)
  for i=2,7 do Profile.giveBadge(p,i) end
  for _,id in ipairs({0x85,0x89,0x8A,0x1C2,0x318,0xA2,0xA6,WING,0x998,0xEA,741,570,0x247}) do p.flags[tostring(id)]=true end
  for _,id in ipairs({521,422}) do p.flags[tostring(id)]=false end
  for _,v in ipairs({{0x410A,2},{0x40C4,1},{0x40C3,1},{FRIEND,1},{ELM,8},{EAST,1},{RIVAL,2},{GIRLS,3},{0x4090,1}}) do
    p.vars[tostring(v[1])]=v[2]
  end
  p.inventory["483"]=1
  p.map,p.x,p.z,p.dir=NEWBARK,684,395,"up"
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
-- As the scenes before leave it.
local function invited(p)
  p.vars[tostring(ELM)],p.vars[tostring(EAST)],p.vars[tostring(FRIEND)]=9,2,2
  p.vars[tostring(RIVAL)]=3
  p.flags["422"],p.flags["571"],p.flags["744"]=true,true,false
  p.inventory["1"]=1
end
local function awaited(p)
  invited(p)
  p.vars[tostring(RIVAL)],p.vars[tostring(GIRLS)]=4,4
  p.flags["572"],p.flags["577"]=false,true
end
local function proven(p)
  awaited(p)
  p.vars[tostring(GIRLS)],p.vars[tostring(TOWER)]=6,1
  p.flags["572"],p.flags["576"],p.flags["580"],p.flags[tostring(BELL)]=true,true,false,true
  p.inventory[tostring(CLEAR_BELL)]=1
end
local function forget(r) r.messages,r.said,r.sounds={},"",r.sounds end
local function saved(r,name) check(r:continue(),"Continue keeps everything: "..name) end
local function where(r,id) local o=r.w:object(r.p.map,id);return o.x..","..o.z.." "..o.dir end

-- 1. The lab. Everyone is glad, and it happens once.
for _,who in ipairs({{0,155},{97,152},{0,158}}) do
  local r=start(who[1],who[2])
  local girl=who[1]==97 and 1 or 0
  r:press("up");r:press("up")
  local names={}
  for _,n in ipairs({58,60}) do names[#names+1]=" 543/"..n+girl end
  eq(r.said,table.concat(names).." 40/25 40/89 543/"..62+girl.." 543/"..64+girl.." 543/"..67+girl.." 543/69","the whole scene in the lab")
  check(r:at(LAB,4,7) and r.p.dir=="up","in front of the Professor")
  eq(where(r,0),"4,5 down","who stays at his desk")
  check(r:count(MASTER_BALL)==1 and not r:shown(3),"the Master Ball, and the friend has gone")
  check(r:var(ELM)==9 and r:var(RIVAL)==3 and r:var(EAST)==2 and r:var(FRIEND)==2,"the story goes on")
  check(r:flag(571) and not r:flag(744) and r:flag(422),"who is where")
  check(r.sounds[1538],"the friend is heard leaving")
  saved(r,"after the Master Ball")
  forget(r)
  r:walk(LAB,4,6,"up")
  eq(r.said," 543/69","the Professor says it again")
  r:go(LAB,4,13)
  check(r:count(MASTER_BALL)==1 and not r:shown(3),"once only")
end

-- 2. The way east out of New Bark stays shut. Mom first, then the friend.
for row=398,402 do
  local r=start(row%2*97,155)
  r:go(NEWBARK,699,row)
  local lines={}
  for i=1,4 do
    forget(r)
    r:walk(NEWBARK,699,row)
    r:press("right")
    lines[i]=r.said
    check(r.p.x<700 and r:var(EAST)==1,"Mom keeps the player from row "..row)
  end
  eq(table.concat(lines,"/")," 542/21 542/22/ 542/23/ 542/24/ 542/24","with fewer words every time, row "..row)
  check(not r:shown(6),"she goes back inside")
  saved(r,"after Mom")
  r=start(row%2*97,155,invited)
  r:go(NEWBARK,699,row)
  local girl=r.p.sprite==97 and 1 or 0
  forget(r)
  r:press("right")
  eq(r.said," 542/"..27+girl.." 542/"..29+girl,"the friend sends the player to Ecruteak, row "..row)
  check(r:at(NEWBARK,698,row) and r:var(EAST)==2,"two steps back, row "..row)
end

-- 3. The rival, thrown out of the Dance Theater.
for _,who in ipairs({{0,152},{97,155}}) do
  local r=start(who[1],who[2],invited)
  r:go(CITY,397,176)
  r:walk(CITY,397,175)
  forget(r)
  r:press("up")
  eq(r.said," 612/16 612/17 612/18","the rival has been beaten")
  check(r:at(CITY,397,176) and r.p.dir=="left","he pushes the player two tiles back")
  check(not r:shown(6) and r:var(RIVAL)==4 and r:var(GIRLS)==4,"he leaves")
  check(not r:flag(572) and r:flag(577) and r:flag(575),"and only the Kimono Girls are inside")
  check(r.sounds[1537],"with a thud")
  saved(r,"after the rival")
  forget(r)
  r:walk(CITY,397,174)
  eq(r.said,"","once only")
end

-- 4. Five battles in a row. Whatever is lost in one is missing in the next.
local function sting(r)
  local challenge=r.game.challenge
  r.order={}
  r.game.challenge=function(game,kind,id,after,second)
    r.order[#r.order+1]=id
    r.hp=r.hp or {}
    r.hp[#r.hp+1]=r.p.party[1].hp
    r.p.party[1].hp=r.p.party[1].hp-1
    r.p.hp=r.p.party[1].hp
    return challenge(game,kind,id,after,second)
  end
end
do
  local r=start(97,155,awaited)
  r:go(CITY,397,174)
  r.no["618/11"]=true
  forget(r)
  r:press("up")
  eq(r.said," 618/11 618/14","not yet ready")
  check(r:at(THEATER,7,7) and r.p.dir=="up" and r:var(GIRLS)==5 and not next(r.battles),"no battle without a yes")
  saved(r,"before the Kimono Girls")
  -- The other four send the player to Zuki.
  for _,at in ipairs({{3,2,7,"up"},{4,4,6,"up"},{7,10,6,"up"},{8,12,7,"up"}}) do
    forget(r)
    r:walk(THEATER,at[2],at[3],at[4])
    eq(r.said," 618/19","Kimono Girl "..at[1].." waits")
  end
  -- Zuki asks again, from whichever side.
  for _,side in ipairs({{7,7,"up"},{6,6,"right"},{8,6,"left"},{7,5,"down"}}) do
    r.no["618/13"]=true
    forget(r)
    check(r:reaches(THEATER,side[1],side[2]),"a way to Zuki, side "..side[3])
    r:walk(THEATER,side[1],side[2],side[3])
    eq(r.said," 618/13 618/14","Zuki asks, side "..side[3])
    r.no["618/13"]=nil
    r.lose[162]=true
    local n=r.blackouts
    r:talk(side[3])
    check(r.blackouts==n+1 and r:var(GIRLS)==5 and r:count(CLEAR_BELL)==0,"a loss to Zuki, side "..side[3])
    check(r.p.map~=THEATER and r.p.party[1].hp==r.p.party[1].maxHp,"ends in the Center")
    r.lose={}
    r:go(THEATER,7,16)
  end
end
for lost=1,5 do
  local r=start(lost%2*97,152,awaited)
  sting(r)
  r.lose[sisters[lost]]=true
  r:go(CITY,397,174)
  r:press("up")
  check(r.blackouts==1 and #r.order==lost,"beaten by number "..lost)
  check(r:var(GIRLS)==5 and r:var(TOWER)==0 and not r:flag(BELL),"which decides nothing")
  saved(r,"after the blackout")
  r.lose,r.order,r.hp={},{},{}
  r:go(THEATER,7,16)
  r:walk(THEATER,7,7,"up")
  eq(table.concat(r.order," "),order,"the next try begins with Zuki again")
  check(r:var(GIRLS)==6,"and can be won")
end
for _,who in ipairs({{0,155},{97,158}}) do
  local r=start(who[1],who[2],awaited)
  sting(r)
  r:go(CITY,397,174)
  forget(r)
  r:press("up")
  eq(table.concat(r.order," "),order,"five sisters in a row")
  local full=r.p.party[1].maxHp
  for i,hp in ipairs(r.hp) do eq(hp,full-i+1,"nobody heals the party before battle "..i) end
  eq(r.p.party[1].hp,full-5,"nor after them")
  eq(r.said," 618/11 618/45 618/15 618/16 618/17 618/18 618/20 40/28 40/89 618/21 618/23","every word")
  check(r:count(CLEAR_BELL)==1 and r:flag(BELL),"the Clear Bell")
  check(r:var(GIRLS)==6 and r:var(TOWER)==1 and r:flag(572) and r:flag(576) and r:flag(580)==false,"on to the Bell Tower")
  for _,id in ipairs({3,4,5,7,8,10,11}) do check(not r:shown(id),"person "..id.." has left") end
  check(not r.w.quake,"the ground is still")
  saved(r,"with the Clear Bell")
  forget(r)
  r:walk(THEATER,7,16)
  r:press("down");r:press("down")
  check(r.p.map==CITY and r.said=="","nothing more here")
  r:go(THEATER,7,15)
  check(r.said=="" and not r:shown(10),"nor on the next visit")
end

-- 5. Behind the Barrier Station lie the corridor and the Bellchime Trail.
do
  local r=start(0,155,function(p) proven(p);p.badgeSet["3"]=nil end)
  r:go(STATION,15,8,"up")
  eq(r.said," 616/0","no way through without the Fog Badge")
  check(not r:reaches(HALL,3,18),"the monk is in the way")
  Profile.giveBadge(r.p,3)
  forget(r)
  r:talk("up")
  check(r.said==" 616/2" and where(r,0)=="16,6 left","with it he steps aside")
  forget(r)
  r:walk(STATION,15,6,"right")
  eq(r.said," 616/4","and wishes well")
  saved(r,"past the monk")
  forget(r)
  r:walk(HALL,3,18)
  r:walk(TRAIL,10,9)
  check(r:reaches(floors[1],15,25) and not r:shown(0),"the trail to the tower, without Morty")
  -- Coming back he stands there again, and moves the other way.
  r:walk(STATION,15,6,"down")
  check(r.said=="" and where(r,0)=="16,8 left","from behind he only makes room")
  for _,row in ipairs({{false,6},{BELL,8},{BIRD,9}}) do
    r.p.flags[tostring(BELL)]=row[1]==BELL
    if row[1] then r.p.flags[tostring(row[1])]=true end
    r:go(STATION,3,3,"up")
    check(r.messages["616/"..row[2]],"the monk to the west says 616/"..row[2])
  end
  r:go(STATION,15,8)
  eq(where(r,0),"16,8 left","after Ho-Oh nobody stands in the way")
  r:walk(STATION,15,8,"right")
  check(r.messages["616/5"] and r:reaches(HALL,3,18),"and he is moved")
  r:go(STATION,9,3,"up")
  check(r.messages["616/10"],"the third one knows both legends")
end
-- Morty walks the trail once Lance is beaten, on Mondays and Tuesdays until
-- his number is in the Pokégear, then on Fridays.
do
  local r=start(97,152,proven)
  local function visit(on)
    weekday=on+1
    r:go(TRAIL,29,11)
    return r:shown(0)
  end
  check(not visit(1) and not visit(5),"no Morty before the League")
  r.p.flags[tostring(0x964)]=true
  for i=0,15 do Profile.giveBadge(r.p,i) end
  local days={}
  hour=20
  for i=0,6 do days[#days+1]=visit(i) and i or nil end
  eq(table.concat(days," "),"1 2","the days he is here")
  visit(1)
  r.no["59/0"]=true
  forget(r)
  r:walk(TRAIL,29,11,"right")
  eq(r.said," 59/0 59/3","no numbers yet")
  r.no={}
  forget(r)
  r:talk("right")
  eq(r.said," 59/4 59/1 59/2","asked again, the numbers are exchanged")
  check(r.p.contacts[MORTY],"in the Pokégear")
  check(not r:shown(0) and r:flag(714),"and he goes")
  saved(r,"after Morty")
  days={}
  for i=0,6 do days[#days+1]=visit(i) and i or nil end
  eq(table.concat(days," "),"5","later he comes on Fridays")
  weekday,hour=2,nil
end

-- 6. The Bell Tower. Its monk lets nobody up without the Rainbow Wing.
local gates={{7,12},{8,12},{9,12},{12,7},{12,8},{12,9},{12,10}}
for i,at in ipairs(gates) do
  local r=start(i%2*97,158,function(p) proven(p);p.flags[tostring(WING)]=nil end)
  local face=at[1]==12 and "left" or "up"
  local d=delta[face]
  r:go(floors[1],at[1]-d[1],at[2]-d[2])
  forget(r)
  r:press(face)
  eq(r.said," 57/0","he bars the way from "..at[1]..","..at[2])
  check(r:at(floors[1],at[1]-d[1],at[2]-d[2]) and r.p.dir==face,"one step back at "..at[1]..","..at[2])
  eq(where(r,0),"8,8 down","he returns to his place from "..at[1]..","..at[2])
  eq(r:var(MONK),0,"nothing has changed")
  r.p.flags[tostring(WING)]=true
  forget(r)
  r:press(face)
  eq(r.said," 57/2 57/3","the Rainbow Wing opens the way at "..at[1]..","..at[2])
  check(r:var(MONK)==1 and r:at(floors[1],at[1],at[2]),"for good")
  check(r:reaches(floors[2],10,8),"up the stairs from "..at[1]..","..at[2])
  saved(r,"past the monk of the tower")
end
do
  local r=start(0,155,function(p) proven(p);p.vars[tostring(MONK)]=1 end)
  for _,row in ipairs({{nil,3},{0x105,4},{BIRD,5},{CAUGHT,6}}) do
    if row[1] then r.p.flags[tostring(row[1])]=true end
    r:go(floors[1],8,9,"up")
    check(r.messages["57/"..row[2]],"the monk says 57/"..row[2])
  end
end

-- 7. On foot from the station to the roof: every floor, the panels between
-- the seventh and the ninth, every Ball and hidden item.
do
  local r=start(97,152,proven)
  r:go(STATION,15,8,"up")
  r:walk(TRAIL,10,9)
  local found,balls=0,0
  local function search()
    local map=r.p.map
    for _,b in ipairs(Events.mapData(r.ev,map).background) do
      if b.kind==2 then
        local item,n=HiddenItems[b.id],nil
        n=r:count(item)
        for _,dir in ipairs({"up","down","left","right"}) do
          local x,z=b.x-delta[dir][1],b.z-delta[dir][2]
          if r.w:canStand(map,x,z) and r:reaches(map,x,z) then r:walk(map,x,z,dir);break end
        end
        check(r:count(item)==n+1 and r:flag(b.id-7200),"hidden item "..b.id.." on map "..map)
        found=found+1
      end
    end
    for _,o in ipairs(r.w:objects(map)) do
      if o.item then
        local n=r:count(o.item)
        for _,dir in ipairs({"up","down","left","right"}) do
          local x,z=o.x-delta[dir][1],o.z-delta[dir][2]
          if r.w:canStand(map,x,z) and r:reaches(map,x,z) then r:walk(map,x,z,dir);break end
        end
        check(r:count(o.item)==n+o.quantity and not r:shown(o.id),"Ball "..o.id.." on map "..map)
        balls=balls+1
      end
    end
  end
  search()
  local stand={{15,25},{10,8},{14,25},{23,8},{7,8},{14,25},{7,19},{15,25},{11,23},{12,17}}
  for i,map in ipairs(floors) do
    r:walk(map,stand[i][1],stand[i][2])
    search()
    saved(r,"on map "..map)
  end
  check(found==8 and balls==12,"eight hidden items and twelve Balls: "..found.." "..balls)
  r:walk(ROOF,15,23)
  check(r:flag(0x105),"on the roof")
  r:walk(ROOF,15,21)
  check(not r.game.follower,"where the partner stays in its Ball")
  check(r:var(TOWER)==1 and not r:flag(0x10A),"the Kimono Girls are waiting")
  for id=0,4 do check(r:shown(id),"Kimono Girl "..id.." is up here") end
  check(not r:shown(5),"Ho-Oh isn't")
  saved(r,"on the roof")
  r:walk(floors[10],14,25)
  r:press("left")
  check(r.game.follower~=nil,"back under a roof it comes out")
  -- And all the way down again, where the monk stands in the way once more.
  r:walk(STATION,15,6,"down")
  r:walk(CITY,392,154)
  check(r:var(TOWER)==1,"out again")
end

-- 8. What they say once Ho-Oh has been met. The scene on the roof brings the
-- Kimono Girls home.
do
  local r=start(0,155,function(p)
    proven(p)
    p.flags[tostring(BIRD)],p.flags["572"]=true,false
  end)
  for _,row in ipairs({{3,2,7,40},{4,4,6,41},{7,10,6,43},{8,12,7,44},{10,7,7,42}}) do
    r:go(THEATER,row[2],row[3],"up")
    check(r.messages["618/"..row[4]],"Kimono Girl "..row[1].." says 618/"..row[4]..": "..r.said)
    forget(r)
  end
  check(r:flag(0x107) and not next(r.battles),"and no more battles")
  r:go(LAB,6,6,"up")
  check(r.messages["543/70"],"the Professor has heard of it: "..r.said)
end

os.date=date
T.finish()
