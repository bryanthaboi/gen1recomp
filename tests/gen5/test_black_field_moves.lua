-- Run the real party, bag, map and battle entry paths on disposable parties.
love=require("tests.love_stub")
love.audio=nil
local T=require("tests.harness").suite("Black field moves and water encounters")
local Moves=require("src.core.game5.field.FieldMoves")
local Inventory=require("src.core.game5.Inventory")
local Apps=require("src.core.game5.Apps")
local Ready=require("src.core.game5.menu.Ready")
local Services=require("src.core.game5.Services")
local TownMap=require("src.core.game5.menu.TownMap")
local Game5=require("src.core.Game5")
local p={map="zone:333",party={{moves={{id=148}}}}}
local g={player=p,field={},say=function() end}
T.check(Moves.dim(g) and Moves.use(g,148) and not Moves.dim(g),"Flash lights only this visit")
T.check(not Moves.use(g,148) and not Moves.use(g,100),"repeat or unknown move refused")
T.check(not Moves.supports(1) and not Moves.supports(19),"ordinary moves and the existing Fly picker are separate")
T.eq(Ready.items[447],4,"Super Rod registration")
local path=os.getenv("BLACK_ROM")
if not path then return T.finish() end
require("src.core.GameVersion").set("black")
assert(require("src.core.SaveData").persistenceFs()==love.filesystem)
local file=assert(io.open(path,"rb"))
local cart=require("src.import.gen5.Cart").open(file:read("*a"))
file:close()
math.randomseed(529)
local function at(map,x,y,dir)
  g:place{map=map,x=x,y=y,dir=dir or "down"}
end
local function start()
  g=Game5.new()
  g:init(cart,{blackMusicVol=0,blackSfxVol=0})
  p=g.player
  p.name,p.stage,p.starter,p.season,p.townMap="Test",5,495,1,true
  p.party={g.battle:mon(497,50,20)}
  function g:ask() return self.answer end
  function g:say(text) self.message=text end
  g.answer=true
  at("town",782,750)
end
local function noFade() end
local function use(id)
  local move=g.battle:move(id)
  p.party[1].moves={{id=id,pp=move.pp}}
  g:event(Apps.open,1,noFade)
  g:press("select")
  assert(g.mode=="services")
  if id==19 then
    g:press("up")
    assert(g.service.rows[g.service.index]=="Fly")
    return g:press("a")
  end
  for _=1,#g.service.rows do
    if g.service.rows[g.service.index]==move.name then return g:press("a") end
    g:press("down")
  end
  error("missing party command "..move.name)
end
local function advance(mode)
  for _=1,300 do
    if g.mode==mode then return end
    g:step(1/60)
  end
  error("expected "..mode..", got "..g.mode)
end
start()
-- Compare every possible roll to raw five-slot members, including inactive
-- methods, both ripple tables, single-season aliases and packed form bits.
local data=g.battle.data
local enabled={}
for area=0,cart:archive("a/1/2/6").count-1 do
  local bytes=cart:member("a/1/2/6",area)
  for season=1,4 do
    local offset=#bytes==232 and 0 or 232*(season-1)
    for method=4,7 do
      local rate=bytes:byte(offset+method)
      local match=rate==data:rate(area,method,season)
      if rate==0 then
        match=match and data:wildSlot(1,area,method,season)==nil
      else
        enabled[method]=true
        for roll=1,100 do
          local slot=method<=5
            and (roll<=60 and 0 or roll<=90 and 1 or roll<=95 and 2 or roll<=99 and 3 or 4)
            or (roll<=40 and 0 or roll<=80 and 1 or roll<=95 and 2 or roll<=99 and 3 or 4)
          local i=offset+153+(method-4)*20+slot*4
          local lo,hi,min,max=bytes:byte(i,i+3)
          local id,level,form=data:wildSlot(roll,area,method,season)
          match=match and id==lo+256*(hi%8) and form==math.floor(hi/8) and level>=min and level<=max
        end
      end
      T.check(match,("area %d season %d method %d"):format(area,season,method))
    end
  end
end
for method=4,7 do T.check(enabled[method],"active water table "..method) end

at("zone:152",23,27,"up")
g.answer=false
use(15)
T.eq(g.field:tile(p,23,26),"actor","declining Cut leaves tree")
g.answer=true
use(70)
T.eq(g.field:tile(p,23,26),"actor","Strength cannot trigger Cut")
use(15)
T.eq(g.field:tile(p,23,26),"floor","Cut opens path")
at("zone:331",128,357)
at("zone:333",3,14)
use(70)
T.eq(g.field:objectAt(p,3,16).id,0,"Strength moves boulder")
use(148)
T.check(not Moves.dim(g),"Flash from party")
at("zone:334",5,20)
T.check(Moves.dim(g),"new floor clears Flash")
use(91)
T.check(p.map=="zone:331" and Inventory.count(p,78)==0,"Dig exits from deeper floor without a rope")
p.returnPoint=1
p.party[1].hp=3
use(100)
T.check(p.map=="town" and p.x==782 and p.y==750 and p.party[1].hp==3,"Teleport goes outside without healing")
at("zone:397",796,659)
use(19)
T.check(g.service.screen==TownMap and g.service.mode=="fly","Fly opens the destination picker")
for _,place in ipairs(g.service.places) do
  if place.zone==389 then g.service.cx,g.service.cy=place.snapX,place.snapY break end
end
for _=1,8 do g:step(1/60) end
assert(g.service.place.zone==389)
g:press("a")
T.check(p.map=="town" and p.x==782 and p.y==750,"Fly accepts a visited destination")

at("zone:240",801,276)
p.services.surf=p.map
use(291)
advance("field")
T.check(p.map=="zone:241" and p.services.dive and not p.services.surf,"Dive to the arrival rail")
use(291)
advance("field")
T.check(p.map=="zone:240" and p.x==801 and p.y==276 and p.services.surf==p.map,"surface at the dive spot")
at("zone:365",474,169,"up")
p.services.surf=p.map
use(127)
T.check(p.y==167 and g.field:tile(p,p.x,p.y)=="floor","Waterfall ends on navigable water")
p.dir="down"
T.check(Services.interact(g,"wall",474,168) and p.y==169,"descend via field interaction")

local Fishing=require("src.core.game5.field.Fishing")
local function reel()
  for _=1,600 do
    if g.encounter or (g.mode=="field" and not g.script and not g.fishing) then return end
    if g.fishing and g.fishing.bite then g:press("a")
    elseif g.mode=="dialogue" then
      g.printTime=1e3
      g:press("a")
    end
    g:step(1/60)
  end
  error("unfinished fishing attempt "..tostring(g.mode))
end
local function opponent(method)
  advance("battle")
  local b=g.battle
  if method>=4 then
    local key=require("src.core.game5.battle.Lighting").sceneKey(false,b)
    T.check(key=="water" or key=="surf","water backdrop")
  end
  local _,list=b.data:wildSpecies(84,method,1)
  T.check(b.foe and list[b.foe.id] and b.waterEncounter==(method>=4),"live battle from table "..method)
end
start()
at("zone:331",128,357)
use(57)
T.check(p.y==359 and p.services.surf==p.map and g.field:encounterMethod(p)==4,"Surf crosses bank")
T.check(Services.interact(g,"wall",128,358) and p.y==357 and not p.services.surf,"return ashore")
use(57)
for i=1,1000 do
  local dir=i%2==1 and "right" or "left"
  g:keypressed(dir)
  g:keyreleased(dir)
  for _=1,20 do
    g:step(1/60)
    if not g.motion then break end
  end
  if g.encounter then break end
end
opponent(4)
start()
at("zone:331",128,357,"up")
assert(Inventory.add(p,447))
T.check(not Inventory.add(p,447) and Inventory.usable(cart,447),"one reusable Super Rod")
T.eq(Fishing.spot(g),nil,"dry facing refused")
p.dir="down"
for _=1,40 do
  g:event(Apps.useItem,447,noFade)
  reel()
  if g.encounter then break end
end
opponent(6)
T.eq(Inventory.count(p,447),1,"fishing retains rod")
start()
at("zone:331",128,357)
use(230)
opponent(2)

-- Cancellation, bad targets, Surf/Dive landing safety, Flash transitions,
-- return points and Bag/Ready Super Rod regressions.
local Profile=require("src.core.game5.Profile")
local Persistence=require("src.core.game5.Persistence")
local ReturnPoints=require("src.core.game5.field.ReturnPoints")
local Lighting=require("src.core.game5.battle.Lighting")
local Ride=require("src.core.game5.field.Ride")
local function moveResult(id,finish)
  p=g.player
  local move=g.battle:move(id)
  p.party[1].moves={{id=id,pp=move.pp}}
  g.message=nil
  local ok
  g:event(function(game) ok=Moves.use(game,id) end)
  if finish then
    for _=1,300 do
      if not g.script and g.mode=="field" then break end
      g:step(1/60)
    end
  end
  return ok,g.message
end
local function walkStep(dir)
  g:keypressed(dir)
  g:keyreleased(dir)
  for _=1,20 do
    g:step(1/60)
    if not g.motion then return end
  end
  error("unfinished step "..dir)
end

-- 1. Cancellation returns false without a refusal message or state change.
start()
at("zone:152",23,27,"up")
g.answer=false
local ok,msg=moveResult(15)
T.check(ok==false and msg==nil and g.field:tile(p,23,26)=="actor","Cut cancel stays silent and intact")

at("zone:331",128,357)
at("zone:333",3,14,"down")
g.answer=false
ok,msg=moveResult(70)
T.check(ok==false and msg==nil and g.field:objectAt(p,3,15) and not p.services.strength,
  "Strength cancel keeps boulder and strength flag untouched")

at("zone:334",5,20,"down")
g.answer=false
ok,msg=moveResult(91)
T.check(ok==false and msg==nil and p.map=="zone:334" and p.services.escape~=nil,
  "Dig cancel stays in cave and keeps escape exit")

at("zone:397",796,659,"down")
g.answer=true
use(19)
T.check(g.service and g.service.screen==TownMap,"Fly picker opened for cancel check")
g:press("b")
T.check(g.mode=="field" and p.map=="zone:397" and p.x==796 and p.y==659,"Fly cancel stays put")

at("zone:331",128,357,"down")
g.answer=false
ok,msg=moveResult(57)
T.check(ok==false and msg==nil and p.y==357 and not p.services.surf,"Surf cancel stays ashore")

at("zone:240",801,276,"down")
p.services.surf=p.map
g.answer=false
ok,msg=moveResult(291)
T.check(ok==false and msg==nil and p.map=="zone:240" and p.services.surf==p.map and not p.services.dive,
  "Dive descend cancel stays afloat")
g.answer=true
ok=moveResult(291,true)
T.check(ok==true and p.map=="zone:241" and p.services.dive~=nil,"Dive descend succeeds")
g.answer=false
ok,msg=moveResult(291)
T.check(ok==false and msg==nil and p.map=="zone:241" and p.services.dive~=nil,
  "Dive surface cancel stays underwater")

at("zone:365",474,169,"up")
p.services.surf=p.map
g.answer=false
ok,msg=moveResult(127)
T.check(ok==false and msg==nil and p.y==169,"Waterfall ascend cancel stays below")
g.answer=true
ok=moveResult(127)
T.check(ok==true and p.y==167,"Waterfall ascend succeeds")
p.dir="down"
g.answer=false
ok,msg=moveResult(127)
T.check(ok==false and msg==nil and p.y==167,"Party Waterfall descend cancel stays above")
T.check(Services.interact(g,"wall",474,168) and p.y==167,"Field Waterfall descend cancel stays above")
g.answer=true
p.party[1].moves={{id=1,pp=35}}
g.message=nil
T.check(Services.interact(g,"wall",474,168) and p.y==167 and g.message=="A Pokémon could use Waterfall here.",
  "Field Waterfall descend requires Waterfall move")
p.party[1].moves={{id=127,pp=15}}
T.check(Services.interact(g,"wall",474,168) and p.y==169,"Field Waterfall descend prompts and descends with Waterfall")

-- 2. Bad targets, blocked obstacles, holes, eggs and Sweet Scent variants.
start()
g.answer=true
p.party[1].egg=true
p.party[1].moves={{id=15,pp=30}}
T.check(not Services.canUse(p,15) and not Moves.use(g,15),"Eggs cannot use field moves")
p.party[1].egg=nil

at("zone:331",128,357,"up")
ok,msg=moveResult(15)
T.check(ok==false and msg=="You can't use that here.","Cut refused on empty tile")
ok,msg=moveResult(70)
T.check(ok==false and msg=="You can't use that here.","Strength refused on empty tile")
ok,msg=moveResult(91)
T.check(ok==false and msg=="You can't use that here.","Dig refused outdoors")

at("zone:333",3,14,"down")
-- Move boulder 0 left against the wall (x=2,y=15 is solid wall) then test blocked push.
p.services.objects["zone:333"]={[0]={x=3,y=15}}
p.x,p.y,p.dir=4,15,"left"
T.eq(g.field:tile(p,2,15),"wall","wall behind boulder")
ok,msg=moveResult(70)
T.check(ok==false and msg=="You can't use that here.","Party Strength refuses blocked boulder")
T.check(Services.interact(g,"actor",3,15)==true and g.field:objectAt(p,3,15).id==0,
  "Field A on blocked boulder consumes interaction without pushing")
-- Push boulder 2 into hole (8,8), then ensure an occupied hole rejects a push and
-- a filled hole acts as floor (does not re-sink a second boulder).
p.services.objects["zone:333"]={}
p.x,p.y,p.dir=10,8,"left"
ok=moveResult(70)
T.check(ok==true and p.services.objects["zone:333"][2].sunk==true and g.field:tile(p,8,8)=="floor",
  "Strength sinks boulder into empty hole")
p.services.objects["zone:333"][0]={x=9,y=8}
p.x,p.y,p.dir=10,8,"left"
ok=moveResult(70)
T.check(ok==true and p.services.objects["zone:333"][0].x==8 and p.services.objects["zone:333"][0].y==8
  and p.services.objects["zone:333"][0].sunk==false,"filled hole supports boulder without re-sinking")
-- Occupied hole (actor/boulder on empty hole) cannot accept another boulder.
p.services.objects["zone:333"]={[0]={x=8,y=8,sunk=false},[2]={x=9,y=8,sunk=false}}
p.x,p.y,p.dir=10,8,"left"
ok,msg=moveResult(70)
T.check(ok==false and msg=="You can't use that here.","Strength refuses boulder onto occupied hole")

-- Surf bad targets: already surfing, bank with object behind, upper deck, dry facing.
start()
g.answer=true
at("zone:331",128,357,"up")
ok,msg=moveResult(57)
T.check(ok==false and msg=="You can't use that here.","Surf refused facing land")
p.dir="down"
p.upper=true
ok,msg=moveResult(57)
T.check(ok==false and msg=="You can't use that here." and not p.services.surf,"Surf refused from upper deck")
p.upper=nil
-- Place an actor on the water landing behind the bank.
local swimmer=g.field:zone("zone:331").list[1]
p.services.objects["zone:331"]={[swimmer.id]={x=128,y=359}}
ok,msg=moveResult(57)
T.check(ok==false and msg=="You can't use that here." and not p.services.surf,
  "Surf refused when water tile behind bank is occupied")
p.services.objects["zone:331"]={}
ok=moveResult(57)
T.check(ok==true and p.services.surf==p.map and p.y==359,"Surf mounts clear water")
p.dir="right"
ok,msg=moveResult(57)
T.check(ok==false and msg=="You can't use that here." and p.services.surf==p.map,
  "Party Surf refused while already surfing on water")
p.dir="up"
ok,msg=moveResult(57)
T.check(ok==false and msg=="You can't use that here." and p.services.surf==p.map and p.y==359,
  "Party Surf refused while already surfing facing bank")
-- Blocked shore behind bank refuses field dismount too.
p.services.objects["zone:331"]={[swimmer.id]={x=128,y=357}}
T.check(Services.interact(g,"wall",128,358)==false and p.services.surf==p.map and p.y==359,
  "Field dismount refused when shore behind bank is occupied")
p.services.objects["zone:331"]={}

-- Waterfall bad targets: not surfing, sideways, decorative/wall-ended, occupied far end.
at("zone:365",474,169,"up")
ok,msg=moveResult(127)
T.check(ok==false and msg=="You can't use that here.","Waterfall refused when not surfing")
p.services.surf=p.map
p.dir="right"
ok,msg=moveResult(127)
T.check(ok==false and msg=="You can't use that here.","Waterfall refused facing sideways")
at("zone:365",473,169,"up")
p.services.surf=p.map
ok,msg=moveResult(127)
T.check(ok==false and msg=="You can't use that here." and p.y==169,
  "Waterfall refused when far end is a bank/wall")
at("zone:365",474,169,"up")
p.services.surf=p.map
local z365actor=g.field:zone("zone:365").list[1]
p.services.objects["zone:365"]={[z365actor.id]={x=474,y=167}}
ok,msg=moveResult(127)
T.check(ok==false and msg=="You can't use that here." and p.y==169,
  "Waterfall refused when far end is occupied")
p.services.objects["zone:365"]={}

-- 3. Surf & Dive state and landing safety (direct beach, deep water, same-map Fly/Teleport,
-- all 4 dive spots, Abyssal Ruins, invalid/blocked surface, leaving underwater clears dive).
start()
g.answer=true
at("zone:240",778,278,"right")
T.eq(g.field:attribute(p,778,278),23,"Undella Bay direct beach tile")
T.eq(g.field:attribute(p,779,278),63,"Undella Bay adjacent water without bank")
ok=moveResult(57)
T.check(ok==true and p.x==779 and p.y==278 and p.services.surf=="zone:240","Surf mounts direct beach water")
walkStep("left")
T.check(p.x==778 and p.y==278 and not p.services.surf and Profile.valid(p,g.field,g.battle),
  "walking ashore onto direct beach clears Surf cleanly")
T.check(Ride.toggle(g) and p.cycling==true,"Bicycle usable after walking ashore")
Ride.toggle(g)

-- Walking from normal water (63) onto deep water (67) stays surfing; Dive refused off-spot.
at("zone:240",799,276,"right")
p.services.surf="zone:240"
ok,msg=moveResult(291)
T.check(ok==false and msg=="You can't use that here.","Dive refused on non-spot water")
walkStep("right")
T.check(p.x==800 and p.y==276 and p.services.surf=="zone:240" and g.field:attribute(p,800,276)==67,
  "walking onto deep water keeps Surf active")

-- All 4 Dive spots descend and surface safely with valid profiles.
for _,sp in ipairs({{801,276,241},{786,290,242},{816,290,243},{801,308,244}}) do
  at("zone:240",sp[1],sp[2],"down")
  p.services.surf="zone:240"
  ok=moveResult(291,true)
  T.check(ok==true and p.map=="zone:"..sp[3] and p.services.dive and not p.services.surf
    and Profile.valid(p,g.field,g.battle),"Dive descend valid for zone:"..sp[3])
  ok=moveResult(291,true)
  T.check(ok==true and p.map=="zone:240" and p.x==sp[1] and p.y==sp[2] and p.services.surf=="zone:240"
    and not p.services.dive and Profile.valid(p,g.field,g.battle),"Dive surface valid from zone:"..sp[3])
end

-- Underwater surfacing guards: Abyssal Ruins refused, invalid dive point refused,
-- occupied surface tile refused, leaving underwater clears stale dive state.
at("zone:240",801,276,"down")
p.services.surf="zone:240"
moveResult(291,true)
-- Blocked surface tile in zone:240 refused before prompting.
local z240actor=g.field:zone("zone:240").list[1]
p.services.objects["zone:240"]={[z240actor.id]={x=801,y=276}}
ok,msg=moveResult(291)
T.check(ok==false and msg=="You can't use that here." and p.map=="zone:241",
  "Dive surface refuses occupied return tile")
p.services.objects["zone:240"]={}
-- Malformed dive coordinate refused.
local savedDive=p.services.dive
p.services.dive={x=1,y=1}
ok,msg=moveResult(291)
T.check(ok==false and msg=="You can't use that here." and p.map=="zone:241",
  "Dive surface refuses invalid return coordinate")
p.services.dive=savedDive
-- Abyssal Ruins (245) refuses Dive surface.
at("zone:245",15,28,"up")
T.check(p.services.dive~=nil,"entering Abyssal Ruins keeps dive record")
ok,msg=moveResult(291)
T.check(ok==false and msg=="You can't use that here." and p.map=="zone:245",
  "Dive surface refused inside Abyssal Ruins")
-- Leaving underwater zones (e.g., blackout/warp to dry map) clears dive state.
at("home",6,8,"down")
T.check(p.services.dive==nil and not Ride.floating(p),"leaving underwater clears dive state")

-- Same-map Teleport and Fly while surfing clear Surf cleanly on dry landing.
start()
g.answer=true
at("zone:412",723,311,"down")
ok=moveResult(57)
T.check(ok==true and p.x==723 and p.y==312 and p.services.surf=="zone:412","surfing in Undella Town")
p.returnPoint=13
ok=moveResult(100)
T.check(ok==true and p.map=="zone:412" and p.x==760 and p.y==301 and not p.services.surf
  and Profile.valid(p,g.field,g.battle),"same-map Teleport clears Surf on dry landing")
at("zone:412",723,311,"down")
moveResult(57)
T.check(p.services.surf=="zone:412","surfing again in Undella Town")
p.party[1].moves={{id=19,pp=15}}
T.check(Services.fly(g,412) and p.map=="zone:412" and p.x==760 and p.y==301 and not p.services.surf
  and Profile.valid(p,g.field,g.battle),"same-map Fly clears Surf on dry landing")

-- Water backdrop models load cleanly from IRBO and indoor water encounters keep water backdrop.
T.eq(Lighting.sceneKey(true,{waterEncounter=true,cave=true}),"water","indoor/cave water battle uses water backdrop")
local wf,wj,ws=Lighting.models(cart,false,1,"water")
T.check(wf and wj and ws and wf.count==wj.count,"water battle models and joints load from IRBO")

-- 4. Flash map transitions: all 6 dark maps, strict boolean, battle persistence,
-- map change clear, and quickLoad reset (no stale litMap across save loads).
start()
g.answer=true
for _,id in ipairs({325,333,334,352,353,354}) do
  at("zone:"..id,1,1,"down")
  T.eq(Moves.dim(g),true,"dark cave zone:"..id.." starts dim")
end
for _,map in ipairs({"town","zone:324","zone:335"}) do
  at(map,1,1,"down")
  T.eq(Moves.dim(g),false,"lit map "..map.." returns strict false")
  ok,msg=moveResult(148)
  T.check(ok==false and msg=="You can't use that here.","Flash refused on lit map "..map)
end
at("zone:331",128,357,"down")
at("zone:333",3,14,"down")
T.eq(Moves.dim(g),true,"Mistralton 1F starts dim")
Moves.shade(g)
-- Save before using Flash, then light the cave, survive a battle, then quickLoad.
assert(Persistence.write(g,"slot1"))
ok=moveResult(148)
T.check(ok==true and Moves.dim(g)==false,"Flash lights Mistralton 1F")
Moves.shade(g)
g:scene("field")
T.eq(Moves.dim(g),false,"same-map field return (post-battle) keeps Flash lit")
g:quickLoad()
p=g.player
T.check(p.map=="zone:333" and Moves.dim(g)==true,"quickLoad resets Flash even on same dark map")
ok=moveResult(148)
T.check(ok==true and Moves.dim(g)==false,"Flash usable again after quickLoad")
g.answer=true
ok=moveResult(91)
T.check(ok==true and p.map=="zone:331" and g.field.litMap==nil,"Dig clears Flash")
at("zone:333",3,14,"down")
T.eq(Moves.dim(g),true,"re-entering dark cave is dim again")

-- 5. Return point handling & Teleport across all 17 rows + nil + malformed values.
start()
g.answer=true
p.returnPoint=nil
T.eq(ReturnPoints.outside(g.field,p),389,"nil returnPoint defaults outside to Nuvema Town")
at("zone:397",796,659,"down")
ok=moveResult(100)
T.check(ok==true and p.map=="town" and p.x==782 and p.y==750,"Teleport with nil returnPoint lands in town")
for _,bad in ipairs({0,18,1.5,"1",false,14,17}) do
  p.returnPoint=bad
  T.eq(ReturnPoints.outside(g.field,p),nil,"ReturnPoints.outside rejects "..tostring(bad))
  at("zone:397",796,659,"down")
  ok,msg=moveResult(100)
  T.check(ok==false and msg=="You can't use that here." and p.map=="zone:397",
    "Teleport refuses invalid/exterior-only returnPoint "..tostring(bad))
end
local expectedOutside={
  [1]=389,[2]=397,[3]=6,[4]=16,[5]=28,[6]=62,[7]=96,[8]=107,
  [9]=113,[10]=120,[11]=406,[12]=136,[13]=412,[15]=0,[16]=424,
}
for pt,ext in pairs(expectedOutside) do
  p.returnPoint=pt
  T.eq(ReturnPoints.outside(g.field,p),ext,"ReturnPoints.outside point "..pt)
  at(ext==397 and "town" or "zone:397",ext==397 and 782 or 796,ext==397 and 750 or 659,"down")
  if pt==12 then
    p.postgame=true
    p.flags[0x960]=true
    p.flags[0x969]=true
    p.vars[0x40a1]=1
    p.vars[0x40b6]=6
  end
  ok=moveResult(100)
  T.check(ok==true and p.map==g.field:mapName(ext) and Profile.valid(p,g.field,g.battle),
    "Teleport succeeds with valid landing for returnPoint "..pt)
  if pt==5 then T.check(p.rail~=nil,"Teleport to Castelia lands on rail") end
  if pt==12 then T.check(not p.flags[0x969],"Teleport to League runs fresh arrival reset") end
end
at("zone:398",7,12,"up")
p.returnPoint=1
ok,msg=moveResult(100)
T.check(ok==false and msg=="You can't use that here." and p.map=="zone:398","Teleport refused indoors")

-- 6. Sweet Scent: non-encounter refusal, cave encounter (cave backdrop), surf encounter (water backdrop).
start()
at("town",782,750,"down")
ok,msg=moveResult(230)
T.check(ok==false and msg=="There appears to be nothing here...","Sweet Scent refused on non-encounter tile")
at("zone:202",60,14,"left")
p.season=4
moveResult(230)
T.check(g.encounter and g.encounter.kind=="wild","Sweet Scent starts cave encounter")
advance("battle")
T.check(g.battle.foe and g.battle.cave and not g.battle.waterEncounter
  and Lighting.sceneKey(false,g.battle)=="cave","Sweet Scent triggers cave battle")
start()
at("zone:331",128,359,"down")
p.services.surf="zone:331"
moveResult(230)
T.check(g.encounter and g.encounter.kind=="wild","Sweet Scent starts surf encounter")
opponent(4)

-- 7. Reusable Super Rod via Bag (dual + single screen) and Ready (single + multi entry),
-- fishing while surfing (attr 63 & 67), zero-rate water, and bad-state refusals.
start()
at("zone:331",128,357,"down")
-- Unowned rod registered in Ready is refused cleanly.
p.ready={4}
g.message=nil
g:press("y")
T.check(g.message==g.text:get(18,91) and not g.fishing and not g.encounter,"Ready refuses unowned Super Rod")
p.ready=nil

assert(Inventory.add(p,447))
-- Register Super Rod from Bag via Y (dual-screen), then use from Bag.
g.dualScreen=true
g:event(Apps.open,2,noFade)
for i,id in ipairs(g.items) do if id==447 then g.cursor=i break end end
g:press("y")
T.same(p.ready,{4},"Bag Y registers Super Rod to Ready")
-- Use Super Rod via dual-screen Bag (A opens detail -> A uses).
g:press("a")
g:press("a")
T.check(g.fishing~=nil,"dual-screen Bag starts real Fishing.use cast")
reel()
T.eq(Inventory.count(p,447),1,"dual-screen Bag keeps Super Rod")

-- Single-screen Bag casts Super Rod directly on A.
start()
assert(Inventory.add(p,447))
at("zone:331",128,357,"down")
g.dualScreen=false
for _=1,40 do
  g:event(Apps.open,2,noFade)
  for i,id in ipairs(g.items) do if id==447 then g.cursor=i break end end
  g:press("a")
  reel()
  if g.encounter then break end
end
opponent(6)
T.eq(Inventory.count(p,447),1,"single-screen Bag keeps Super Rod")

-- Single-entry Ready (Y key directly from field) casts Super Rod.
start()
assert(Inventory.add(p,447))
p.ready={4}
at("zone:331",128,357,"down")
for _=1,40 do
  g:press("y")
  reel()
  if g.encounter then break end
end
opponent(6)
T.eq(Inventory.count(p,447),1,"single-entry Ready keeps Super Rod")

-- Multi-entry Ready list opens Ready panel, selects Super Rod (2nd row), and casts.
start()
assert(Inventory.add(p,447))
assert(Inventory.add(p,450))
p.ready={0,4}
at("zone:331",128,357,"down")
for _=1,40 do
  g:press("y")
  assert(g.mode=="services" and g.service.screen==Ready)
  g:press("down")
  g:press("a")
  reel()
  if g.encounter then break end
end
opponent(6)
T.eq(Inventory.count(p,447),1,"multi-entry Ready keeps Super Rod")

-- Fishing refusals: underwater/on rail, dry land, zero-rate water.
start()
assert(Inventory.add(p,447))
at("zone:240",801,276,"down")
p.services.surf="zone:240"
g.answer=true
moveResult(291,true)
T.eq(Fishing.spot(g),nil,"fishing refused while underwater/on rail")
-- Zero fishing rate water finishes cast without an encounter and retains rod.
at("zone:290",203,410,"right")
g:event(Apps.useItem,447,noFade)
reel()
T.check(not g.encounter and Inventory.count(p,447)==1,
  "zero-rate fishing water gives no encounter and retains rod")
-- Fishing while surfing on Undella Bay facing deep water (attr==67).
at("zone:240",799,276,"right")
p.services.surf="zone:240"
for _=1,40 do
  g:event(Apps.useItem,447,noFade)
  reel()
  if g.encounter then break end
end
advance("battle")
local _,uList=g.battle.data:wildSpecies(73,6,1)
local uKey=Lighting.sceneKey(false,g.battle)
T.check(g.battle.foe and uList[g.battle.foe.id] and g.battle.waterEncounter
  and (uKey=="water" or uKey=="surf") and Inventory.count(p,447)==1,
  "fishing while surfing into deep water (attr 67) starts valid water battle")

-- 8. Seamless Surf crossings across contiguous open-water zone seams:
-- Undella Town (412) <-> Undella Bay (240) -> Dive spot (242) -> back ashore,
-- Route 17 (423) <-> Route 18 (387) / P2 Lab (238), save safety, refusals,
-- and failed Script.enter rollback preserving Surf.
start()
g.answer=true
p.party={g.battle:mon(497,100,20)}
p.repelSteps=200
at("zone:412",766,305,"down")
ok=moveResult(57)
T.check(ok==true and p.x==766 and p.y==306 and p.services.surf=="zone:412","Surf mounts Undella Town beach")
walkStep("right")
T.check(p.map=="zone:412" and p.x==767 and p.y==306 and p.services.surf=="zone:412","reached Undella Town water seam")
-- Ordinary directional input crosses into Undella Bay keeping Surf active.
walkStep("right")
T.check(p.map=="zone:240" and p.x==768 and p.y==306 and p.services.surf=="zone:240" and not g.scriptError,
  "ordinary input surfs Undella Town -> Undella Bay across contiguous water seam")
T.eq(g.track,0x3f5,"Surf music stays active across water seam")
T.check(Profile.valid(p,g.field,g.battle),"profile valid after crossing into Undella Bay")
T.check(Persistence.write(g,"slot1"),"save succeeds at Undella Bay water destination")
local savedBay=assert(Persistence.read(g,"slot1"))
T.check(savedBay.map=="zone:240" and savedBay.x==768 and savedBay.y==306 and savedBay.services.surf=="zone:240",
  "reloaded save preserves Undella Bay surf position")
-- Continue surfing to Undella Bay west Dive spot (786,290), Dive into 242 and surface.
for _=1,10 do walkStep("right") end
for _=1,16 do walkStep("up") end
for _=1,8 do walkStep("right") end
T.check(p.map=="zone:240" and p.x==786 and p.y==290 and p.services.surf=="zone:240",
  "surfed from Undella Bay seam to Dive spot 242")
ok=moveResult(291,true)
T.check(ok==true and p.map=="zone:242" and p.services.dive and not p.services.surf
  and Profile.valid(p,g.field,g.battle),"Dive from Undella Bay reached via water seam")
ok=moveResult(291,true)
T.check(ok==true and p.map=="zone:240" and p.x==786 and p.y==290 and p.services.surf=="zone:240",
  "surface back to Undella Bay Dive spot")
-- Return to the seam and cross back into Undella Town, then step ashore.
at("zone:240",768,306,"left")
p.services.surf="zone:240"
walkStep("left")
T.check(p.map=="zone:412" and p.x==767 and p.y==306 and p.services.surf=="zone:412"
  and Profile.valid(p,g.field,g.battle),"ordinary input surfs back Undella Bay -> Undella Town")
T.check(Persistence.write(g,"slot1") and assert(Persistence.read(g,"slot1")).services.surf=="zone:412",
  "save round-trip valid back in Undella Town water")
walkStep("up")
T.check(p.map=="zone:412" and p.x==767 and p.y==305 and not p.services.surf
  and Profile.valid(p,g.field,g.battle),"stepping onto Undella Town beach clears Surf")

-- Route 17 (423) <-> Route 18 (387) and P2 Laboratory (238) both ways + water-to-beach seam.
at("zone:423",672,715,"left")
p.services.surf="zone:423"
walkStep("left")
T.check(p.map=="zone:387" and p.x==671 and p.y==715 and p.services.surf=="zone:387"
  and Profile.valid(p,g.field,g.battle),"surf Route 17 -> Route 18")
walkStep("right")
T.check(p.map=="zone:423" and p.x==672 and p.y==715 and p.services.surf=="zone:423",
  "surf Route 18 -> Route 17")
at("zone:423",703,711,"right")
p.services.surf="zone:423"
walkStep("right")
T.check(p.map=="zone:238" and p.x==704 and p.y==711 and p.services.surf=="zone:238"
  and Profile.valid(p,g.field,g.battle),"surf Route 17 -> P2 Lab")
walkStep("left")
T.check(p.map=="zone:423" and p.x==703 and p.y==711 and p.services.surf=="zone:423",
  "surf P2 Lab -> Route 17")
at("zone:238",704,735,"down")
p.services.surf="zone:238"
walkStep("down")
T.check(p.map=="zone:423" and p.x==704 and p.y==736 and not p.services.surf
  and Profile.valid(p,g.field,g.battle),"surfing from P2 Lab water onto Route 17 dry beach dismounts cleanly")

-- Refusals: dry land entry, stale surf on dry land, wall bypass, occupied water, upper/dive/non-adjacent, stage 0.
T.eq(g.field:tile(p,704,735),"wall","dry beach cannot walk into water across seam")
walkStep("up")
T.check(p.map=="zone:423" and p.x==704 and p.y==736 and not p.services.surf,
  "ordinary input from dry beach refuses water seam entry")
p.services.surf="zone:423"
T.eq(g.field:tile(p,704,735),"wall","stale surf flag on dry land still cannot enter water seam")
p.services.surf=nil

at("zone:412",767,312,"right")
p.services.surf="zone:412"
T.eq(g.field:tile(p,768,312),"wall","solid wall across water seam is never bypassed")
walkStep("right")
T.check(p.map=="zone:412" and p.x==767 and p.y==312 and p.services.surf=="zone:412",
  "wall across water seam blocks step and preserves Surf")

at("zone:412",767,306,"right")
p.services.surf="zone:412"
T.eq(g.field:tile(p,769,306),"wall","non-adjacent water across seam refused")
p.upper=true
T.eq(g.field:tile(p,768,306),"wall","upper deck cannot cross water seam")
p.upper=nil
p.services.dive={x=801,y=276}
T.eq(g.field:tile(p,768,306),"wall","dive state cannot cross water seam")
p.services.dive=nil
local bayActor=g.field:zone("zone:240").list[1]
p.services.objects["zone:240"]={[bayActor.id]={x=768,y=306}}
T.eq(g.field:tile(p,768,306),"wall","actor on destination water tile blocks seam crossing")
walkStep("right")
T.check(p.map=="zone:412" and p.x==767 and p.y==306 and p.services.surf=="zone:412",
  "occupied water seam stays on departure map")
p.services.objects["zone:240"]={}

-- Story guard (stage 0) refuses seam warp cleanly.
p.stage=0
walkStep("right")
T.check(p.map=="zone:412" and p.x==767 and p.y==306 and p.services.surf=="zone:412",
  "stage 0 story guard blocks water seam warp")
p.stage=5

-- Failed Script.enter rollback restores departure map, position and Surf state (both water->water and water->land).
local Script=require("src.core.game5.script.Script")
local realEnter=Script.enter
Script.enter=function() return nil,"injected seam entry failure",false end
g.message=nil
walkStep("right")
T.check(p.map=="zone:412" and p.x==767 and p.y==306 and p.services.surf=="zone:412"
  and g.scriptError=="injected seam entry failure" and Profile.valid(p,g.field,g.battle),
  "failed water->water seam entry rolls back with Surf intact")
at("zone:238",704,735,"down")
p.services.surf="zone:238"
walkStep("down")
T.check(p.map=="zone:238" and p.x==704 and p.y==735 and p.services.surf=="zone:238"
  and Profile.valid(p,g.field,g.battle),
  "failed water->beach seam entry rolls back with Surf restored")
Script.enter=realEnter

T.finish()
