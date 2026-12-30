-- Water encounter tables, Flash, Dive surfacing, ReturnPoints safety,
-- Bag/Ready Super Rod flows, and seamless Surf water-route crossings.
love=require("tests.love_stub")
love.audio=nil
local T=require("tests.harness").suite("Black water routes and field recovery")
local Dark=require("src.core.game5.field.Dark")
local function dim(g) return Dark.uses(g.field,g.player) and not Dark.lit(g.player) end
local Moves=require("src.core.game5.field.Moves")
local Ready=require("src.core.game5.menu.Ready")
local ReturnPoints=require("src.core.game5.field.ReturnPoints")

do
  for _,id in ipairs({15,19,57,70,91,100,127,135,148,208,230,291}) do
    T.check(Moves.known[id],"canonical Moves.known includes "..id)
  end
  T.eq(Ready.items[447],4,"Super Rod Ready registration")
  T.eq(ReturnPoints.exterior({}),389,"nil returnPoint defaults to Nuvema Town")
  for _,bad in ipairs({0,18,1.5,"1",false}) do
    T.eq(ReturnPoints.exterior({returnPoint=bad}),nil,"exterior rejects "..tostring(bad))
  end
end

local path=os.getenv("BLACK_ROM")
if not path then return T.finish() end

require("src.core.GameVersion").set("black")
assert(require("src.core.SaveData").persistenceFs()==love.filesystem)
local file=assert(io.open(path,"rb"))
local cart=require("src.import.gen5.Cart").open(file:read("*a"))
file:close()

local Game5=require("src.core.Game5")
local Apps=require("src.core.game5.Apps")
local Inventory=require("src.core.game5.Inventory")
local Services=require("src.core.game5.Services")
local Profile=require("src.core.game5.Profile")
local Persistence=require("src.core.game5.Persistence")
local Ride=require("src.core.game5.field.Ride")
local Fishing=require("src.core.game5.field.Fishing")

math.randomseed(529)
local g,p
local function noFade() end
local function at(map,x,y,dir)
  g:place{map=map,x=x,y=y,dir=dir or "down"}
end
local function start()
  g=Game5.new()
  g:init(cart,{blackMusicVol=0,blackSfxVol=0})
  p=g.player
  p.name,p.stage,p.starter,p.season,p.townMap="Test",5,495,1,true
  p.party={g.battle:mon(497,100,20)}
  function g:ask() return self.answer end
  function g:say(text) self.message=text end
  g.answer=true
  at("town",782,750)
end
local function runMove(id)
  p=g.player
  local mon=p.party[1]
  local spec=g.battle:move(id)
  mon.moves={{id=id,pp=spec.pp}}
  g.message=nil
  g:event(function(game) Moves.use(game,id,mon,noFade) end)
  for _=1,600 do
    if not g.script and g.mode=="field" then break end
    g:step(1/60)
  end
  return g.message
end
local function walkStep(dir)
  require("tests.support.black_turn")(g,dir)
  g:keypressed(dir)
  g:keyreleased(dir)
  for _=1,20 do
    g:step(1/60)
    if not g.motion then return end
  end
  error("unfinished step "..dir)
end
local function advance(mode)
  for _=1,400 do
    if g.mode==mode then return end
    g:step(1/60)
  end
  error("expected "..mode..", got "..g.mode)
end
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

-- 1. Exhaustive a/1/2/6 water tables 4..7 across all areas, seasons, rolls and form bits.
start()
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

-- 2. Flash via canonical Moves.use, all 6 dark caves, battle retention, map change & quickLoad reset.
start()
for _,id in ipairs({325,333,334,352,353,354}) do
  at("zone:"..id,1,1,"down")
  T.eq(dim(g),true,"dark cave zone:"..id.." starts dim")
end
for _,map in ipairs({"town","zone:324","zone:335"}) do
  at(map,1,1,"down")
  T.eq(dim(g),false,"lit map "..map.." stays lit")
  T.eq(runMove(148),g.text:get(157,80),"Flash refused on lit map "..map)
end
at("zone:331",128,357,"down")
at("zone:333",2,14,"down")
assert(Persistence.write(g,"slot1"))
local msg=runMove(148)
T.check(msg==g.battle:label(p.party[1]).." used Flash!" and dim(g)==false,
  "Flash lights dark cave with cartridge line")
T.eq(runMove(148),g.text:get(157,80),"repeat Flash in same cave refused")
g:scene("field")
T.eq(dim(g),false,"same-map return after battle keeps Flash")
g:quickLoad()
p=g.player
T.check(p.map=="zone:333" and dim(g)==true,"quickLoad resets Flash on same dark map")
runMove(148)
T.eq(dim(g),false,"Flash works again after quickLoad")
at("zone:334",5,20,"down")
T.eq(dim(g),false,"the next dark floor stays lit")
runMove(91)
T.check(p.map=="zone:331" and not Dark.lit(p),"Dig clears Flash")

-- 3. Dive descend & Party surfacing across all 4 spots, surface guards & leaving underwater cleanup.
start()
for _,sp in ipairs({{801,276,241},{786,290,242},{816,290,243},{801,308,244}}) do
  at("zone:240",sp[1],sp[2],"down")
  p.services.surf="zone:240"
  runMove(291)
  T.check(p.map=="zone:"..sp[3] and p.services.dive and not p.services.surf
    and Profile.valid(p,g.field,g.battle),"Dive descend valid for zone:"..sp[3])
  runMove(291)
  T.check(p.map=="zone:240" and p.x==sp[1] and p.y==sp[2] and p.services.surf=="zone:240"
    and not p.services.dive and Profile.valid(p,g.field,g.battle),"Dive surface valid from zone:"..sp[3])
end
at("zone:240",801,276,"down")
p.services.surf="zone:240"
runMove(291)
local z240actor=g.field:zone("zone:240").list[1]
p.services.objects["zone:240"]={[z240actor.id]={x=801,y=276}}
T.eq(runMove(291),g.text:get(157,80),"Dive surface refuses occupied return tile")
T.eq(p.map,"zone:241","stays underwater when return tile occupied")
p.services.objects["zone:240"]={}
local savedDive=p.services.dive
p.services.dive={x=1,y=1}
T.eq(runMove(291),g.text:get(157,80),"Dive surface refuses invalid return coordinate")
p.services.dive=savedDive
at("zone:245",15,28,"up")
T.check(p.services.dive~=nil,"Abyssal Ruins keeps dive state")
T.eq(runMove(291),g.text:get(157,80),"Dive surface refused in Abyssal Ruins")
at("home",6,8,"down")
T.check(p.services.dive==nil and not Ride.floating(p),"leaving underwater clears stale dive state")

-- 4. ReturnPoints safety, Teleport across valid points (incl Castelia rail & League), malformed refusal.
start()
for _,bad in ipairs({0,18,1.5,"1",false}) do
  p.returnPoint=bad
  T.eq(Services.recovery(g),nil,"Services.recovery rejects "..tostring(bad))
  at("zone:397",796,659,"down")
  T.eq(runMove(100),g.text:get(157,80),"Teleport refuses invalid returnPoint "..tostring(bad))
  T.eq(p.map,"zone:397","invalid Teleport stays on departure map")
end
p.returnPoint=5
at("zone:397",796,659,"down")
runMove(100)
T.check(p.map=="zone:28" and p.rail~=nil and Profile.valid(p,g.field,g.battle),
  "Teleport to Castelia lands safely on rail")
p.returnPoint=12
p.postgame=true
p.flags[0x960]=true
p.flags[0x969]=true
p.vars[0x40a1]=1
p.vars[0x40b6]=6
at("zone:397",796,659,"down")
runMove(100)
T.check(p.map=="zone:136" and not p.flags[0x969] and Profile.valid(p,g.field,g.battle),
  "Teleport to Pokémon League runs fresh arrival reset")

-- 5. Surf direct beach dismount, same-map Fly/Teleport Surf clear, upper/occupied refusals & Strength holes.
start()
at("zone:240",778,278,"right")
runMove(57)
T.check(p.x==779 and p.y==278 and p.services.surf=="zone:240","Surf mounts direct beach water")
walkStep("left")
T.check(p.x==778 and p.y==278 and not p.services.surf and Profile.valid(p,g.field,g.battle),
  "walking ashore onto direct beach clears Surf")
T.check(Ride.toggle(g) and p.cycling==true,"Bicycle works after beach dismount")
Ride.toggle(g)

at("zone:412",723,311,"down")
runMove(57)
T.eq(p.services.surf,"zone:412","surfing in Undella Town")
p.returnPoint=13
runMove(100)
T.check(p.map=="zone:412" and p.x==760 and p.y==301 and not p.services.surf
  and Profile.valid(p,g.field,g.battle),"same-map Teleport clears Surf on dry doorstep")
at("zone:412",723,311,"down")
runMove(57)
p.party[1].moves={{id=19,pp=15}}
T.check(Services.fly(g,412) and p.map=="zone:412" and p.x==760 and p.y==301 and not p.services.surf
  and Profile.valid(p,g.field,g.battle),"same-map Fly clears Surf on dry doorstep")

at("zone:331",128,357,"down")
p.upper=true
T.eq(Services.faces(g),nil,"Surf refused from upper deck")
p.upper=nil
local obs=g.field:zone("zone:331").list[1]
p.services.objects["zone:331"]={[obs.id]={x=128,y=359}}
T.eq(Services.faces(g),nil,"Surf refused when water behind bank is occupied")
p.services.objects["zone:331"]={}

-- Strength hole safety: sink into empty hole, support boulder on filled hole, block occupied hole.
at("zone:333",11,8,"left")
runMove(70)
T.eq(p.services.strength,"zone:333","Strength activates on map")
for y=7,8 do for x=9,10 do
  T.eq((g.field:objectAt(p,x,y) or {}).id,2,"boulder covers "..x..","..y)
end end
Services.interact(g,"actor",10,8)
T.check(p.services.objects["zone:333"][2].x==8 and p.services.objects["zone:333"][2].sunk==false,
  "boulder halfway over the hole stays up")
p.x=10
Services.interact(g,"actor",9,8)
T.check(p.services.objects["zone:333"][2].x==7 and p.services.objects["zone:333"][2].sunk==true,
  "boulder sinks into empty hole")
for y=7,8 do for x=7,8 do T.eq(g.field:tile(p,x,y),"floor","filled hole at "..x..","..y) end end
p.x=11
p.services.objects["zone:333"][0]={x=9,y=8}
Services.interact(g,"actor",10,8)
T.check(p.services.objects["zone:333"][0].x==8 and p.services.objects["zone:333"][0].y==8
  and p.services.objects["zone:333"][0].sunk==false,"filled hole supports boulder")
p.x=10
Services.interact(g,"actor",9,8)
T.check(p.services.objects["zone:333"][0].x==7 and p.services.objects["zone:333"][0].sunk==false,
  "filled hole supports boulder without re-sinking")
p.x=11
p.services.objects["zone:333"]={[0]={x=7,y=8,sunk=false},[2]={x=9,y=8,sunk=false}}
Services.interact(g,"actor",10,8)
T.eq(p.services.objects["zone:333"][2].x,9,"occupied hole blocks boulder push")

-- tests/black/controls_hm.lua plays these pushes in the original.
p.services.objects["zone:333"]={}
for _,step in ipairs({{2,14,3,14,4,15},{3,14,4,14,5,15},{5,13,5,14,5,16},{5,14,5,15,5,17}}) do
  p.x,p.y=step[1],step[2]
  Services.interact(g,"actor",step[3],step[4])
  local moved=p.services.objects["zone:333"][0]
  T.same({moved.x,moved.y,moved.sunk},{step[5],step[6],step[6]==17},"push from "..step[1]..","..step[2])
end
T.eq(g.field:tile(p,5,16),"floor","the filled hole can be crossed")

-- 6. Reusable Super Rod via Bag (dual/single) and Ready (single/multi + unowned refusal) + surf fishing.
start()
at("zone:331",128,357,"down")
p.ready={4}
g.message=nil
g:press("y")
T.check(g.message==g.text:get(18,91) and not g.fishing and not g.encounter,"Ready refuses unowned Super Rod")
p.ready=nil

assert(Inventory.add(p,447))
T.check(not Inventory.add(p,447) and Inventory.usable(cart,447),"one reusable Super Rod")
g.dualScreen=true
g:event(Apps.open,2,noFade)
for i,id in ipairs(g.items) do if id==447 then g.cursor=i break end end
g:press("y")
T.same(p.ready,{4},"Bag Y registers Super Rod to Ready")
g:press("a")
g:press("a")
T.check(g.fishing~=nil,"dual-screen Bag starts Fishing.use")
reel()
T.eq(Inventory.count(p,447),1,"dual-screen Bag keeps Super Rod")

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
advance("battle")
local _,r6List=g.battle.data:wildSpecies(84,6,1)
T.check(g.battle.foe and r6List[g.battle.foe.id] and g.battle.waterEncounter
  and g.battle.place.background==0 and Inventory.count(p,447)==1,
  "single-screen Bag fishes live water battle and retains rod")

start()
assert(Inventory.add(p,447))
p.ready={4}
at("zone:331",128,357,"down")
for _=1,40 do
  g:press("y")
  reel()
  if g.encounter then break end
end
advance("battle")
T.check(g.battle.foe and g.battle.waterEncounter and Inventory.count(p,447)==1,
  "single-entry Ready casts Super Rod and retains rod")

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
advance("battle")
T.check(g.battle.foe and g.battle.waterEncounter and Inventory.count(p,447)==1,
  "multi-entry Ready casts Super Rod and retains rod")

start()
assert(Inventory.add(p,447))
at("zone:240",799,276,"right")
p.services.surf="zone:240"
for _=1,40 do
  g:event(Apps.useItem,447,noFade)
  reel()
  if g.encounter then break end
end
advance("battle")
local _,uList=g.battle.data:wildSpecies(73,6,1)
T.check(g.battle.foe and uList[g.battle.foe.id] and g.battle.waterEncounter
  and g.battle.place.terrain==6 and Inventory.count(p,447)==1,
  "fishing while surfing into deep water (attr 67) starts valid water battle")
T.eq(Fishing.spot({player={map="zone:241",x=3,y=0,dir="left",rail=1,services={dive={x=801,y=276}}},field=g.field}),
  nil,"Fishing.spot refuses underwater rail")

-- 7. Seamless Surf water-route crossings (Undella Town <-> Undella Bay -> Dive 242, Route 17 <-> 18 / P2 Lab),
-- save safety, refusals, and failed Script.enter rollback preserving Surf.
start()
p.repelSteps=200
at("zone:412",766,305,"down")
runMove(57)
T.check(p.x==766 and p.y==306 and p.services.surf=="zone:412","Surf mounts Undella Town beach")
walkStep("right")
walkStep("right")
T.check(p.map=="zone:240" and p.x==768 and p.y==306 and p.services.surf=="zone:240" and not g.scriptError,
  "ordinary input surfs Undella Town -> Undella Bay across contiguous water seam")
T.eq(g.track,0x3f5,"Surf music stays active across water seam")
T.check(Profile.valid(p,g.field,g.battle),"profile valid after crossing into Undella Bay")
T.check(Persistence.write(g,"slot1"),"save succeeds at Undella Bay water destination")
local savedBay=assert(Persistence.read(g,"slot1"))
T.check(savedBay.map=="zone:240" and savedBay.x==768 and savedBay.y==306 and savedBay.services.surf=="zone:240",
  "reloaded save preserves Undella Bay surf position")
for _=1,10 do walkStep("right") end
for _=1,16 do walkStep("up") end
for _=1,8 do walkStep("right") end
T.check(p.map=="zone:240" and p.x==786 and p.y==290 and p.services.surf=="zone:240",
  "surfed from Undella Bay seam to Dive spot 242")
runMove(291)
T.check(p.map=="zone:242" and p.services.dive and not p.services.surf
  and Profile.valid(p,g.field,g.battle),"Dive reached via Undella water seam")
runMove(291)
T.check(p.map=="zone:240" and p.x==786 and p.y==290 and p.services.surf=="zone:240",
  "surfaced back to Undella Bay Dive spot")
at("zone:240",768,306,"left")
p.services.surf="zone:240"
walkStep("left")
T.check(p.map=="zone:412" and p.x==767 and p.y==306 and p.services.surf=="zone:412"
  and Profile.valid(p,g.field,g.battle),"ordinary input surfs back Undella Bay -> Undella Town")
walkStep("up")
T.check(p.map=="zone:412" and p.x==767 and p.y==305 and not p.services.surf
  and Profile.valid(p,g.field,g.battle),"stepping ashore onto Undella Town beach clears Surf")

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

-- Refusals: dry land, stale surf on dry land, wall bypass, occupied water, upper/dive/non-adjacent, stage 0.
T.eq(g.field:tile(p,704,735),"wall","dry beach cannot walk into water across seam")
walkStep("up")
T.check(p.map=="zone:423" and p.x==704 and p.y==736 and not p.services.surf,
  "ordinary input from dry beach refuses water seam entry")
p.services.surf="zone:423"
T.eq(g.field:tile(p,704,735),"wall","stale surf flag on dry land cannot enter water seam")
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

p.stage=0
walkStep("right")
T.check(p.map=="zone:412" and p.x==767 and p.y==306 and p.services.surf=="zone:412",
  "stage 0 story guard blocks water seam warp")
p.stage=5

local Script=require("src.core.game5.script.Script")
local realEnter=Script.enter
Script.enter=function() return nil,"injected seam entry failure",false end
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
