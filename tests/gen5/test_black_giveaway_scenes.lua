-- Giveaway scenes, played through the game clock and key presses.
-- BLACK_ROM=<IRBO> luajit tests/gen5/test_black_giveaway_scenes.lua
love=require("tests.love_stub")
local T=require("tests.harness").suite("Black giveaway scenes")
local Stage=require("src.core.game5.script.Stage")
local Clock=require("src.core.game5.Clock")

for _,row in ipairs({{0,0,0},{55,3*55/110,0},{110,3,0},{190,3,0},{230,0,1.5},{270,0,0}}) do
  local x,y=Stage.circle(row[1])
  if row[1]==55 then x,y=math.abs(x),0 end
  if row[1]==230 then x,y=0,math.sqrt(x*x+select(2,Stage.circle(230))^2) end
  T.check(math.abs(x-row[2])<1e-6 and math.abs(y-row[3])<1e-6,"dance circle at tick "..row[1])
end

local date=Clock.date
for _,row in ipairs({{3,4},{5,0},{10,1},{17,2},{20,3}}) do
  Clock.date=function() return {hour=row[1],month=1} end
  T.eq(Clock.period({player={}}),row[2],"period at hour "..row[1])
end
Clock.date=date

local rom=os.getenv("BLACK_ROM")
if not rom then T.finish() return end
love.audio=nil
local file=assert(io.open(rom,"rb"))
local cart=require("src.import.gen5.Cart").open(file:read("*a"))
file:close()
require("src.core.GameVersion").set("black")
local Game5=require("src.core.Game5")
local Script=require("src.core.game5.script.Script")
local Services=require("src.core.game5.Services")
local Inventory=require("src.core.game5.Inventory")

local function start(map,x,y,setup,rail)
  local g=Game5.new()
  g:init(cart,{})
  local p=g.player
  p.name,p.stage,p.starter,p.trainerId="Test",6,495,77
  p.flags,p.vars=p.flags or {},p.vars or {}
  p.party={g.battle.data:mon(134,100)}
  p.party[1].moves[1]={id=57,pp=15}
  if setup then setup(g,p) end
  g:place({map=map,x=x,y=y,dir="down",rail=rail})
  g:event(function() assert(Script.enter(g,g.field:zone(p.map),true)) end)
  return g,p
end

local function guest(id,place,shiny)
  return function(g,p)
    local mon=g.battle.data:mon(id,50)
    mon.fateful,mon.metLocation,mon.shiny=true,place or 1,shiny
    p.party[2]=mon
  end
end

local function press(g,k)
  require("tests.support.black_turn")(g,k)
  g:keypressed(k)
  g:keyreleased(k)
  g:update(1/60)
end

-- Answers yes, wins with the first move and keeps the offered names.
local function finish(g,name)
  local seen={}
  for i=1,20000 do
    if g.scriptError then T.check(false,name..": "..g.scriptError) return seen end
    if not g.script then return seen end
    if g.cruise then seen.cruise=true end
    if g.field.release then seen.release=true end
    if g.field.cutin then seen.cutin=true end
    local menu=g.mode=="services" and g.service or {}
    local first=menu.learn and menu.select.index==5 and not menu.asking
    local keep=g.mode=="battle" and g.battle.mode=="ask"
    if i%12==0 then press(g,keep and "x" or g.mode=="name" and "return" or first and "down" or "z")
    else g:update(1/60) end
  end
  T.check(false,name.." never ended in mode "..g.mode)
  return seen
end

local function talk(g,dir)
  press(g,dir)
  for _=1,20 do g:update(1/60) end
  press(g,"z")
end

local function knows(mon,id)
  for _,m in ipairs(mon.moves) do if m.id==id then return true end end
  return false
end

local g,p=start("zone:47",4,7,function(g,p)
  guest(251,30010)(g,p)
  Inventory.add(p,1,1)
  Inventory.add(p,4,3)
end)
finish(g,"Celebi arrival")
talk(g,"up")
local seen=finish(g,"Celebi")
T.check(seen.release,"Celebi leaves its ball")
T.eq(p.party[3] and p.party[3].id,570,"Zorua joins")
T.eq(p.party[2].metLocation,30011,"Celebi's scene is spent")

g,p=start("zone:53",5,5,guest(648))
finish(g,"Meloetta arrival")
talk(g,"up")
seen=finish(g,"Meloetta")
T.check(seen.release and seen.cutin,"Meloetta dances and remembers")
T.check(knows(p.party[2],547),"Relic Song")

g,p=start("zone:346",30,49,function(g,p)
  guest(647)(g,p)
  for i,id in ipairs({638,639,640}) do p.party[i+2]=g.battle.data:mon(id,50) end
end)
finish(g,"Keldeo")
T.check(knows(p.party[2],548),"Secret Sword")
for _,a in ipairs(g.field:actors(p)) do
  T.check(a.id>3,"visitor "..a.id.." went back into its ball")
end
T.check(Services.valid(p,g.battle.data,g.field),"visit can be saved")
p.services.removed.ids[1]=false
T.check(not Services.valid(p,g.battle.data,g.field),"damaged visit refused")
p.services.removed.ids[1]=true
g:event(function() assert(Script.enter(g,g.field:zone(p.map),true)) end)
finish(g,"Keldeo return")
T.eq(p.services.removed,nil,"a new visit starts over")

g,p=start("zone:239",4,3,guest(649))
finish(g,"Genesect arrival")
talk(g,"up")
finish(g,"Genesect")
local drives=0
for id=116,119 do drives=drives+Inventory.count(p,id) end
T.eq(drives,2,"two Drives")

g,p=start("zone:36",0,3,function(_,p)
  Inventory.add(p,574,1)
  require("src.core.game5.script.Giveaways").admit(p,"liberty")
end,0)
finish(g,"pier")
talk(g,"left")
seen=finish(g,"Liberty Garden trip")
T.check(seen.cruise,"the ship leaves the pier")
T.check(p.map=="zone:235" and p.x==296 and p.y==748,"Liberty Garden landing")
T.check(require("src.core.game5.field.Harbor").uses(p),"Team Plasma's ship is moored")
p.vars[0x4091]=5
g:event(function() assert(Script.enter(g,g.field:zone(p.map),true)) end)
finish(g,"Liberty Garden")
T.check(not require("src.core.game5.field.Harbor").uses(p),"the ship is gone after Victini")
talk(g,"left")
finish(g,"trip back")
local sailor=g.field:zone("zone:36").actors[2]
T.check(p.map=="zone:36" and p.rail==sailor.rail and p.x==3 and p.y==sailor.y,"back at the pier")
T.finish()
