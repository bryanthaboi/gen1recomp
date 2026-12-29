local T=require("tests.harness").suite("HeartGold and SoulSilver title camera")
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
local function silver(frame,x,y,z)
  T.same({Flight.position(frame,"soulsilver")},{x,y,z},"SoulSilver camera on tick "..frame)
end
silver(330,420,87,331)
silver(331,415,92,326)
silver(393,105,162,291)
silver(602,395,432,191)
silver(811,105,162,291)
silver(1175,420,87,331)
silver(1176+301,415,92,326)
T.eq(Flight.overlay(100,nil,false,"soulsilver"),31,"the logo stays visible as Lugia swims")
local function dot(a,b) return a[1]*b[1]+a[2]*b[2]+a[3]*b[3] end
for i=0,2370 do
  local c=Flight.camera(i)
  local x,y,z=c.right,c.up,c.back
  assert(math.abs(dot(x,x)-1)+math.abs(dot(y,y)-1)+math.abs(dot(z,z)-1)<1e-8)
  assert(math.abs(dot(x,y))+math.abs(dot(y,z))+math.abs(dot(x,z))<1e-8)
end
local opacity,offset,prompt=Flight.overlay(0)
T.check(opacity==0 and offset==15 and not prompt,"clear screen before logo")
local function prompt(tick) return select(3,Flight.overlay(tick)) end
T.same({prompt(44),prompt(45),prompt(74),prompt(75),prompt(89),prompt(90)},{false,true,true,false,false,true},"prompt shows for 30 ticks of 45")
T.same({Flight.overlay(32)},{0,15,false},"logo waits for the flight")
T.same({Flight.overlay(48)},{16,7,true},"logo halfway up")
T.same({Flight.overlay(63)},{31,0,true},"logo finishes rising")
local level=require("src.core.game4.title.Opening").level
local function closing(idle,...)
  local list={}
  for _,elapsed in ipairs({...}) do
    local white,black=Flight.closing(elapsed,idle,level)
    list[#list+1]=white list[#list+1]=black
  end
  return list
end
T.same(closing(false,0,6,19,61,67),{0,0,1,0,0,0,0,0,0,1},"Start flashes white, then goes black")
T.same(closing(true,6,58,64),{0,0,0,0,0,1},"running out only goes black")
local night=Flight.viewport(Flight.camera(700))
T.same(night,{128,96,96/math.tan(0xB60*math.pi/32768)},"full projection for the galaxy")
T.check(Flight.overlay(632)==0 and Flight.overlay(825)==0 and Flight.overlay(925)==31,"logo clears the night pass")
T.eq(Flight.overlay(925,825),0,"Start freezes framing through the transition")
local game={time=0,audio={titleFade=function() end,play=function(self,id) self.last=id end}}
local title=setmetatable({mode="title",since=0},Title)
game.time=2372/30+1e-4
title:update(game,1/30)
T.check(title.exitAt and title.idleExit,"idle timeout does not start a new game")
game.time=game.time+74/30
title:update(game,1/30)
T.check(not title.opening,"black before the movie")
game.time=game.time+1/30
title:update(game,1/30)
T.check(title.opening and not title.exitAt and game.audio.last==1004,"idle restarts the movie")
local Opening=require("src.core.game4.title.Opening")
game.time=title.since+(Opening.skippable-1)/60
title:action(game,"z")
T.check(not title.skippedAt,"no skip before the GAME FREAK logo")
game.time=title.since+(Opening.duration-1)/60
title:update(game,1/60)
T.check(title.opening,"movie runs to its last field")
game.time=title.since+Opening.duration/60
title:update(game,1/60)
T.check(not title.opening and game.audio.last=="title","movie ends on title")
T.eq(Flight.overlay(700,700,true),31,"dual display keeps logo during night pass")
T.same(Flight.viewport(Flight.camera(330),true),{127.5,95.5,night[3]},"dual day flight uses full projection")
title:startOpening(game)
game.time=game.time+300/60
title:action(game,"z")
title:update(game,1/60)
T.check(title.skippedAt==300 and title.opening,"a skip turns white first")
game.time=game.time+Opening.white/60
title:update(game,1/60)
T.check(not title.opening and title.since==game.time,"and then opens the title")
T.finish()
