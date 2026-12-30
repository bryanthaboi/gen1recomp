-- Prepared host check. The route and all the launch pairs are covered
-- separately in test_black_sixth_gym.
local rom=os.getenv("BLACK_ROM")
if not rom or rom=="" then return end
love=require("tests.love_stub")
love.audio=nil
local T=require("tests.harness").suite("Black cannon input")
local Game5=require("src.core.Game5")
local Story=require("src.core.game5.Story")
local file=assert(io.open(rom,"rb"))
local bytes=assert(file:read("*a"))
file:close()
require("src.core.GameVersion").set("black")
assert(require("src.core.SaveData").persistenceFs()==love.filesystem)
local g=Game5.new()
g:init(require("src.import.gen5.Cart").open(bytes),{})
local p=g.player
p.map,p.x,p.y,p.dir,p.stage="zone:108",15,30,"up",5
p.name,p.season,p.starter="Test",1,495
p.party[1]=g.battle:mon(495,36)
g:scene("field")
local function key(k)
  g:keypressed(k)
  g:keyreleased(k)
  g:step(1/60)
end

local tile=g.field.tile
local probes=0
function g.field:tile(player,x,y,...)
  if x==15 and y==19 then probes=probes+1 return "actor" end
  return tile(self,player,x,y,...)
end
key("z")
T.eq(probes,0,"talk does not launch")
key("up")
T.eq(probes,1,"checks occupied destination")
T.check(g:quickSaveAllowed() and p.x==15 and p.y==30,"blocked landing keeps origin")
g.field.tile=nil

-- A trainer event must be able to start on the landing tick. Exercise
-- actual script dispatch without depending on which trainer is watching.
local step=Story.step
local arrivals=0
function Story.step(game,from)
  arrivals=arrivals+1
  T.check(not game.script and not game.cannonFlight,"flight has already closed")
  T.check(from.x==15 and from.y==30,"origin available for rollback")
  game:event(function(host) host:notice("Landed") end)
  return true
end
local frame,cues=0,{}
local effect=g.audio.effect
function g.audio:effect(id)
  cues[#cues+1]={frame,id}
  return effect(self,id)
end
-- Keep the direction held across the camera pause, all 80 samples and
-- the landing. A new press must not be required to finish the flight.
g:keypressed("up")
g:step(1/60)
local phases={}
local keys={[1]="f1",[2]="f2",[3]="z",[4]="right",[58]="z",[125]="f1"}
for tick=1,137 do
  frame=tick
  phases[assert(g.cannonFlight).phase]=true
  if keys[frame] then key(keys[frame]) else g:step(1/60) end
  g:step(1/60)
  assert(not g:quickSaveAllowed() and p.x==15 and p.y==30)
end
T.check(phases.load and phases.flight and phases.land,"all flight phases")
T.check(not love.filesystem.getInfo("saves/black/slot1.lua"),"no in-flight save")
frame=138
g:step(1/60)
g:step(1/60)
T.check(g.hint=="Landed" and not g.field.cannonFlight,"landing event at tick 138")
T.check(p.x==15 and p.y==19 and g.steps==1,"one completed step")
g:step(1/60)
T.check(not g.motion and not g.cannonFlight and p.x==15 and p.y==19,"held input stays at landing")
g:keyreleased("up")
g.audio.effect=effect
T.same(cues,{{9,1688},{43,1689},{58,1696},{97,1686},{125,1687}},"each shot cue occurs once")
Story.step=step
T.eq(arrivals,1,"no duplicate landing")
g:reset()
T.finish()
