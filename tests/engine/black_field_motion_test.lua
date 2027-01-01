-- Black and White: stairs, scenes and buttons (issue 3283).
love=require("tests.love_stub")
local T=require("tests.harness").suite("Black field motion")
local Input=require("src.core.Input")
local Game=require("src.core.Game5")
local Forest=require("src.core.game5.field.Forest")
local Elevation=require("src.core.game5.field.Elevation")
local function noop() end
local game=Game.new()
game.mode,game.menu,game.audio="field",require("src.core.game5.Menu").new({}),{advance=noop,effect=noop,pause=noop}
game.player={stage=0,x=8,y=30,map="room",dir="up",playtime=0}
game.field={
  camera=function(_,_,x,y) return x,y,1,1,0,0 end,
  actors=function() return {} end,
  tile=function() return "floor" end,
}
Input:init(true)

-- Eight units to a tile, as on the stairs of Accumula Town.
local height=Elevation.height
Elevation.height=function(_,_,_,y) return (30-y)*8 end
game:walk("up")
T.eq(game.player.y,29,"one step up")
T.eq(Forest.cameraHeight(game.field,game.player,game.motion),0,"the camera starts where the player stood")
game.motion.elapsed=game.motion.duration/2
T.eq(Forest.cameraHeight(game.field,game.player,game.motion),4,"climbs with the step")
game.motion.elapsed=game.motion.duration
T.eq(Forest.cameraHeight(game.field,game.player,game.motion),8,"and ends on the tile")
Elevation.height=height
game.motion=nil

-- A scripted walk of two seconds plays in full, whatever is pressed.
local played,done=0,false
function game.field:pose() return {time=played} end
function game.field:animate(_,_,dt) played=played+dt return played>=2 end
game.resume=function() done=true end
game.mode,game.walkScene="walkscene",{commands={}}
for _,key in ipairs({"a","b","start"}) do game:press(key) end
T.check(played==0 and not done,"no button shortens a scripted walk")
for _,mode in ipairs({"wipe","fade"}) do
  game.mode,game.since,game.duration=mode,game.time,1
  game:press("a")
  T.check(not done,"no button shortens a "..mode)
end
game.mode,game.duration="letter",nil
game:press("a")
T.check(done,"a letter still waits for a button")
T.finish()
