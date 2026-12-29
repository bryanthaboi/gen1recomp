-- HEARTGOLD_ROM=/path/to/your.nds luajit tests/gen4/waterfall_test.lua
-- Waterfall outside battle: asking, the party menu, the ride up and down, and
-- the houses of Routes 27 and 26. tohjo_test takes the way itself. The maps are
-- opened for this test even while the region files keep them shut.
-- TRACE=1 lists every message by bank and number.
local T=require("tests.harness").suite("HeartGold Waterfall")
local rom=os.getenv("HEARTGOLD_ROM")
if not rom then T.finish();return end
local Maps=require("src.core.game4.Maps")
for id,row in pairs(Maps.all) do
  local region=Maps.region[id]
  if region=="tohjo" or region=="silver" or region=="cliffs" then Maps[id]=row end
end
local file=assert(io.open(rom,"rb"))
local cart=require("src.import.gen4.Cart").open(file:read("*a"))
file:close()
local Waterfall=require("src.core.game4.field.tiles.Waterfall")
local MenuMoves=require("src.core.game4.field.MenuMoves")
local Run=require("tests.gen4.support.field_run")
local goldenrod=require("tests.gen4.support.goldenrod_save")
local Profile=require("src.core.game4.Profile")
local check,eq=T.check,T.eq

local ROUTE27,FALLS=31,126
local WATERFALL,SPLASH,RISING=127,1612,7

-- weak: nobody knows the move.
local function start(map,x,z,dir,travel,change,weak)
  local p=goldenrod(0,155)
  for badge=2,RISING do Profile.giveBadge(p,badge) end
  p.map,p.x,p.z,p.dir,p.travel=map,x,z,dir or "up",travel
  p.vars[tostring(0x4081)]=3 -- Ho-Oh has gone, and the way east is free
  if change then change(p) end
  local r=Run.new(cart,p,{onMessage=function(s,b,i,text)
    s.order[#s.order+1]=b.."/"..i
    if os.getenv("TRACE") then print("",b.."/"..i,(text:gsub("%s+"," "))) end
  end})
  r.order={}
  local mon=r.p.party[1]
  mon.moves[3],mon.pp["57"]=57,15
  if not weak then mon.moves[4],mon.pp[tostring(WATERFALL)]=WATERFALL,15 end
  return r
end
local function heard(r)
  local list=table.concat(r.order," ")
  r.order={}
  return list
end
local function field(move)
  for _,f in ipairs(MenuMoves.of({moves={move}})) do return f end
end

-- 1. Asking at the bottom.
local r=start(FALLS,27,14,"up","surf")
r.refuse[FALLS..":10005"]=true
r:talk()
check(heard(r)=="211/24" and r:at(FALLS,27,14),"No stays at the bottom")
r.refuse={}
r:talk()
eq(heard(r),"211/24 211/25","Yes uses Waterfall")
check(r:at(FALLS,27,12) and r.p.y==152 and r.p.travel=="surf","up on the water above, not on the path behind it")
check(r.sounds[SPLASH],"with a splash")
r:talk()
eq(heard(r),"","nothing to ask up there")

r=start(FALLS,27,14,"up","surf",nil,true)
r:talk()
check(heard(r)=="211/26" and r:at(FALLS,27,14),"nobody knows the move")
r=start(FALLS,27,14,"up","surf",function(p) p.badgeSet["7"]=nil;p.badges=p.badges-1 end)
r:talk()
check(heard(r)=="211/26" and r:at(FALLS,27,14),"nor may anybody without the Rising Badge")
r=start(FALLS,24,12,"right")
r:talk()
eq(heard(r),"","the path behind the falls asks nothing")
r.p.dir="right"
check(r.w:canSurf(FALLS,24,12,"right",r.p.y)==nil,"and is no water to swim on")
eq(Waterfall.action(r.w,{map=FALLS,x=27,z=12,dir="down",travel="surf"}),nil,"and from it nobody asks about the way down")

-- 2. From the party menu, which looks for the water first, then the Badge.
r=start(FALLS,27,14,"up","surf")
local move=assert(field(WATERFALL))
eq(MenuMoves.refusal(r.game,move),nil,"in front of the falls the menu offers it")
MenuMoves.use(r.game,move,1)
r:drain()
check(r:at(FALLS,27,12),"and goes up")
r=start(FALLS,27,15,"up","surf")
eq(MenuMoves.refusal(r.game,move),101,"a tile away it can't be used here")
r=start(FALLS,27,14,"up","surf",function(p) p.badgeSet["7"]=nil;p.badges=p.badges-1 end)
eq(MenuMoves.refusal(r.game,move),77,"without the Badge it needs a new one")
r=start(FALLS,29,21,"up")
eq(MenuMoves.refusal(r.game,move),101,"on land there is nothing to go up")

-- 3. The ride, one field update at a time.
local function hero(game)
  local h={}
  local m=game.motion
  if m then m:position(h,{}) end
  return h
end
local function ride(run)
  local list={}
  local game=run.game
  run.game.effect=function(_,id) list.sounds=(list.sounds or 0)+(id==SPLASH and 1 or 0) end
  Waterfall.ride(game)
  for i=0,200 do
    game:updateMotion(1/30)
    if not game.motion then list.length=i;break end
    list[i]=hero(game)
    local e=game.world.effect
    list[i].model=e and e.model
    list[i].tick=e and e.tick
  end
  return list
end
r=start(FALLS,27,14,"up","surf")
local up=ride(r)
eq(up.length,96,"up takes one update and then 96")
check(up[0].y==8 and up[0].z==14,"from the pool")
check(up[32].z==14 and up[32].y==80,"first 32 updates straight up")
check(up[64].z==13 and up[64].y==152,"at the top after as many again")
check(up[95].y==152 and up[95].z==12+1/32,"and then only north")
check(r:at(FALLS,27,12) and r.p.y==152 and not r.w.effect,"until the water carries the player")
check(up.sounds==1 and up[2].model==nil and up[3].model==14 and up[3].tick==1,"two updates load the splash")
check(up[17].model==14 and up[17].tick==15 and up[18].model==11 and up[18].tick==0,"which plays once and then flows on")
r.p.dir="down"
local down=ride(r)
eq(down.length,96,"down takes as long")
check(down[32].y==152 and down[32].z==13,"first south over the edge")
check(down[64].y==80 and down[64].z==14,"then down")
check(r:at(FALLS,27,14) and r.p.y==8,"into the pool")

-- 4. How much of the map is known (804).
r=start(ROUTE27,736,402,"left")
eq(r.p.mapUnlock,1,"Route 27 shows the map as far as the Indigo Plateau")
r=start(ROUTE27,736,402,"left",nil,function(p) p.flags["360"]=true;p.mapUnlock=2 end)
eq(r.p.mapUnlock,2,"but takes nothing back in Kanto")
check(r:continue(),"Continue keeps it")

-- 5. The houses on the way.
r=start(322,5,7,"up")
r:go(322,5,6,"up")
check(heard(r)=="370/0 370/3" and r:count(364)==0,"no TM37 for Pokémon that don't trust anybody")
r.p.party[1].friendship=150
r:talk("up")
check(heard(r):find("^370/0 370/1") and r:count(364)==1,"TM37 at a friendship of 150")
r:talk("up")
check(heard(r)=="370/2" and r:count(364)==1,"but only one")
r.p.party[1].hp=1
r:go(296,5,6,"up")
check(heard(r)=="366/0 366/1" and r.p.party[1].hp==r.p.party[1].maxHp,"a rest on Route 26")
r:go(297,7,11,"up")
eq(heard(r),"367/0 367/1 367/2","the diary of the Week Siblings")

-- 6. The falls of Mt. Silver and Route 47 are not solid on the map. Without the
-- Badge the drop alone keeps everybody down.
for _,place in ipairs({{122,17,27},{122,23,56},{151,125,380},{151,98,384}}) do
  local map,x,z=unpack(place)
  local name=map.." "..x..","..z
  r=start(map,x,z,"up","surf",function(p) p.badgeSet["7"]=nil;p.badges=p.badges-1 end)
  r:press("up")
  check(r:at(map,x,z),"nobody swims up at "..name)
  r:talk()
  check(heard(r)=="211/26" and r:at(map,x,z),"nor without the Badge")
  Profile.giveBadge(r.p,RISING)
  r:talk()
  check(heard(r)=="211/24 211/25" and r:at(map,x,z-2),"with it the move leads up")
  r:press("down")
  check(r:at(map,x,z) and r.p.travel=="surf","and the water down, without asking")
end

T.finish()
