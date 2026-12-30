-- HEARTGOLD_ROM=/path/to/your.nds luajit tests/gen4/takeover_story_test.lua
-- Team Rocket in the Goldenrod Radio Tower, from four mid-game Badges to the
-- Rainbow Wing, with the real maps, scripts and messages. Battles return the
-- result a test asks for. The maps are opened for this test even while the
-- region file keeps them shut. What lies between the Basement Key and the Card
-- Key under the city is for tunnel_test.
-- TRACE=1 lists every message by bank and number.
local T=require("tests.harness").suite("HeartGold Radio Tower story")
local rom=os.getenv("HEARTGOLD_ROM")
if not rom then T.finish();return end
local Maps=require("src.core.game4.Maps")
for id,row in pairs(Maps.all) do if Maps.region[id]=="takeover" then Maps[id]=row end end
local file=assert(io.open(rom,"rb"))
local cart=require("src.import.gen4.Cart").open(file:read("*a"))
file:close()
local Run=require("tests.gen4.support.field_run")
local goldenrod=require("tests.gen4.support.goldenrod_save")
local Actors=require("src.core.game4.Actors")
local Costume=require("src.core.game4.field.ops.Costume")
local MapMusic=require("src.core.game4.field.MapMusic")
local MenuMoves=require("src.core.game4.field.MenuMoves")
local Profile=require("src.core.game4.Profile")
local Script=require("src.core.game4.field.Script")
local Travel=require("src.core.game4.field.Travel")
local trace=os.getenv("TRACE")
local check,eq=T.check,T.eq

local TOWN,CITY,TUNNEL,B1=87,76,118,199
local F1,F2,F3,F4,F5,DECK,LIFT=112,186,187,188,189,190,447
local SCENE,BADGES,KIMONO,LIFTED=0x4077,0x4134,0x40E7,0x4125
local ACTIVE,COSTUME,WING,DOOR=0x99B,2409,0x93,0x90
local CARD,BASEMENT,RAINBOW,TM11,POWDER=475,476,483,338,213
local ROCKET,PETREL,ARIANA,PROTON,ARCHER,WOMAN=185,487,478,706,485,200
local song=1094

local function start(sprite,starter,change)
  local p=goldenrod(sprite,starter)
  for badge=2,6 do Profile.giveBadge(p,badge) end
  p.vars[tostring(BADGES)]=4
  p.map,p.x,p.z,p.dir=TOWN,534,184,"down"
  if change then change(p) end
  return Run.new(cart,p,{onMessage=function(s,b,i,text)
    if trace then print("",b.."/"..i,"map "..s.p.map,"event "..tostring(s.ev and s.ev.id),(text:gsub("%s"," "))) end
  end})
end

local function saved(r,name) check(r:continue(),"Continue keeps everything: "..name) end
local function forget(r) r.messages,r.sounds={},{} end
local function tune(r) return MapMusic.of(r.p,r.p.map) end
-- What the player looks like in the field.
local function look(r)
  local hero={sprite=Travel.sprite(r.p)}
  Costume.dress(r.game,hero)
  return hero.sprite
end
-- What a script reads as the way the player gets about.
local function state(r)
  local s=Script.new(r.game)
  require("src.core.game4.field.ops.Index").ops[187].run(s,0x800C)
  return s:get(0x800C)
end
local delta={up={0,-1},down={0,1},left={-1,0},right={1,0}}
-- Walk up to someone and talk. A trainer who sees the player first comes along.
local function meet(r,map,id)
  local o=r.w:object(map,id)
  for _,dir in ipairs({"up","left","right","down"}) do
    local x,z=o.x-delta[dir][1],o.z-delta[dir][2]
    if r.w:canStand(map,x,z) and r:reaches(map,x,z) then
      local ok,why=pcall(r.walk,r,map,x,z)
      if o.trainer and r.p.trainers[tostring(o.trainer)] then return end
      assert(ok,why)
      return r:talk(dir)
    end
  end
  error("No way to talk to person "..id.." on map "..map)
end
local function beat(r,map,...)
  for _,trainer in ipairs({...}) do
    for _,o in ipairs(r.w:allObjects(map)) do if o.trainer==trainer then meet(r,map,o.id) end end
    eq(r.battles[trainer],1,"battle with trainer "..trainer)
  end
end

-- People come and go when a map is entered, so the way is looked for floor by
-- floor.
local function by(r,...)
  for _,at in ipairs({...}) do r:walk(at[1],at[2],at[3]) end
end

-- 1. The fourth of the mid-game Badges, and Elm calls. Goldenrod is full of
-- Rockets, and their song plays in the Tower but not in the city.
local function begins(r)
  check(r:var(SCENE)==2 and r:var(BADGES)==5 and r:flag(ACTIVE) and r:flag(0xC5) and r:var(0x40F8)==2,"The takeover has begun")
  saved(r,"in Mahogany Town")
  r:go(CITY,360,372)
  check(r:shown(10) and r:shown(14) and r:shown(17) and not r:shown(15) and not r:shown(1),"Rockets in Goldenrod")
  eq(tune(r),nil,"the city keeps its song")
  forget(r)
  r:walk(F1,22,5,"right")
  check(r.messages["65/18"] and not r.ev.thread,"Only Rockets may go up")
  eq(tune(r),song,"their song in the Tower")
  check(not r:press("right"),"and he stands in the way")
end

-- 2. The Rocket in the tunnel hands out a costume.
local function costume(r)
  local girl=r.p.sprite==Actors.female
  eq(state(r),0,"on foot")
  r:walk(B1,15,9)
  check(r:var(SCENE)==3 and r:flag(COSTUME),"The costume is on")
  eq(look(r),girl and 259 or 258,"and can be seen")
  eq(state(r),3,"and scripts know it")
  check(r.sounds[1535],"with a sound")
  saved(r,"in the costume")
  eq(look(r),girl and 259 or 258,"The costume after Continue")
  local bank,line=Travel.refusal(r.game)
  check(bank==10 and line==119,"No Bicycle in the costume")
  -- Healing holds up a Ball in the same clothes.
  r:go(185,8,13)
  local seen
  local run=r.game.world
  local index=require("src.core.game4.field.ops.Index").ops[189]
  local plain=index.run
  index.run=function(s) plain(s);if run.pose then seen=look(r) end end
  r:talk("up")
  index.run=plain
  eq(seen,girl and 261 or 260,"The Ball held up in the costume")
  eq(look(r),girl and 259 or 258,"and put away again")
  r:walk(CITY,360,374)
  check(r:shown(15),"A Rocket keeps watch in the south")
  -- The Badge and the place are right for it.
  eq(MenuMoves.refusal(r.game,MenuMoves.of({moves={19}})[1]),181,"No Fly in the costume")
  forget(r)
  for x=354,363,3 do
    r.p.x,r.p.z=x,375
    r:press("down")
    check(r.messages["581/35"] and r:at(CITY,x,375),"and lets nobody in a costume leave at "..x)
    forget(r)
  end
end

-- 3. The guard goes aside, and the rival tears the costume off. Losing means
-- going down for another one.
local function rival(r)
  local z=5
  if r.guardSide then z=6 end
  if z==6 then r:walk(F1,23,6,"up") else r:walk(F1,22,5,"right") end
  check(r.messages["65/19"] and r:shown(6),"The guard goes aside")
  meet(r,F1,6)
  check(r.messages["65/20"],"and has more to say")
  r.lose[ROCKET]=true
  local out=r.blackouts
  r:walk(F1,23,5)
  check(r.messages["65/22"] and r.messages["65/23"] and r.last.id==ROCKET,"The rival gives the player away")
  check(r.blackouts==out+1 and r:var(SCENE)==2 and not r:flag(COSTUME) and look(r)==r.p.sprite,"After a loss it takes a new costume")
  r.lose[ROCKET]=nil
  r:walk(B1,15,11)
  check(r:var(SCENE)==3 and r:flag(COSTUME),"which the Rocket has")
  r:walk(F1,22,5,"right")
  r:walk(F1,23,5)
  check(r:var(SCENE)==4 and r:var(0x409F)==1 and r:flag(445) and not r:flag(COSTUME),"The way up is free")
  eq(look(r),r.p.sprite,"The player's own clothes again")
  eq(state(r),0,"for scripts too")
  check(not r:shown(6) and r.battles[ROCKET]==2,"The guard is gone")
  saved(r,"on the first floor")
end

-- 4. Up to the office, where the Director isn't who he seems to be.
local function office(r)
  beat(r,F2,187,198,188,186)
  forget(r)
  beat(r,F3,189,190,471)
  r:walk(F3,22,12,"up")
  check(r.messages["67/11"] and r.messages["67/13"] and not r:flag(DOOR),"The shutters want a Card Key")
  check(not r:reaches(F3,24,9),"and keep the way shut")
  beat(r,F4,472,192)
  r.lose[PETREL]=true
  local out=r.blackouts
  meet(r,F5,0)
  check(r.messages["69/1"] and r.last.id==PETREL and r.blackouts==out+1,"The Director is Petrel")
  r.lose[PETREL]=nil
  r:go(F5,3,6)
  check(r:shown(0) and not r:shown(2) and r:count(BASEMENT)==0,"who plays the Director again after a win of his")
  meet(r,F5,0)
  check(r:count(BASEMENT)==1 and r:var(KIMONO)==2 and not r:flag(567),"The Basement Key")
  check(not r:shown(0) and r:shown(2),"Petrel as himself")
  meet(r,F5,2)
  check(r.messages["69/5"] and r.battles[PETREL]==2,"and no more battle")
  saved(r,"with the Basement Key")
end

-- 5. With the Card Key: the shutters, Proton, Ariana and the lift.
local function up(r)
  r.p.inventory[tostring(CARD)]=1
  r:walk(F3,22,12,"up")
  check(r.messages["67/12"] and r:flag(DOOR) and r:flag(447) and not r:shown(7) and not r:shown(8),"The shutters open")
  r:talk("up")
  check(r.messages["67/14"],"and stay open")
  saved(r,"behind the shutters")
  check(not r:shown(7),"also after Continue")
  meet(r,F3,4)
  check(r.messages["67/4"] and r:count(TM11)==0,"No TM yet")
  beat(r,F3,191)
  meet(r,F4,2)
  check(r.battles[WOMAN]==1 and r.p.trainers[tostring(WOMAN)],"The Rocket beside Mary")
  meet(r,F4,2)
  eq(r.battles[WOMAN],1,"fights once")
  beat(r,F4,PROTON)
  beat(r,F5,ARIANA)
  eq(tune(r),song,"their song on the fifth floor")
  r:walk(LIFT,3,5)
  eq(tune(r),song,"and in the lift")
end

-- 6. Archer, from each side, and the Director's thanks.
local function archer(r,x)
  r.lose[ARCHER]=true
  local out=r.blackouts
  r:walk(DECK,8,4,"up")
  check(r.blackouts==out+1 and r:flag(ACTIVE) and r:var(SCENE)==4,"Archer can win")
  r.lose[ARCHER]=nil
  by(r,{F1,22,5},{F2,4,5},{F3,19,6},{F4,22,5},{F5,13,3},{LIFT,3,5})
  r:walk(DECK,x,x==8 and 4 or 3)
  forget(r)
  r:talk(x==7 and "right" or x==8 and "up" or "left")
  check(r.messages["70/0"] and r.messages["70/1"] and r.last.id==ARCHER,"Archer gives up")
  check(r.messages["70/2"] and r.messages["70/5"] and r.messages["70/7"] and r.messages["70/9"],"The Director is free")
  check(r:flag(WING) and r:count(RAINBOW)==1 and not r:flag(0x94),"The Rainbow Wing")
  check(r:var(0x407A)==1 and r:var(SCENE)==5 and r:var(0x40F8)==0,"and the story goes on in Ecruteak")
  check(not r:flag(ACTIVE) and r:flag(710)==false and r:flag(711),"The Tower is his again")
  check(not r:flag(487) and r:flag(512) and not r:flag(513) and r:flag(0x998) and r:flag(0x97D),"in Mahogany and Blackthorn too")
  check(not r:shown(0) and not r:shown(1),"Nobody is left on the deck")
  eq(tune(r),nil,"The Tower has its own song back")
  saved(r,"with the Rainbow Wing")
end

-- 7. Everybody is back at work.
local function after(r)
  by(r,{LIFT,3,5},{F5,18,5},{F4,20,5},{F3,12,6},{F4,4,5},{F5,6,13})
  check(r:shown(0) and not r:shown(1) and not r:shown(2),"The real Director")
  meet(r,F5,0)
  check(r.messages["69/6"],"says thank you")
  by(r,{F4,4,5},{F3,19,6},{F4,20,6})
  meet(r,F4,4)
  check(r:count(POWDER)==1,"BrightPowder from Mary")
  meet(r,F3,4)
  check(r:count(TM11)==1,"TM11")
  by(r,{F3,4,5},{F2,22,5},{F1,20,6})
  check(r:shown(1) and not r:shown(6),"The first floor")
  r:go(CITY,360,372)
  check(r:shown(0) and r:shown(1) and not r:shown(10) and not r:shown(14),"Goldenrod without Rockets")
end

for i,who in ipairs({{Actors.male,155,7},{Actors.female,152,8},{Actors.male,158,9}}) do
  local r=start(who[1],who[2])
  r.guardSide=i==2
  begins(r)
  costume(r)
  rival(r)
  office(r)
  up(r)
  archer(r,who[3])
  after(r)
end
T.finish()
