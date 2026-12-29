-- Real Black host and input handlers. The field below is a flat, empty room.
love=require("tests.love_stub")
local T=require("tests.harness").suite("Black controls")
local Input=require("src.core.Input")
local Game=require("src.core.Game5")
local view=require("src.core.game4.Preferences")
local function noop() end
local game=Game.new()
game.mode,game.menu,game.audio="field",require("src.core.game5.Menu").new({}),{advance=noop,effect=noop,pause=noop}
game.player={stage=0,x=8,y=30,map="room",dir="down",playtime=0}
game.field={
  camera=function(_,_,x,y) return x,y,1,1,0,0 end,
  actors=function() return {} end,
  tile=function() return "floor" end,
}
Input:init(true)
local function key(name,action)
  game:keypressed(name)
  game:keyreleased(name)
  Input:step()
  T.check(Input:wasPressed(action) and not Input:isDown(action),name.." between ticks")
  Input:step()
  T.check(not Input:wasPressed(action),name.." fires once")
end
key("kpenter","start")
key("escape","start")
key("z","a")
key("x","b")
key("tab","select")
key("q","l")
key("e","r")
Input:applyBindings({a={key="f6",pad="x"}})
game.dualScreen=false
key("f6","a")
T.check(not game.dualScreen,"binding takes precedence over display shortcut")
game:gamepadpressed(nil,"x")
game:gamepadreleased(nil,"x")
Input:step()
T.check(Input:wasPressed("a") and not Input:isDown("a"),"controller remapping")
Input:applyBindings(nil)

local function pointer(x,y,button,synthetic)
  local l,t,s=view.viewport(game.dualScreen)
  game:mousepressed(l+2*s*(x+.25),t+2*s*(y+.25),button or 1,synthetic)
end
pointer(160,96,2)
pointer(160,96,1,true)
T.check(not game.route,"secondary clicks and touch-generated mouse events ignored")
pointer(160,96)
T.same({game.route.goal.x,game.route.goal.y},{10,30},"two tiles right")
T.check(not game:quickSaveAllowed(),"route prevents saving")
game:keypressed("left")
game:keyreleased("left")
game:step(1/60)
T.check(not game.route and not game.tapMark and game.player.dir=="left" and game.player.x==8,"manual input cancels tap")
game:keypressed("left")
game:keyreleased("left")
game:step(1/60)
T.eq(game.player.x,7,"the next tap steps")
game.motion=nil
game:keypressed("x")
Input:step()
pointer(160,96)
game:step(1/60)
T.eq(game.motion.duration,8/60,"held B runs on the first planned step")
game:keyreleased("x")
-- The world has moved one tile, but its picture is still halfway through the step.
game.motion.elapsed=game.motion.duration/2
pointer(151,96)
T.eq(game.route.goal.x,9,"hit test uses the interpolated camera")
game:skinAction("fast_forward_hold",true)
game:focus(false)
T.check(not game.route and not game.tapMark and not game.skinSpeed,"focus loss clears route and speed")
game:onResume()
game.motion=nil
game.dualScreen=true
pointer(160,96)
game:joystickremoved()
T.check(not game.route and not game.tapMark,"controller disconnect cancels navigation")
pointer(160,96)
game:skinAction("menu",true)
T.check(not game.route and game.mode=="menu" and game.menu.unlit,"menu interrupts tap-to-walk")

-- Queued taps belong to their current session only.
game.motion={elapsed=0,duration=1}
pointer(30,192+60)
T.check(game.pendingTap and math.floor(game.pendingTap[1])==30,"lower LCD queues the local coordinates")
game:visible(false)
T.check(not game.pendingTap and not game.pending,"backgrounding drops pending actions")
game:onResume()
game.motion=nil
game.mode="field"
for _,field in ipairs({"script","motion","route","pendingTap","pending"}) do
  game[field]=true
  T.check(not game:quickSaveAllowed(),field.." protects save and load")
  game[field]=nil
end
T.check(game:quickSaveAllowed(),"idle field can save")
local exits=0
game.returnToLauncher=function() exits=exits+1 end
game:leave()
game:leave()
pointer(160,96)
game:keypressed("left")
Input:step()
T.check(exits==1 and not game.route and not Input:wasPressed("left"),"one return and no late input")
T.finish()
