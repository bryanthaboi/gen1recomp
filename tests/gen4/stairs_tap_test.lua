-- luajit tests/gen4/stairs_tap_test.lua
-- Issue 3284: a tap leads onto stairs or an escalator, and its frame is still
-- drawn there. That asks the scene whether the gym's lift is moving.
local T=require("tests.harness").suite("HeartGold stairs after a tap")
love=require("tests.love_stub")
local Game=require("src.core.Game4")
local FieldLayer=require("src.core.ds.FieldLayer")
local Pipelines=require("src.mods.DSPipelines")
local Poison=require("src.core.game4.field.Poison")
local Scene=require("src.core.game4.Scene")
local Stairs=require("src.core.game4.field.Stairs")
local function noop() end
love.graphics.setLineStyle,love.graphics.polygon=noop,noop
FieldLayer.draw=function(_,_,_,_,paint) paint() end
Pipelines.draw=function(_,_,paint,overlay) paint();overlay() end
Poison.draw=noop

local function ride(stairs,tapped,entering)
  local game=Game.new()
  local player={map=1,x=4,z=4,y=0,dir="up",playtime=0,settings={1,0,0,0,0,0},flags={},party={}}
  game.time,game.player,game.world=1,player,{player=player}
  game.events,game.hud={},{draw=noop}
  game.cast=function() return {{x=4,z=4}} end
  local corners,direct=0
  game.scene=setmetatable({world=game.world,view={ground=0},overlay=noop,
    height=function() return 0 end,
    project=function(_,x,_,z) corners=corners+1;return x,z end,
    draw=function(self) direct=self.climbing end},Scene)
  game.motion=Stairs.new(game,{stairs=stairs,fromX=4,fromZ=4,toX=4,toZ=4,map=2,x=4,z=4,dir="up"},1,8)
  game.motion.entering=entering
  if tapped then game.tapMark={goal={map=1,x=4,z=4,y=0,warp=true},time=1} end
  local ok,err=pcall(game.field,game)
  return ok,tostring(err),corners,direct
end

for _,kind in ipairs({{94,"stairs to the right"},{95,"stairs to the left"},{106,"escalator"},
    {107,"escalator back"},{60,"ladder"},{61,"ladder down"},{62,"ladder up"}}) do
  local ok,err,corners=ride(kind[1],true)
  T.check(ok,kind[2]..": "..err)
  T.eq(corners,4,kind[2]..": the frame of the tap is drawn")
end
-- The camera follows at once when the player comes off a ladder only.
for _,kind in ipairs({{60,true},{61,true},{62,true},{94,false},{106,false}}) do
  local _,_,_,direct=ride(kind[1],false,true)
  T.eq(not not direct,kind[2],"camera after "..kind[1])
end
T.finish()
