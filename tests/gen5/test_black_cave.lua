-- Prepared winter walking fixture. The real encounter rate and species
-- rolls run unchanged. No campaign save or catch is involved.
local T=require("tests.harness")
local Lighting=require("src.core.game5.battle.Lighting")
T.eq(Lighting.sceneKey(false,{cave=true}),"cave","cave background")
T.eq(Lighting.sceneKey(false,{cave=true,environment="water"}),"water","explicit background")
T.eq(Lighting.sceneKey(false,{}),"grass","ordinary outdoor background")
local path=os.getenv("BLACK_ROM")
if not path then return T.finish("Black cave lighting") end
love=require("tests.love_stub")
love.audio=nil
require("src.core.GameVersion").set("black")
assert(require("src.core.SaveData").persistenceFs()==love.filesystem)
local f=assert(io.open(path,"rb"))
local cart=require("src.import.gen5.Cart").open(f:read("*a"))
f:close()
local g=require("src.core.Game5").new()
g:init(cart,{blackMusicVol=0,blackSfxVol=0})
local p,field,b=g.player,g.field,g.battle
p.stage,p.starter,p.name,p.season=5,495,"Test",4
p.party[1]=b:mon(497,50,20)

local function method(map,x,y,attr,expected,cave)
  local pos={map=map,x=x,y=y,stage=5,season=4}
  T.eq(field:attribute(pos,x,y),attr,"surface at "..x..","..y)
  local m,c=field:encounterMethod(pos)
  T.check(m==expected and c==cave,"land method for "..attr)
end
method("route",784,682,4,1,false)
method("zone:331",128,357,6,2,false)
method("route",789,673,3,nil,nil)
method("route",776,706,63,4,false)
method("zone:202",60,14,10,1,true)
T.eq(field:zone("zone:202").encounter,46,"mountain table")
T.eq(b:rate(46,1,4),3,"winter land rate")
T.eq(b:rate(46,2,4),0,"no dark grass table")
T.eq(b.data:wild(1,46,2,4),nil,"zero rate has no encounter")

local checks,grass=0,0
local rate,effect=b.rate,g.audio.effect
function b:rate(area,kind,season)
  assert(area==46 and kind==1 and season==4)
  checks=checks+1
  return rate(self,area,kind,season)
end
function g.audio:effect(id,...)
  if id==1657 then grass=grass+1 end
  return effect(self,id,...)
end
local function step(dir)
  require("tests.support.black_turn")(g,dir)
  g:keypressed(dir)
  g:keyreleased(dir)
  g:step(1/60)
  assert(g.motion and g.motion.kind=="floor")
  for _=1,18 do
    g:step(1/60)
    if not g.motion then return end
  end
  error("unfinished cave step")
end

g:place({map="zone:202",x=60,y=14,dir="left"})
step("left")
step("right")
T.eq(checks,0,"two safe steps")
for i=1,1500 do
  step(i%2==1 and "left" or "right")
  assert(checks==i,"one rate check per eligible landing")
  if g.encounter then break end
end
T.eq(grass,0,"no grass footstep")
assert(g.encounter and g.encounter.kind=="wild")
for _=1,200 do
  if g.mode=="battle" then break end
  g:step(1/60)
end
T.check(g.mode=="battle" and b.foe and b.season==4 and b.cave and not b.waterEncounter,
  "walking starts an ordinary winter cave battle")
T.eq(Lighting.sceneKey(b.inside,b),"cave","field to battle presentation")

-- A real step event at the third landing consumes the turn first.
local other=require("src.core.Game5").new()
other:init(cart,{blackMusicVol=0,blackSfxVol=0})
other.player.stage,other.player.starter,other.player.season=5,495,4
other.player.party[1]=other.battle:mon(497,50,20)
other:place({map="zone:202",x=49,y=14,dir="right"})
function other.battle:rate() error("rolled on scripted step") end
g=other
step("right")
step("right")
step("right")
T.check(g.script and not g.scriptError and not g.encounter,"script before encounter")
T.finish("Black cave walking")
