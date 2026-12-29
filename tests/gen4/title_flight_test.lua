local T=require("tests.harness").suite("HeartGold title camera")
require("src.core.Input"):init(true)
local Flight=require("src.core.game4.title.Flight")
local Title=require("src.core.game4.Title")
local function position(frame,x,y,z)
  T.same({Flight.position(frame)},{x,y,z},"camera on tick "..frame)
end
position(0,625,152,256)
position(330,625,152,256)
position(331,620,157,261)
position(339,580,177,301)
position(419,180,177,301)
position(570,180,177,301)
position(571,185,172,296)
position(664,335,-293,296)
position(909,180,177,301)
position(1299,625,152,256)
position(1300+301,620,157,261)
local function dot(a,b) return a[1]*b[1]+a[2]*b[2]+a[3]*b[3] end
for i=0,2370 do
  local c=Flight.camera(i)
  local x,y,z=c.right,c.up,c.back
  assert(math.abs(dot(x,x)-1)+math.abs(dot(y,y)-1)+math.abs(dot(z,z)-1)<1e-8)
  assert(math.abs(dot(x,y))+math.abs(dot(y,z))+math.abs(dot(x,z))<1e-8)
end
local opacity,offset,prompt=Flight.overlay(0)
T.check(opacity==0 and offset==15 and not prompt,"clear screen before logo")
T.check(select(3,Flight.overlay(46)) and not select(3,Flight.overlay(76)),"30 tick start prompt")
T.check(not select(3,Flight.overlay(90)) and select(3,Flight.overlay(91)),"15 tick blink")
opacity,offset=Flight.overlay(64)
T.check(opacity==1 and offset==0,"logo finishes rising")
local night=Flight.viewport(Flight.camera(700))
T.same(night,{128,96,96/math.tan(0xB60*math.pi/32768)},"full projection for the galaxy")
T.check(Flight.overlay(632)==0 and Flight.overlay(825)==0 and Flight.overlay(925)==1,"logo clears the night pass")
T.eq(Flight.overlay(925,825),0,"Start freezes framing through the transition")
local game={time=0,audio={titleFade=function() end,play=function(self,id) self.last=id end}}
local title=setmetatable({mode="title",since=0},Title)
game.time=2371/30
title:update(game,1/30)
T.check(title.exitAt and title.idleExit,"idle timeout does not start a new game")
game.time=game.time+66/30
title:update(game,1/30)
T.check(title.opening and not title.exitAt and game.audio.last==1004,"idle restarts the movie")
game.time=game.time+title.opening.duration/30
title:update(game,1/30)
T.check(not title.opening and game.audio.last=="title","movie ends on title")
T.eq(Flight.overlay(700,700,true),1,"dual display keeps logo during night pass")
T.same(Flight.viewport(Flight.camera(330),true),night,"dual day flight uses full projection")
T.finish()
