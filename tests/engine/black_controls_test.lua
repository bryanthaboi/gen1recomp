-- No cartridge, graphics context or audio device. Exercise the real input
-- controller with native reply structures and a simulated in-flight write.
local ok,ffi=pcall(require,"ffi")
if not ok then print("Black controls need LuaJIT") return end
local C=require("src.core.game5.native.Client").bind()
local bit=require("bit")
love=require("tests.love_stub")
local T=require("tests.harness").suite("Black native controls")
local Input=require("src.core.Input")
local Game=require("src.core.game5.native.Game")
local Bindings=require("src.core.game5.native.Bindings")
local Local=require("src.core.game5.native.Local")
local Walk=require("src.core.game5.native.Walk")
local view=require("src.core.game4.Preferences")
local function noop() end
local field=C.BLACK_IN_GAME+C.BLACK_FIELD+C.BLACK_FREE
local function console()
  local f=ffi.new("BlackFrame")
  f.flags,f.gift_status,f.frame=field,-100,1
  local input=ffi.new("BlackInput")
  input.zoom=4096
  return {frame=f,input=input,send=function() return true end,
    receive=function(self) self.busy=false return true end}
end
local game=Game.new()
game.native=console()
game.audio={queue=noop,pause=noop,effect=noop}
game.host=require("src.core.SaveData").defaultOptions()
game.field.zoom,game.speedOverride,game.scripted=1,1,true
game:received()
Input:init(true)
Bindings.apply(game.host)
T.check(Input.padPollSet.x and Input.padPollSet.y,"pad polling includes DS buttons")
local function key(name)
  game:clearInput()
  game:keypressed(name)
  game:keyreleased(name)
  return game:keys()
end
T.eq(key("p"),8,"physical Start")
T.eq(key("escape"),1024,"field Menu")
T.eq(key("c"),1024,"DS X")
T.eq(key("v"),2048,"DS Y")
T.eq(key("tab"),4,"Select")
T.eq(key("q"),512,"L")
T.eq(key("e"),256,"R")
game.mode="opening"
T.eq(key("escape"),8,"title Menu")
game.mode="field"
local global={a={key="c",pad="x"}}
Bindings.apply({bindings=global})
T.eq(key("c"),1,"global key precedence")
T.eq(Input.padBindings.x,"a","global pad precedence")
Bindings.apply(game.host)
game:clearInput()

-- A released click must keep its own coordinates when the next press
-- arrives before the first sample. Two fingers cannot own one stylus.
game.dualScreen=true
local l,t,s=view.viewport(true)
local function tap(id,x,y,drag)
  game:point(id,l+2*s*(x+0.25),t+2*s*(192+y+0.25),drag)
end
tap(1,21,32)
game:lift(1)
tap(2,89,99)
tap(3,222,144)
tap(2,91,103,true)
game:lift(2)
local req=game.native.input
local function sample()
  game:submit(false,false)
  if bit.band(req.flags,C.BLACK_TOUCH)~=0 then return req.touch_x*1000+req.touch_y end
  return 0
end
for i=1,4 do T.eq(sample(),21032,"first click "..i) end
for i=1,2 do T.eq(sample(),0,"stylus up "..i) end
for i=1,4 do T.eq(sample(),91103,"drag "..i) end
tap(4,11,30)
game:focus(false)
T.eq(sample(),0,"focus change cleared pending taps")

-- A resistive screen reports the midpoint when both thumbs are down.
game.native.frame.overlay=101
tap(9,20,129)
T.eq(sample(),20129,"Feeling Check left thumb")
game:mousepressed(0,0,2,false)
T.eq(sample(),127129,"Feeling Check mirrored right click")
game:mousereleased(0,0,2)
tap(10,236,117)
T.eq(sample(),128123,"Feeling Check two contacts")
game:lift(10)
T.eq(sample(),20129,"Feeling Check right thumb released")
game:clearInput()
game.native.frame.overlay=21

-- The camera used when the picture was made is the one the player saw.
local f=game.native.frame
f.video=C.BLACK_SCREEN
f.camera[0],f.camera[1],f.camera[2]=8.5,12,39.5
f.camera[4],f.camera[6],f.camera[8]=1,8.5,30.5
f.camera[10],f.camera[11],f.camera[12]=0.34,0.94,1.333
f.x,f.z=8,30
game:received()
f.video,f.x,f.camera[0],f.camera[6]=0,10,10.5,10.5
game:received()
Walk.tap(game,128,96)
T.eq(game.route.x,8,"skipped frame did not move the tap")
game:keypressed("left")
game:submit(false,false)
T.check(not game.route and req.buttons==32,"manual input cancels tap")
game:clearInput()

-- A momentary run modifier must survive the native terrain query.
game:keypressed("x")
Walk.tap(game,128,96)
game:keyreleased("x")
game:submit(false,false)
T.check(game.route and game.route.run and req.buttons==2,"B+tap starts running")
game.native.inspect=function() return "" end
Walk.after(game,C)
game:submit(false,false)
f.path_length,f.next_dir=1,2
Walk.after(game,C)
game:submit(false,false)
T.eq(req.buttons,34,"first step holds B")
game:submit(false,false)
T.eq(req.buttons,34,"running continues after the button latch expires")
game:clearInput()

-- A dragon arrow needs a step in the indicated direction, including
-- when the avatar still has to turn. A conversation would use A here.
game.route={kind=2,map=f.map,zone=f.zone,planning=true,hop=true,use=true}
f.path_length,f.face,f.direction=0,2,1
Walk.after(game,C)
T.eq(Walk.input(game,req,C),32,"turn toward the dragon paw")
f.direction=2
T.eq(Walk.input(game,req,C),32,"step onto the arrow")
f.flags=field+C.BLACK_MOVING
T.eq(Walk.input(game,req,C),0,"release at the start of the jump")
T.check(not game.route,"no buffered movement after a hop")
f.flags=field

local exits=0
game.returnToLauncher=function() exits=exits+1 end
game.peer=console()
game:keypressed("f9")
game:keypressed("f9",true)
T.check(game.closeTime and not game.localAction,"F9 repeat ignored")
game.peer.frame.flags=C.BLACK_WRITING
game:keypressed("f9")
T.check(not game.localAction and not game.closeTime,"partner title write blocked close")
game:leave(true)
T.eq(exits,0,"partner write blocked exit")
game.peer.frame.flags=field
game:keypressed("f9")
game:keypressed("f9")
T.eq(game.localAction,"close","two F9 presses queue closure")
game.peer.frame.save_status=1
Local.apply(game)
T.check(game.peer and not game.localAction,"late partner write blocked closure")
game.peer=nil
game:keypressed("f10")
game:keypressed("f10",true)
T.check(game.exitTime and exits==0,"F10 repeat ignored")
game.native.busy=true
game:keypressed("f10")
T.eq(exits,0,"outstanding reply drained before exit")
f.flags=field+C.BLACK_WRITING
game:update(1/60)
T.check(exits==0 and not game.exitTime,"late write disarmed return")
f.flags=field
game:received()
game:keypressed("f10")
game:keypressed("f10")
T.eq(exits,1,"two distinct presses leave after save completed")
T.finish()
