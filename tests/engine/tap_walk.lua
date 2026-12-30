local T = require("tests.harness")
love = love or require("tests.love_stub")
local Walk = require("src.world.TapWalk")
local View = require("src.render.TapView")
local Tilt = require("src.render.Tilt")
local Viewport = require("src.render.GameViewport")
local Collision = require("src.world.Collision")

-- Offset companion viewport, skin cutout, non-square display scale and tilt.
Viewport.rect = {x=60,y=20,width=560,height=390}
Tilt.setLevel(3)
Tilt.update(1)
local v = View.capture({vux=30,vuy=10,vuw=500,vuh=360,camX=7,camY=11},
  20,0,2,1.5,260,250,true)
local x, y = Tilt.groundPoint(10*16+8-7, 4*16+8-11, 260,250)
Tilt.reset()
local tx, ty = View.pick(v, 60+20+2*x, 20+1.5*y)
T.eq(tx,10,"pick using the frame's recorded tilt and viewport")
T.eq(ty,4,"pick using vertical scale and camera offset")
T.eq(View.pick(v,85,110),nil,"outside skin")
T.eq(View.pick(v,5,110),nil,"outside companion viewport")
Viewport.rect = nil

local map = {id="test", def={tileset="test"}}
function map:inBounds(a,b) return a>=0 and b>=0 and a<7 and b<5 end
function map:isWalkableCell(a,b) return not (a==3 and b==2) end
function map:isGrassCell(a,b) return a==3 and b==1 end
function map:warpAtCell(a,b) return a==3 and b==3 end
function map:warpPadOrHoleAt() end
function map:isCounterCell(a,b) return a==3 and b==2 end
function map:signAtCell() end
local p = {cellX=1,cellY=2,facing="right"}
local world = {map=map,player=p,entities={p},talks=0}
function world:inputBlocked() return self.busy end
function world:bookshelfAt() end
function world:interact() self.talks = self.talks+1 end
function world:npcAtCell(a,b) return Collision.occupied(self.entities,a,b,p) end
local game = {overworld=world, stack={top=function() return world end},data={field={}},
  tapView=View.capture({map="test",vux=0,vuy=0,vuw=112,vuh=80,camX=0,camY=0},0,0,1,1,112,80)}
local function tap(a,b)
  Walk.tap(game,1,16*a+8,16*b+8)
end
local function advance()
  local dir = Walk.direction(game)
  if not dir then return end
  p.cellX,p.cellY = Collision.target(p.cellX,p.cellY,dir)
  T.check(map:isWalkableCell(p.cellX,p.cellY),"no wall shortcut")
  T.check(not map:warpAtCell(p.cellX,p.cellY),"no warp shortcut")
  T.check(not world:npcAtCell(p.cellX,p.cellY),"no NPC shortcut")
end
local function finish()
  for _=1,24 do
    if not game.tapWalk then return end
    advance()
  end
  error("walk did not finish")
end

tap(5,2)
advance()
local nextTile = game.tapWalk.node.next.next
world.entities[2] = {cellX=nextTile.x,cellY=nextTile.y}
finish()
T.eq(p.cellX,5,"replanned around moving NPC")
T.eq(p.cellY,2,"reached goal")
T.eq(world.talks,0,"walk did not press A")
p.cellX,p.cellY = 0,2
local npc = {cellX=5,cellY=2}
world.entities[2] = npc
tap(5,2)
advance()
npc.cellX = 4
finish()
T.eq(p.cellX,2,"followed NPC to counter")
T.eq(p.facing,"right","faced NPC")
T.eq(world.talks,1,"interacted exactly once")
tap(2,2)
finish()
T.eq(world.talks,2,"player tile is A")
tap(1,1)
world.busy = true
Walk.update(game)
T.eq(game.tapWalk,nil,"script interrupts route")
tap(1,1)
T.eq(game.tapWalk,nil,"script owns input")
world.busy = false
Walk.press(game,1,"mouse","mouse",24,24,0,0,nil,2)
T.eq(game.tapWalk,nil,"secondary click ignored")
local runtime = require("src.mods.Runtime")
local wantsHook = runtime.wantsHook
runtime.wantsHook = function(name) return name == "input.pointer" end
function game:pointerEvent() return true end
Walk.press(game,1,"mouse","mouse",24,24,0,0,nil,1)
T.eq(game.tapWalk,nil,"mod consumed the press")
T.eq(game.modPointers.mouse.held,1,"consumed pointer still tracked for release")
runtime.wantsHook = wantsHook

game.save = {options={tapToMove=false}}
Walk.press(game,1,"mouse","mouse",24,24,0,0,nil,1)
T.eq(game.tapWalk,nil,"disabled map clicks do not walk")
Walk.press(game,1,"touch",7,40,40,0,0,1)
T.eq(game.tapWalk,nil,"disabled player taps do not interact")
game.save.options.tapToMove = true
tap(1,1)
T.check(game.tapWalk,"re-enabled without a restart")
game.save.options.tapToMove = false
Walk.update(game)
T.eq(game.tapWalk,nil,"disabling cancels an active route")
game.save.options.tapToMove = true

-- A continuous wall with one south-facing ledge. Jumping is optional
-- only if the player can actually reach the selected tile on the far side.
game.data.field.ledges = {{tileset="test",facing="down",input="down",standingTile=1,ledgeTile=2}}
function map:cellTile(a,b)
  if a==2 and (b==1 or b==2) then return b end
  return 0
end
function map:isWalkableCell(a,b) return b~=2 and not (b==4 and a==3) end
function map:warpAtCell(a,b) return self.trap and a==2 and b==3 end
world.entities[2] = nil
p.cellX,p.cellY,p.facing = 2,1,"down"
tap(2,4)
T.eq(Walk.direction(game),"down","hop toward reachable goal")
T.eq(game.tapWalk.node.next.y,3,"planned hop skips the wall")
p.cellY = 3
T.eq(Walk.direction(game),"down","continue after the landing")
p.cellY = 4
T.eq(Walk.direction(game),nil,"stop at destination")
tap(2,1)
finish()
T.eq(p.cellY,3,"cannot hop backwards")
p.cellY = 1
tap(3,4)
finish()
T.eq(p.cellY,1,"unreachable goal does not cause a drop")
p.cellX = 2
map.trap = true
tap(2,4)
T.eq(Walk.direction(game),nil,"unrelated warp blocks the landing")
map.trap = false
tap(2,4)
T.eq(Walk.direction(game),"down","free landing")
world.entities[2] = {cellX=1,cellY=3,targetX=2,targetY=3,moving=true}
T.eq(Walk.direction(game),nil,"recheck landing before committing to a jump")
T.finish()
