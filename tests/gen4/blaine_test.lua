-- HEARTGOLD_ROM=/path/to/your.nds luajit tests/gen4/blaine_test.lua
-- Cinnabar Island and Blaine's Gym in the Seafoam Islands: Blue on the ruins,
-- the six helpers who stand in the way, the Volcano Badge, Route 19 clear of
-- rocks, and who is where on which day. Real maps, scripts and messages;
-- battles return the result a test asks for. The maps are opened for this test
-- even while the region files keep them shut.
-- TRACE=1 lists every message by bank and number.
local T=require("tests.harness").suite("HeartGold Blaine")
local rom=os.getenv("HEARTGOLD_ROM")
if not rom or rom=="" then T.finish();return end
local Maps=require("src.core.game4.Maps")
for id,row in pairs(Maps.all) do
  if Maps.region[id]=="cinnabar" or Maps.region[id]=="fuchsia" then Maps[id]=row end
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
local delta={up={0,-1},down={0,1},left={-1,0},right={1,0}}

local ISLAND,CENTER,GYM,ROUTE,GATE=57,508,457,91,424
local KANTO,TRAINED=0x4135,0x40FD -- Kanto's Badges, and Red beaten
local METBLUE,BLUEGONE,HIDEBLUE,HIDEBLAINE=0x128,0x129,0x25A,0x27D
local LOCKED,UNLOCKED,WORKMEN,ROAD=0x2F8,0x2F9,0x299,0x29A
local BLAINE,TM50,GOTTM,VOLCANO,EARTH=259,377,0x17D,14,15
local CALLBLAINE,CALLBLUE=30,31

-- Sunday noon, until a test says otherwise.
local date,weekday=os.date,0
os.date=function(format,time)
  local now=date(format,time)
  if type(now)=="table" and not time then now.wday,now.hour=weekday+1,12 end
  return now
end

-- Johto's eight Badges and the first of Kanto's.
local function start(badges,change)
  local p=goldenrod(0,155)
  for b=2,7 do Profile.giveBadge(p,b) end
  for b=8,7+(badges or 0) do Profile.giveBadge(p,b) end
  p.vars[tostring(KANTO)]=badges or 0
  p.map,p.x,p.z,p.dir=CENTER,8,13,"up"
  if change then change(p) end
  local r=Run.new(cart,p,{onMessage=function(s,b,i,text)
    s.order[#s.order+1]=b.."/"..i
    if trace then print("",b.."/"..i,(text:gsub("%s"," "))) end
  end})
  r.order={}
  function r:continue()
    self.game.adopted=nil
    return Run.continue(self)
  end
  return r
end
local function heard(r)
  local list=table.concat(r.order," ")
  r.order={}
  return list
end
local function at(r,id) local o=r.w:object(r.p.map,id);return o.x..","..o.z..","..o.dir end
local function set(p,id,on) p.flags[tostring(id)]=on end

-- 1. Blue on the ruins of Cinnabar: he waits until every Gym but his has lost.
local sides={up={1036,495},right={1035,494}}
for dir,spot in pairs(sides) do
  local r=start(6)
  r:go(ISLAND,spot[1],spot[2])
  heard(r)
  check(r:shown(0) and not r:shown(1),"Blue is there, Blaine is not")
  r:talk(dir)
  eq(heard(r),"519/0 519/1 519/4","six Badges are not enough, from "..dir)
  check(r:flag(METBLUE) and r:shown(0) and not r:flag(BLUEGONE),"and he stays")
  r:talk(dir)
  eq(heard(r),"519/4","the second time he is brief")
  check(r:continue() and r:shown(0),"Continue beside him")
  r=start(7,function(p) set(p,LOCKED,false);set(p,UNLOCKED,true) end)
  r:go(ISLAND,spot[1],spot[2])
  heard(r)
  r:talk(dir)
  eq(heard(r),"519/0 519/1 519/2 519/3","with seven he goes home, from "..dir)
  check(r:at(ISLAND,spot[1],spot[2]) and r.p.dir=="down","the player looks after him")
  check(not r:shown(0) and r:flag(HIDEBLUE) and r:flag(BLUEGONE),"he is gone")
  check(r:flag(LOCKED) and not r:flag(UNLOCKED),"and Viridian's Gym is open")
  check(r:continue() and not r:shown(0),"for good")
  r:go(ISLAND,spot[1],spot[2])
  check(not r:shown(0),"also on the next visit")
end
-- The Pokémon behind makes room for him where it would be in the way.
for _,row in ipairs({{"up",{{1036,496},{1036,495}},"1036,496"},{"up",{{1035,495},{1036,495}},"1036,496"},
  {"right",{{1035,495},{1035,494}},"1034,494"},{"right",{{1034,494},{1035,494}},"1034,494"}}) do
  local r=start(7)
  r:go(ISLAND,row[2][1][1],row[2][1][2])
  r:walk(ISLAND,row[2][2][1],row[2][2][2])
  local f=r.game.follower
  check(f and f.x==row[2][1][1] and f.z==row[2][1][2],"somebody walks behind")
  r:talk(row[1])
  f=r.game.follower
  eq(f and f.x..","..f.z,row[3],"the Pokémon that stood on "..row[2][1][1]..","..row[2][1][2])
end

-- 2. Who is on the island, by day of the week.
for day=0,6 do
  weekday=day
  local r=start(7,function(p) set(p,HIDEBLUE,true);set(p,BLUEGONE,true) end)
  r:go(ISLAND,1036,500)
  check(not r:shown(0) and not r:shown(1),"nobody before the Earth Badge on day "..day)
  r:go(GYM,14,16)
  check(r:shown(0),"Blaine is in his Gym")
  Profile.giveBadge(r.p,EARTH)
  r:go(ISLAND,1036,500)
  eq(r:shown(1),day==2,"Blaine comes on Tuesdays, day "..day)
  eq(r:shown(0),false,"Blue only once Red is beaten")
  r:go(GYM,14,16)
  eq(r:shown(0),day~=2,"and then his Gym is empty")
  r.p.vars[tostring(TRAINED)]=1
  r:go(ISLAND,1036,500)
  eq(r:shown(0),day==5,"Blue comes back on Fridays, day "..day)
  Calls.seek(r.p,CALLBLUE,true)
  r:go(ISLAND,1036,500)
  check(not r:shown(0),"but not while he waits for a rematch")
  r.p.contacts[tostring(CALLBLAINE)]=true
  r:go(ISLAND,1036,500)
  eq(r:shown(1),day==4,"with his number Blaine comes on Thursdays, day "..day)
  r:go(GYM,14,16)
  eq(r:shown(0),day~=4,"and is away from the Gym")
  Calls.seek(r.p,CALLBLAINE,true)
  r:go(ISLAND,1036,500)
  check(not r:shown(1),"nor does he while he waits for a rematch")
  r:go(GYM,14,16)
  check(not r:shown(0),"when he isn't in the Gym either")
end

-- 3. Blaine's number.
do
  weekday=2
  local r=start(8)
  set(r.p,BLUEGONE,true)
  r:go(ISLAND,1034,505)
  heard(r)
  r.refuse[5]=true
  r:talk("right")
  eq(heard(r),"519/10 519/13","No")
  check(not r.p.contacts[tostring(CALLBLAINE)] and r:shown(1),"leaves things as they are")
  r.refuse[5]=nil
  r:talk("right")
  eq(heard(r),"519/14 519/11 519/12","he asks again more briefly")
  check(r.p.contacts[tostring(CALLBLAINE)] and not r:shown(1) and r:flag(HIDEBLAINE),"gives his number and goes")
  check(r:continue() and not r:shown(1),"and stays away")
  -- Later, for a picture. The picture itself is not this test's business.
  weekday=4
  for answer,want in pairs({[false]="519/15 519/16 519/17",[true]="519/15 519/18"}) do
    r:go(ISLAND,1034,505)
    heard(r)
    r.refuse[5]=answer or nil
    r:talk("right")
    eq(heard(r),want,"a picture with Blaine")
    check(r:shown(1) and not r:flag(0x189),"who stays")
  end
  weekday=5
  r.p.vars[tostring(TRAINED)]=1
  for answer,want in pairs({[false]="519/5 519/6 519/7",[true]="519/5 519/8"}) do
    r:go(ISLAND,1036,495)
    heard(r)
    r.refuse[1]=answer or nil
    r:talk("up")
    eq(heard(r),want,"a picture with Blue")
    check(r:shown(0) and not r:flag(0x189),"who stays")
  end
end

-- 4. Signs, and the people of the Pokémon Center.
do
  weekday=0
  local r=start(7)
  r:go(ISLAND,1036,503,"up")
  r:go(ISLAND,1033,497,"up")
  eq(heard(r),"519/20 519/21","signs")
  r:go(CENTER,8,13,"up")
  check(heard(r)~="" and r.p.party[1].hp==r.p.party[1].maxHp,"the nurse")
  eq(r.p.spawn,6,"a blackout still leads to the Center before this one, as in the original")
  for id,text in pairs({[4]="520/1",[5]="520/0"}) do
    r:go(CENTER,1,1)
    local o=r.w:object(CENTER,id)
    for dir,d in pairs(delta) do
      if r.w:canStand(CENTER,o.x-d[1],o.z-d[2]) then
        r:go(CENTER,o.x-d[1],o.z-d[2],dir)
        break
      end
    end
    eq(heard(r),text,"person "..id.." of the Center")
  end
end

-- 5. The Gym. Three of the helpers stand in the way to Blaine; each steps
-- aside once he has lost, to whichever side leaves the player room.
local helpers={ -- person, trainer, flag, first message
  {5,689,0x13B,6},{6,690,0x13C,9},{7,691,0x13D,12},{2,692,0x13E,15},{3,693,0x13F,18},{4,694,0x140,21}}
local aside={[5]="21,14,left",[7]="9,13,up",[2]="15,16,down"}
local function gym(change)
  local r=start(6,change)
  set(r.p,WORKMEN,false);set(r.p,ROAD,true)
  r:go(GYM,14,24)
  heard(r)
  return r
end
do
  local r=gym()
  r:talk("up")
  check(not r:reaches(GYM,13,13),"nobody gets past the helpers")
  local met=0
  for _,h in ipairs(helpers) do
    for dir,d in pairs(delta) do
      r=gym(function(p) for _,o in ipairs(helpers) do if o~=h then set(p,o[3],true) end end end)
      local o=r.w:object(GYM,h[1])
      local x,z=o.x-d[1],o.z-d[2]
      if r.w:canStand(GYM,x,z) then
        met=met+1
        local before=at(r,h[1])
        r.lose[h[2]]=true
        r:go(GYM,x,z,dir)
        eq(r.blackouts,1,"a loss against "..h[2])
        check(not r:flag(h[3]),"which doesn't count")
        r.lose={}
        r:go(GYM,x,z)
        heard(r)
        r:talk(dir)
        eq(heard(r),"53/"..h[4].." 53/"..(h[4]+2),"trainer "..h[2].." from "..dir)
        check(r:flag(h[3]) and r.battles[h[2]]==2,"is beaten")
        local after=at(r,h[1])
        check(after~=before and r:at(GYM,x,z),"and steps aside")
        -- Only the three in narrow places are still aside on the next visit.
        -- The others are back where they were, and the player gets by.
        r:go(GYM,14,24)
        eq(at(r,h[1]),aside[h[1]] or before,"on the next visit")
        check(r:continue(),"Continue in the Gym")
        r:go(GYM,14,24)
        r:walk(GYM,14,23)
      end
    end
  end
  eq(met,23,"sides to meet them from")
  -- On foot from the door, whoever is in the way first.
  r=gym()
  for _,h in ipairs({helpers[4],helpers[1],helpers[3]}) do
    check(not r:reaches(GYM,13,13),"trainer "..h[2].." is still in the way")
    local o,gone=r.w:object(GYM,h[1]),false
    for dir,d in pairs(delta) do
      if not gone and r:reaches(GYM,o.x-d[1],o.z-d[2]) then
        gone=r:walk(GYM,o.x-d[1],o.z-d[2],dir)
      end
    end
    check(gone and r:flag(h[3]),"trainer "..h[2].." can be reached and beaten")
  end
  check(r:reaches(GYM,13,13),"three of them let the player through to Blaine")
end

-- 6. Blaine himself.
local function hall(change)
  return gym(function(p)
    for _,i in ipairs({1,3,4}) do set(p,helpers[i][3],true) end
    if change then change(p) end
  end)
end
do
  local r=hall()
  r:walk(GYM,16,24,"up")
  eq(heard(r),"53/24","the guide before")
  r.lose[BLAINE]=true
  r:walk(GYM,13,13)
  r:talk("up")
  eq(heard(r):match("^%S+"),"53/0","he introduces himself")
  check(r.blackouts==1 and not Profile.hasBadge(r.p,VOLCANO) and r:var(KANTO)==6,"a loss changes nothing")
  check(r:flag(WORKMEN)==false and r:flag(ROAD),"Route 19 is still blocked")
  r.lose={}
  r:go(GYM,14,24);r:walk(GYM,13,13)
  heard(r)
  r:talk("up")
  check(heard(r):find("^53/0 53/1 53/2 53/3 .*53/4$"),"the battle, the Badge and the TM")
  eq(r.battles[BLAINE],2,"one battle more")
  check(Profile.hasBadge(r.p,VOLCANO) and r:var(KANTO)==7,"the Volcano Badge is the seventh of Kanto")
  check(r:count(TM50)==1 and r:flag(GOTTM) and r:flag(0x265),"TM50")
  check(r:flag(WORKMEN) and not r:flag(ROAD),"Route 19 is free")
  for _,h in ipairs(helpers) do check(r:flag(h[3]),"no helper fights any more: "..h[2]) end
  check(r:continue(),"Continue after the Badge")
  r:talk("up")
  eq(heard(r),"53/5","afterwards he only talks")
  r:walk(GYM,16,24,"up")
  eq(heard(r),"53/25","the guide after")
  -- He leaves for good on nobody's account: by day of the week, see above.
  r=hall(function(p) p.inventory[tostring(TM50)]=99 end)
  r:walk(GYM,13,13)
  heard(r)
  r:talk("up")
  check(Profile.hasBadge(r.p,VOLCANO) and not r:flag(GOTTM) and r:count(TM50)==99,"a full Bag gets the Badge only")
  check(not heard(r):find("53/4"),"and no word about the TM")
  r.p.inventory[tostring(TM50)]=nil
  r:talk("up")
  check(r:flag(GOTTM) and r:count(TM50)==1,"which he hands over later")
end

-- 7. Route 19: fences, rocks and workmen between Fuchsia and the sea until
-- Blaine is beaten.
do
  local r=hall()
  local function road()
    local list={}
    for _,o in ipairs(r.w:objects(ROUTE)) do
      if o.flag==0x265 or o.flag==WORKMEN or o.flag==ROAD then list[#list+1]=o.id end
    end
    table.sort(list)
    return table.concat(list," ")
  end
  set(r.p,0x265,false)
  r:go(ROUTE,1204,455)
  eq(road(),"4 5 6 7 13 14","fences and two workmen")
  check(not r:reaches(ROUTE,1205,466),"nobody gets through")
  r:go(GYM,13,13);r:talk("up")
  r:go(ROUTE,1204,455)
  eq(road(),"15 16","two others afterwards")
  check(r:reaches(ROUTE,1205,466) and r:walk(ROUTE,1205,466),"and the way to the sea")
  heard(r)
  r:walk(ROUTE,1201,467,"down")
  eq(heard(r),"740/1","who say so")
  r:go(GATE,2,7,"left")
  eq(heard(r),"741/1","as they do at the gate")
end

-- 8. A new adventure hides everybody who only comes later, and shows Blue,
-- the fences and Articuno.
do
  local p=goldenrod(0,155)
  for _,id in ipairs({ROAD,UNLOCKED}) do check(p.flags[tostring(id)]==true,"hidden from the start: "..id) end
  for _,id in ipairs({HIDEBLUE,LOCKED,WORKMEN,0x265,0x306}) do check(not p.flags[tostring(id)],"there from the start: "..id) end
end

T.finish()
