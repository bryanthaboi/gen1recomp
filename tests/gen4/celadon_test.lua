-- HEARTGOLD_ROM=/path/to/your.nds luajit tests/gen4/celadon_test.lua
-- Celadon City, its Gym, store and flats, and Cycling Road with its gates, with
-- the real maps, scripts and messages. The maps are opened for this test even
-- while maps/celadon.lua keeps them shut.
-- TRACE=1 lists every message by bank and number.
local T=require("tests.harness").suite("HeartGold Celadon and Cycling Road")
local rom=os.getenv("HEARTGOLD_ROM")
if not rom then T.finish();return end
local Maps=require("src.core.game4.Maps")
local mine={}
for id,row in pairs(Maps.all) do if Maps.region[id]=="celadon" then Maps[id],mine[#mine+1]=row,id end end
table.sort(mine)
local file=assert(io.open(rom,"rb"))
local cart=require("src.import.gen4.Cart").open(file:read("*a"))
file:close()
local Run=require("tests.gen4.support.field_run")
local goldenrod=require("tests.gen4.support.goldenrod_save")
local Scripts=require("tests.gen4.support.scripts")
local Actors=require("src.core.game4.Actors")
local Bag=require("src.core.game4.Bag")
local Certificate=require("src.core.game4.Certificate")
local Mart=require("src.core.game4.Mart")
local Movement=require("src.core.game4.field.Movement")
local Records=require("src.core.game4.Records")
local Roster=require("src.core.game4.battle.Roster")
local Spawns=require("src.core.game4.field.Spawns")
local Travel=require("src.core.game4.field.Travel")
local World=require("src.core.game4.World")
local trace=os.getenv("TRACE")
local check,eq,same=T.check,T.eq,T.same

local date,weekday,hour=os.date,3,10
os.date=function(format,time)
  if format=="%Y%m%d" then return "20261230" end
  local now=date(format,time)
  if format=="*t" and not time then now.wday,now.hour=weekday+1,hour end
  return now
end
-- What scripts roll next, by the highest number they can get.
local rolls,roll={},math.random
math.random=function(a,b)
  if a==0 and rolls[b] then return rolls[b] end
  if not a then return roll() end
  if not b then return roll(a) end
  return roll(a,b)
end

local CITY,GYM,CENTER,BASEMENT,HOUSE,RESTAURANT=55,395,393,394,415,383
local EAST,WEST,ROAD,SOUTH,GATE,SOUTHGATE=422,24,25,26,421,423
local STORE,LIFT={370,371,372,373,374,375},442
local FLAT={376,377,378,379,380}
local LEFT,RIGHT=443,444
local LOCK=0x149
local function start(map,x,z,change,opts)
  local p=goldenrod(opts and opts.sprite or 0,155)
  p.map,p.x,p.z,p.dir,p.money=map,x,z,"down",50000
  p.inventory["450"]=1
  if change then change(p) end
  local r=Run.new(cart,p,{onMessage=function(s,b,i,text)
    if trace then print("",b.."/"..i,"map "..s.p.map,text) end
    s.question=b.."/"..i
    s.order[#s.order+1]=s.question
  end})
  r.no,r.order={},{}
  r.refuse=setmetatable({},{__index=function() return r.no[r.question] end})
  return r
end
local function forget(r) r.messages,r.order,r.sounds={},{},{} end
local function said(r,...)
  for _,id in ipairs({...}) do if not r.messages[id] then return false end end
  return true
end
-- Through a door or off a mat: the same direction until the map changes.
local function leave(r,dir)
  local from=r.p.map
  for _=1,3 do if r.p.map==from then r:press(dir) end end
  return r.p.map
end
-- One tile. From a standstill the Bicycle turns first.
local function ride(r,dir) return r:press(dir) or r:press(dir) end
local function badges(...)
  local list={...}
  return function(p) for _,id in ipairs(list) do p.badgeSet[tostring(id)]=true end end
end

-- ------- every script

do
  local world=World.new(cart)
  local count=0
  for _,map in ipairs(mine) do
    for _,s in ipairs(Scripts.of(world,cart,map)) do if s.id>0 and s.id<65535 then
      count=count+1
      local ops,unknown=Scripts.read(cart,map,s.id)
      check(ops,"map "..map.." has script "..s.id)
      for op,at in pairs(unknown or {}) do
        -- The link and Wi-Fi desks belong to piece 10.14, and the deliveryman
        -- is there for an event only.
        check(s.id>=9000 and s.id<9300 or s.id==10201,("unknown command %d at %s: map %d, %s"):format(op,at,map,s.what))
      end
    end end
  end
  check(count>150,"scripts read ("..count..")")
end

-- ------- the gates of Cycling Road

local function dismount(r)
  -- What the Bag does with the Bicycle.
  local panel=require("tests.gen4.support.bag"){player=r.p,game=r.game,items={450},selection=1,pocket=8,cart=cart,messages=r.game.dialogue,
    audio=r.game.audio,onClose=function() end}
  Bag.keypressed(panel,"z");Bag.keypressed(panel,"z")
  return panel.notice
end
local cant=require("src.core.game4.Dialogue").new(cart):message(10,57)

do
  local r=start(EAST,1160,276)
  r:walk(EAST,1159,276)
  eq(leave(r,"left"),GATE,"into the gate from the east")
  r:walk(GATE,6,7)
  check(not r.messages["356/1"],"nobody minds up to there")
  forget(r)
  r:press("left")
  check(said(r,"356/1"),"on foot the guard calls out")
  check(r:at(GATE,6,7),"and sends the player back a step")
  eq(r:var(0x4129),0,"nothing has begun")
  Travel.set(r.game,"bike")
  forget(r)
  ride(r,"left")
  check(not r.messages["356/1"] and r:at(GATE,5,7),"on the Bicycle there is no objection")
  eq(r:var(0x4129)..r:var(0x412A)..tostring(r:flag(LOCK)),"11true","the lock is on")
  eq(dismount(r),cant,"no getting off in the gate")
  eq(r.p.travel,"bike","still riding")
  r.p.song=nil -- Run:continue arrives by a warp, which ends the tune
  check(r:continue(),"Continue in the gate")
  check(r.game.bikeLocked,"it locks again")
  r:walk(GATE,2,7)
  eq(leave(r,"left"),WEST,"out in the west")
  eq(r.p.travel,"bike","on the Bicycle")
  eq(dismount(r),cant,"no getting off on Route 16")
  eq(r.p.travel,"bike","still riding there")
  local refused={Travel.refusal(r.game)}
  same(refused,{10,57},"the Bag's words")
  r.p.flags["2401"]=true
  same({Travel.refusal(r.game)},{10,118},"with someone along, that comes first")
  r.p.flags["2401"]=nil
  eq(leave(r,"right"),GATE,"back into the gate")
  eq(dismount(r),cant,"still locked")
  r:walk(GATE,5,7)
  eq(dismount(r),cant,"until the line")
  ride(r,"right")
  eq(r:var(0x4129)..r:var(0x412A)..tostring(r:flag(LOCK)),"00false","the lock is off")
  eq(dismount(r),nil,"now it is allowed")
  eq(r.p.travel,nil,"on foot")
  r:walk(GATE,9,7)
  eq(leave(r,"right"),EAST,"and out again")
end

-- From the south, and all the way over the road.
do
  local r=start(SOUTH,1164,426)
  eq(leave(r,"left"),SOUTHGATE,"into the gate of Route 18")
  r:walk(SOUTHGATE,6,7)
  forget(r)
  r:press("left")
  check(said(r,"359/1") and r:at(SOUTHGATE,6,7),"no way through on foot")
  Travel.set(r.game,"bike")
  r:walk(SOUTHGATE,2,7)
  eq(leave(r,"left"),SOUTH,"out on the other side")
  eq(dismount(r),cant,"locked on Route 18 as well")
  local fights=0
  local names={}
  r:walk(ROAD,1135,301)
  for _,n in pairs(r.battles) do fights=fights+n end
  check(fights>0,"bikers on the way up ("..fights..")")
  eq(r.p.travel,"bike","up the whole slope")
  eq(dismount(r),cant,"nobody gets off on Route 17")
  check(r:continue() and r.game.bikeLocked,"Continue on the slope keeps the lock")
  r:walk(WEST,1150,276)
  eq(dismount(r),cant,"nor on Route 16 above it")
  leave(r,"right")
  r:walk(GATE,9,7)
  eq(leave(r,"right"),EAST,"through to Celadon's side")
  eq(dismount(r),nil,"where it ends")
end

-- East of the southern gate nothing is locked. A warp ends it anyway.
do
  local r=start(SOUTH,1170,426,function(p) p.travel="bike" end)
  eq(r.game.bikeLocked,nil,"Route 18 by itself")
  r:go(ROAD,1135,320)
  check(r.game.bikeLocked,"Route 17 always")
  r:go(CITY,1231,239)
  eq(r.game.bikeLocked,nil,"not in Celadon")
end

-- ------- the slope, frame by frame

do
  local held
  local r=start(ROAD,1131,320,function(p)
    p.travel="bike"
    for id=300,600 do p.trainers[tostring(id)]=true end
  end)
  local game,p=r.game,r.p
  game.audio.update,game.audio.ambient=function() end,function() end
  game.scene.height=function() return 0 end
  local bumps=0
  function game.effect(_,id) if id=="bump" then bumps=bumps+1 end end
  local function hold(key)
    if held then game.input:keyreleased(held) end
    held=key
    if key then game.input:keypressed(key) end
  end
  local function tick(n) for _=1,n or 1 do game:update(1/60) end end
  local function tiles(n)
    local list,last={},0
    local x,z=p.x,p.z
    for i=1,400 do
      tick()
      if p.x~=x or p.z~=z then
        x,z=p.x,p.z
        list[#list+1],last=i-last,i
        if #list==n then break end
      end
    end
    return table.concat(list," ")
  end
  tick(1)
  check(p.dir=="down" and game.motion,"it rolls without any input")
  tiles(1)
  eq(tiles(5),"4 4 4 4 4","at full speed from the first tile, two field updates each")
  eq(p.x,1131,"straight south")
  eq(p.bikeSteps,nil,"rolling isn't counted")
  local z=p.z
  hold("up")
  tiles(3)
  check(p.dir=="up","holding up turns around")
  check(p.z<z+3,"and rides up")
  hold();tiles(2)
  local at=p.z
  tiles(4)
  check(p.dir=="down" and p.z==at+4,"letting go rolls down again")
  hold("left");tiles(3)
  check(p.dir=="left" and p.x<1131,"left goes left")
  hold();tiles(2)
  eq(p.dir,"down","then south")
  -- Into a wall. Without another tile to go to it stands still, quietly.
  local w=r.w
  local step=World.step
  local wall=p.z+6
  function w.step(self,map,x,z2,dir,...)
    if dir=="down" and z2>=wall then return end
    return step(self,map,x,z2,dir,...)
  end
  bumps,p.x=0,1132
  p.dir="up"
  tick(200)
  eq(p.z,wall,"until something is in the way")
  check(not game.motion and p.dir=="down","facing south")
  eq(bumps,0,"without a sound")
  eq(game.bike,nil,"and without speed")
  w.step=nil
  local before=p.z
  tick(30)
  check(p.z>before,"and on, as soon as it is free")
  -- On foot, or without the lock, nothing rolls.
  Travel.set(game,nil);tick(40)
  local rest=p.z
  tick(40)
  eq(p.z,rest,"nobody slides on foot")
  Travel.set(game,"bike")
  game.bikeLocked=nil;tick(40)
  eq(p.z,rest,"or without the lock")
  game.bikeLocked=true
  -- Off the end of the slope it slows down like any other ride.
  p.x,p.z=1134,411
  tiles(4)
  eq(p.z,415,"the last tile of the slope")
  tick(60)
  check(not game.motion,"it comes to rest")
  check(p.z>415 and p.z<420,"a few tiles on ("..p.z..")")
  -- Opening the menu holds it, and a talk does too.
end

-- ------- the house on Route 16

do
  local r=start(EAST,1153,259)
  r:press("up")
  eq(r.p.map,HOUSE,"the house by the Cut tree")
  forget(r)
  r:go(HOUSE,5,4,"down")
  check(said(r,"355/0"),"about Fuchsia City")
  r.no["355/1"]=true
  r:go(HOUSE,8,4,"down")
  check(said(r,"355/1","355/3") and not r.p.sayings,"no, thanks")
  r.no={}
  local learnt={}
  for day=1,32 do
    r.p.flags[tostring(0xABA)]=nil
    forget(r)
    r:talk("down")
    check(said(r,"355/2"),"a saying on day "..day)
    learnt[r.p.sayings[day]]=true
    local text=r.game.dialogue:message(290,r.p.sayings[day])
    check(r.messages["355/2"]:find(text,1,true),"which she says: "..text)
    forget(r)
    r:talk("down")
    check(said(r,"355/4") and #r.p.sayings==day,"one a day")
  end
  for n=0,31 do check(learnt[n],"saying "..n) end
  r.p.flags[tostring(0xABA)]=nil
  forget(r)
  r:talk("down")
  check(said(r,"355/5") and #r.p.sayings==32,"then there are none left")
  check(r:continue() and #r.p.sayings==32,"Continue keeps them")
end
-- The wild tree and the item behind it.
do
  local r=start(EAST,1166,264,function(p) p.party[1].moves={15};p.party[1].pp={} Roster.prepare(cart,p) end)
  r:talk("right")
  check(said(r,"211/0","211/1"),"the tree can be cut")
  check(not r:shown(0),"and is gone")
end

-- ------- the city

do
  local r=start(CITY,1231,239)
  eq(r.p.spawn,Spawns.center(CITY) or r.p.spawn,"no new place to wake up outdoors")
  for _,row in ipairs({{370,1201,237},{376,1218,237},{393,1231,237},{395,1201,266},{383,1225,261}}) do
    r:go(CITY,row[2],row[3]+1)
    r:press("up")
    eq(r.p.map,row[1],"the door at "..row[2]..","..row[3])
    r:press("down");if r.p.map~=CITY then r:press("down") end
    check(r:at(CITY,row[2],row[3]+1) or r:at(CITY,row[2],row[3]),"and out again")
  end
  -- Those two are the Game Corner's.
  for _,x in ipairs({1218,1223}) do check(r:reaches(CITY,x,250),"a way to the door at "..x) end
  for id,n in pairs({[1]="491/0",[2]="491/1",[6]="491/5",[8]="491/7",[9]="491/8",[3]="491/2",[7]="491/6",[5]="491/4",
      [4]="491/3"}) do
    r:go(CITY,1231,239)
    for _,o in ipairs(r.w:objects(CITY)) do if o.script==id then
      forget(r)
      r:go(CITY,o.x,o.z-1,"down")
      if not next(r.messages) then r:go(CITY,o.x-1,o.z,"right") end
    end end
    check(said(r,n),"script "..id.." says "..n)
  end
  r:walk(CITY,1196,226,"left")
  eq(r:count(394),1,"TM67 in the northwest")
  r:go(CITY,1229,272,"right")
  eq(r:count(51),1,"a hidden PP Up")
  forget(r);r:talk("right")
  eq(r:count(51),1,"only one")
  for _,sign in ipairs({{1204,245,30},{1219,252,34},{1229,252,35},{1220,237,33},{1204,268,31},{1203,238,32}}) do
    forget(r)
    r:go(CITY,sign[1],sign[2]+1,"up")
    check(said(r,"491/"..sign[3]),"sign "..sign[3])
  end
end

-- Cameron on Tuesdays and Fridays, and on Fridays in the store as well.
for day=0,6 do
  weekday=day
  local r=start(CITY,1231,239)
  eq(r:shown(13),day==2 or day==5,"Cameron in the city on day "..day)
  r:go(STORE[2],6,9)
  eq(r:shown(4),day==5,"Cameron in the store on day "..day)
end
weekday=5
do
  local r=start(CITY,1200,257)
  r.no["30/0"]=true
  r:talk("up")
  check(said(r,"30/0","30/5"),"no photo, then")
  r.no={};forget(r)
  r:talk("up")
  check(said(r,"30/0","30/1","30/2"),"a photo")
  check(r:shown(13),"he stays afterwards")
end

-- Erika and Jasmine at the weekend, from 14 to 16 o'clock, after the Earth Badge.
for _,case in ipairs({{6,14,true},{0,15,true},{6,16,true},{6,13,false},{0,17,false},{1,15,false},{5,15,false}}) do
  weekday,hour=case[1],case[2]
  local r=start(CITY,1231,239,badges(15))
  eq(r:shown(9),case[3],"Erika on day "..weekday.." at "..hour)
  eq(r:shown(10),case[3],"with Jasmine")
  eq(start(GYM,7,45,badges(15)):shown(8),not case[3],"who is not in her Gym then")
end
weekday,hour=6,15
do
  local r=start(CITY,1231,239)
  check(not r:shown(9),"not before the Earth Badge")
  check(start(GYM,7,45):shown(8),"she is in the Gym")
  r=start(CITY,1231,239,badges(15))
  r:go(CITY,1200,252,"up")
  check(said(r,"491/9","491/18"),"the two of them talk")
  r.no["491/19"]=true
  r:talk("up")
  local function number()
    for id in pairs(r.p.contacts) do if tonumber(id)>7 then return id end end
  end
  check(said(r,"491/19","491/22") and not number(),"her number? No")
  r.no={};forget(r)
  r:walk(CITY,1201,252,"up")
  check(said(r,"491/29"),"Jasmine by herself")
  r:walk(CITY,1200,252,"up")
  check(said(r,"491/23","491/20","491/21"),"she asks again")
  check(not r:shown(9) and not r:shown(10),"they leave")
  check(number(),"her number is in the Pokégear")
  -- From now on on Mondays, alone.
  weekday=1
  r:go(CITY,1231,239)
  check(r:shown(9) and not r:shown(10),"on Mondays she is alone")
  forget(r)
  r.no["491/24"]=true
  r:go(CITY,1200,252,"up")
  check(said(r,"491/24","491/27"),"no photo")
  r.no={};forget(r)
  r:talk("up")
  check(said(r,"491/24","491/25","491/26"),"a photo with Erika")
  r:go(GYM,7,45)
  check(not r:shown(8),"her Gym is without her")
  weekday=2
  r:go(GYM,7,45)
  check(r:shown(8),"except on Mondays")
end
weekday,hour=3,10

-- ------- the Gym

local function gym()
  return start(GYM,7,45,function(p)
    p.party[1].moves,p.party[1].pp={15},{}
    p.party[2]={species=96,level=12,moves={1},pp={["1"]=35}}
    Roster.prepare(cart,p)
  end)
end
do
  local r=gym()
  forget(r);r:go(GYM,5,45,"up")
  check(said(r,"492/5"),"the statue")
  r=gym()
  check(not r:reaches(GYM,7,4),"trees are in the way")
  r:walk(GYM,7,43,"up")
  check(not r:shown(0),"the first is cut")
  -- Who comes up the middle is seen by the second one, who then stands in the
  -- way. The trees on the left lead around him.
  r:walk(GYM,7,19)
  if not r.battles[346] then r:press("up") end
  check(r.battles[346],"the Lass of the middle")
  for _,at in ipairs({{2,31},{13,35},{11,17}}) do r:walk(GYM,at[1],at[2]) end
  for _,id in ipairs({326,356,336,346}) do check(r.battles[id]==1 and r.p.trainers[tostring(id)],"trainer "..id.." fought") end
  check(r:continue(),"Continue in the middle of the Gym")
  r:walk(GYM,1,16,"up")
  check(not r:shown(1),"the tree on the left")
  r:walk(GYM,6,16,"right")
  check(not r:shown(2),"the last tree")
  r.lose[307]=true
  r:walk(GYM,7,4)
  local id
  local challenge=r.game.challenge
  function r.game.challenge(g,kind,trainer,after,...)
    id=trainer
    return challenge(g,kind,trainer,function(result) after(r.beaten and "won" or "lost") end,...)
  end
  r:talk("up")
  eq(id,256,"Erika's team")
  eq(r.blackouts,1,"a loss is a blackout")
  check(r.p.map~=GYM and not r.p.badgeSet["11"],"without a Badge")
end
do
  local r=gym()
  for _,id in ipairs({326,356}) do r.p.trainers[tostring(id)]=nil end
  local score,wins=Records.get(r.p,0),r:var(0x4135)
  r:go(GYM,7,4,"up")
  check(said(r,"492/0","492/1","492/2","492/3","492/4"),"Erika beaten")
  check(r.p.badgeSet["11"],"the Rainbow Badge")
  eq(r:var(0x4135),wins+1,"one more of Kanto's")
  eq(r:count(346),1,"TM19 Giga Drain")
  for _,id in ipairs({326,356,336,346}) do check(r.p.trainers[tostring(id)],"trainer "..id.." gives up") end
  forget(r)
  r:talk("up")
  check(said(r,"492/4") and r:count(346)==1,"once")
  forget(r);r:go(GYM,5,45,"up")
  check(said(r,"492/6") or said(r,"492/5"),"the statue afterwards")
  check(r:continue(),"Continue with the badge")
end

-- ------- the store

do
  local r=start(STORE[1],12,11)
  local clerks={}
  r.menu=function(_,m)
    check(getmetatable(m)==Mart,"a counter")
    clerks[#clerks+1]=m.clerk
    check(#Mart.stock(r.p,m.clerk)>0,"with goods")
    for key in ("x"):gmatch(".") do m:keypressed(key) end
  end
  for floor=1,5 do
    check(r:reaches(STORE[floor],5,3),floor.."F has a way to the lift")
    for _,o in ipairs(r.w:objects(STORE[floor])) do if (o.script or 0)>0 and not r.messages["done"] then
      forget(r)
      for _,at in ipairs({{0,1,"up"},{-1,0,"right"},{1,0,"left"},{0,-1,"down"},{-2,0,"right"},{0,2,"up"},{0,-2,"down"}}) do
        if not next(r.messages) and r:reaches(STORE[floor],o.x+at[1],o.z+at[2]) then
          r:walk(STORE[floor],o.x+at[1],o.z+at[2],at[3])
        end
      end
      check(next(r.messages),floor.."F: person "..o.id.." answers")
    end end
    forget(r)
    r:walk(STORE[floor],7,3,"up")
    check(next(r.messages),floor.."F: the directory")
    r:walk(STORE[floor],5,8)
    leave(r,"right")
    eq(r.p.map,STORE[floor+1],"up to "..(floor+1).."F")
  end
  for floor=6,2,-1 do
    r:walk(STORE[floor],12,8)
    eq(leave(r,"left"),STORE[floor-1],"down to "..(floor-1).."F")
  end
  r:go(STORE[6],12,8)
  table.sort(clerks)
  same(clerks,{18,19,20,21,22,23},"six counters")
  check(r:continue(),"Continue on the roof")
  -- The machines.
  local pick
  r.choose=function() local at=pick or 4;pick=nil;return at end
  rolls[63]=5
  for i,row in ipairs({{30,200},{31,300},{32,350}}) do
    pick=i
    local money,had=r.p.money,r:count(row[1])
    r:walk(STORE[6],({15,19,20})[i],4,"up")
    eq(r:count(row[1]),had+1,"drink "..i)
    eq(money-r.p.money,row[2],"for "..row[2])
  end
  rolls[63]=0;pick=1
  local had=r:count(30)
  r:talk("up")
  eq(r:count(30),had+2,"a second can, one time in 64")
  rolls[63]=nil
end

-- The lift, to every floor.
do
  local r=start(STORE[1],5,4)
  local pick
  r.choose=function(_,list) local at=pick;pick=nil;check(at~=nil or #list.items==7,"six floors and EXIT");return at end
  local function inside()
    r:press("up");if r.p.map~=LIFT then r:press("up") end
    return r.p.map==LIFT
  end
  check(inside(),"into the lift")
  check(r:continue(),"Continue inside the lift")
  for i=1,6 do
    local floor=7-i
    pick=i
    forget(r)
    r:walk(LIFT,2,6,"left")
    eq(r.p.dynamicWarp.map,STORE[floor],"it goes to "..floor.."F")
    r:walk(LIFT,3,6)
    r:press("down");if r.p.map==LIFT then r:press("down") end
    check(r.p.map==STORE[floor] and r.p.x==5,"lets out on "..floor.."F")
    check(inside(),"and in again")
  end
end

-- Crasher Wake looks at a mask, and explains the Fashion Case to who has one.
for _,face in ipairs({{17,5,"up"},{16,4,"right"},{18,4,"left"}}) do
  local r=start(STORE[2],6,9)
  r.p.inventory["435"]=nil
  r:go(STORE[2],face[1],face[2],face[3])
  check(said(r,"495/9") and r:shown(5),"only a mask, from "..face[3])
  r.p.inventory["435"]=1
  forget(r)
  r:talk(face[3])
  check(said(r,"495/3","495/4","495/5","495/6","495/7","495/8"),"three gifts")
  for id=92,94 do eq(r.p.accessories[tostring(id)] or r.p.accessories[id],1,"accessory "..id) end
  check(not r:shown(5) and r:flag(787),"and he is off")
  r:go(STORE[2],6,9)
  check(not r:shown(5),"for good")
end

-- Falkner and Janine quarrel on Mondays, once Janine is beaten.
for day=0,6 do
  weekday=day
  local r=start(STORE[4],6,9,badges(12))
  check(r:shown(3)==(day==1) and r:shown(4)==(day==1),"the two on day "..day)
  if day==1 then
    check(not start(STORE[4],6,9):shown(3),"not without the Soul Badge")
    forget(r)
    r.no["497/4"]=true
    r:go(STORE[4],16,4,"up")
    check(said(r,"497/0","497/4"),"whose father is greater?")
    r.no={}
    r:talk("up")
    check(said(r,"497/6"),"Falkner's number")
    check(not r:shown(3),"they leave")
    weekday=3
    r:go(STORE[4],6,9)
    check(r:shown(3) and not r:shown(4),"Falkner alone on Wednesdays")
    forget(r)
    r:go(STORE[4],16,4,"up")
    check(next(r.messages),"he has something to say")
  end
end
weekday=3

-- ------- the flats

do
  local r=start(CITY,1218,238,badges(8,9,10,11,12,13,14))
  r:press("up")
  eq(r.p.map,FLAT[1],"the condominiums")
  for id=0,3 do check(r:shown(id),"person "..id.." is in") end
  local yes={}
  r.refuse=setmetatable({},{__index=function() return not yes[r.question] end})
  local function lift(map,x)
    r:walk(r.p.map,x,3)
    r:press("up");if r.p.map~=map then r:press("up") end
    return r.p.map==map
  end
  local function out()
    r:walk(r.p.map,3,6)
    local from=r.p.map
    r:press("down");if r.p.map==from then r:press("down") end
  end
  -- The left lift: 1F, 3F, the roof and EXIT.
  r.choose=function(_,list) eq(#list.items,4,"four lines in the left lift");return r.pick end
  r.p.vars[tostring(0x412C)]=1
  r.pick=2
  check(lift(LEFT,3),"the left lift")
  check(said(r,"506/0","506/2","506/6"),"up to Game Freak")
  check(r:continue(),"Continue in the left lift")
  out()
  check(r:at(FLAT[3],3,3),"3F ("..r.p.map..")")
  forget(r);r.pick=3
  check(lift(LEFT,3) and said(r,"506/2","506/7"),"up to the roof")
  out()
  check(r:at(FLAT[4],2,5),"on its left side")
  check(not r:reaches(FLAT[4],6,5),"which has no way to the room")
  forget(r);r.pick=1
  r:walk(FLAT[4],2,5)
  check(leave(r,"up")==LEFT and said(r,"506/3","506/5"),"and down to 1F")
  out()
  check(r:at(FLAT[1],3,3),"on the ground")
  forget(r);r.pick=4
  check(lift(LEFT,3) and said(r,"506/1") and not r.messages["506/2"],"EXIT stays here")
  out()
  eq(r.p.map,FLAT[1],"on 1F")
  -- By the stairs and the right lift.
  r:go(FLAT[1],7,12)
  r:walk(FLAT[1],14,10)
  leave(r,"left")
  eq(r.p.map,FLAT[2],"the stairs to 2F")
  r:walk(FLAT[2],12,9)
  eq(leave(r,"right"),FLAT[1],"and down again")
  leave(r,"left")
  yes["507/0"],yes["507/1"]=true,true
  check(lift(RIGHT,7),"the right lift")
  check(r:continue(),"Continue in the right lift")
  out()
  eq(r.p.map,FLAT[4],"goes to the roof")
  r:walk(FLAT[4],12,8);r:press("up")
  eq(r.p.map,FLAT[5],"the room on the roof")
end

-- Game Freak's floor: the friend first.
for _,sprite in ipairs({0,97}) do
  local r=start(FLAT[1],3,3,nil,{sprite=sprite})
  r:go(FLAT[3],3,3)
  local a=sprite==0 and "503/12" or "503/13"
  check(said(r,a,sprite==0 and "503/14" or "503/15"),"the friend of player "..sprite)
  eq(r:var(0x412C),1,"once")
  check(r:reaches(FLAT[3],8,6),"and the way is free")
  forget(r)
  r:go(FLAT[3],3,3)
  check(not next(r.messages),"not again")
end
do
  local r=start(FLAT[3],3,3,function(p) p.vars[tostring(0x412C)]=1 end)
  for _,at in ipairs({{1,8,"up","503/5"},{14,11,"up","503/4"},{6,10,"up","503/6"},{8,4,"down","503/0"},{8,13,"up","503/21"},
      {5,3,"up","503/16"},{7,3,"up","503/17"}}) do
    forget(r)
    r:go(FLAT[3],at[1],at[2],at[3])
    check(said(r,at[4]),"line "..at[4])
  end
  -- GB Sounds, with all of Kanto's Badges.
  forget(r)
  r:go(FLAT[3],14,5,"down")
  check(said(r,"503/7") and r:count(502)==0,"not yet")
  r.p.badgeSet["15"]=true
  forget(r)
  r:talk("down")
  check(said(r,"503/8","503/10") and r:count(502)==1,"GB Sounds")
  forget(r)
  r:talk("down")
  check(said(r,"503/11") and r:count(502)==1,"one")
end

-- ------- the certificates

-- Counts the field updates of each part, and presses A along the way.
local function certificate(r,seen)
  return function(_,m)
    check(getmetatable(m)==Certificate,"a certificate")
    local parts,open={},r.game.menu
    m:keypressed("z") -- too early
    for i=1,400 do
      local state=m.state
      if r.game.menu~=open then break end
      parts[state]=(parts[state] or 0)+1
      if state=="wait" and parts.wait==20 then m:keypressed("x") end
      m:update(1/Movement.rate)
      if state=="slide" then seen.scroll=m.scroll end
    end
    seen[#seen+1]={id=m.id,parts=parts,lines=m.lines}
  end
end
do
  local r=start(FLAT[3],8,4,function(p) p.vars[tostring(0x412C)]=1 end)
  local seen={}
  r.menu=certificate(r,seen)
  -- Which ones count is up to op 423 and 424.
  local numbers=require("src.import.gen5.Binary").reader(cart:member("a/1/3/8",0))
  for id=1,493 do if numbers.u16(2*id)~=0 then r.p.caught[tostring(id)]=true end end
  for id=1,493 do r.p.seen[tostring(id)]=true end
  r:go(FLAT[3],8,4,"down")
  check(said(r,"503/1") and #seen==1,"all of Johto's")
  eq(seen[1] and seen[1].id,0,"the Johto certificate")
  same(seen[1].parts,{["in"]=6,shown=61,slide=49,wait=20,out=6},"its timing")
  eq(seen.scroll,192,"down to the lower screen")
  local text={}
  for i,line in ipairs(seen[1].lines) do text[i]=line[1] end
  check(text[1]:find("Tester",1,true),"with the player's name")
  check(text[2]:find("Johto",1,true) and select(2,text[2]:gsub("\n","\n"))==3,"in four lines")
  eq(text[3],"GAME FREAK","signed")
  check(said(r,"503/0") and r.game.fieldPanel==nil,"and back in the field")
  local score=Records.get(r.p,0)
  r:talk("down")
  eq(#seen,1,"shown once")
  for id=1,493 do r.p.caught[tostring(id)]=true end
  forget(r)
  r:talk("down")
  check(said(r,"503/2","503/3") and #seen==2,"all of them")
  eq(seen[2] and seen[2].id,1,"the National certificate")
  forget(r)
  r:talk("down")
  check(said(r,"503/3") and #seen==2,"and once")
end
-- The one for the shiny leaves (New Bark Town) shows the first Pokémon.
do
  local r=start(FLAT[1],7,12)
  local p=r.p
  p.party[1].nickname=nil
  p.party={{species=25,level=5,hp=0,moves={1}},p.party[1]}
  Roster.prepare(cart,p)
  p.party[1].hp=0
  local closed=0
  local m=Certificate.new(r.game,2,function() closed=closed+1 end)
  eq(m.lead,p.party[2],"the first that can fight")
  check(m.lines[1][1]:find("Tester and ",1,true),"both names")
  m:update(4)
  m:mousepressed(10,10,1)
  m:update(1)
  eq(closed,1,"a touch closes it")
  eq(Certificate.variant(cart,{species=25,pid=0}),1,"a female Pikachu has her own picture")
  eq(Certificate.variant(cart,{species=25,pid=255}),0,"a male one the first")
  eq(Certificate.variant(cart,{species=201,form=5}),5,"Unown F")
  eq(Certificate.variant(cart,{species=1,form=5}),0,"no such form")
  eq(Certificate.variant(cart,{species=493,form=5}),0,"nor for Arceus")
  -- The picture is the third one in the file, which a look around uses too.
  local actors=Actors.new(cart)
  for _,species in ipairs({25,95,155,493}) do
    local member,size,colors=Certificate.follower(cart,p,{species=species,pid=255,shiny=false})
    local pixels=Certificate.pose(cart,member,2,size,colors)
    eq(#pixels,size*size*4,"picture of "..species)
    local same=false
    for _,dir in ipairs({"up","down","left","right"}) do for frame=0,2 do
      local f=actors:frame(Actors.follower(species),dir,frame)
      same=same or f.rgba==pixels
    end end
    check(same,"it is one of its walking pictures: "..species)
  end
end

-- ------- the room on the roof, by day and by night

do
  local r=start(FLAT[5],6,10)
  for _,row in ipairs({{5,false},{10,false},{16,false},{21,true},{2,true}}) do
    hour=row[1]
    r:go(FLAT[5],6,10)
    forget(r)
    r:walk(FLAT[5],5,6,"right")
    eq(said(r,"505/1"),not row[2],"too light at "..hour)
    if row[2] then check(r:count(247)==1,"a Spell Tag at "..hour) end
  end
  hour=10
end

-- ------- the restaurant and the Pokémon Center

do
  local r=start(RESTAURANT,5,10)
  -- The waitress stands behind the counter.
  for _,row in ipairs({{13,9,"up",0},{8,3,"down",5},{5,3,"down",3},{2,7,"up",6},{7,10,"up",2},{10,10,"up",1}}) do
    forget(r)
    r:walk(RESTAURANT,row[1],row[2],row[3])
    check(said(r,"510/"..row[4]),"eater "..row[4])
  end
end
do
  local r=start(CITY,1231,238)
  r:press("up")
  eq(r.p.map,CENTER,"the Pokémon Center")
  local spawn=r.p.spawn
  check(spawn and Spawns[spawn] and Spawns[spawn].center==CENTER or Spawns.center(CENTER)==spawn,"where one wakes up from now on")
  r.p.party[1].hp=1
  r:walk(CENTER,8,13,"up")
  check(r.p.party[1].hp>1,"healed")
  local Events=require("src.core.game4.field.Events")
  local map,x,z=Events.blackoutSpawn(r.p.spawn)
  eq(map,CENTER,"a blackout ends here")
  for _,at in ipairs({{5,18,"493/0"},{5,14,"493/2"},{12,16,"493/1"}}) do
    forget(r)
    r:go(CENTER,at[1],at[2],"up")
    check(said(r,at[3]),"line "..at[3])
  end
  r:go(CENTER,13,17)
  eq(leave(r,"right"),BASEMENT,"downstairs")
  check(r:flag(Spawns[Spawns.town(CITY)].flag),"Fly knows the city")
end

T.finish()
