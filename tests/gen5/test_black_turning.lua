local T=require("tests.harness")
love=require("tests.love_stub")
local Game5=require("src.core.Game5")

local walked
local g=setmetatable({player={dir="left"},time=2},{__index=Game5})
function g:walk(dir) walked=dir end
g:steer("up")
T.check(g.player.dir=="up" and not walked,"a tap turns on the spot")
g:steer("up")
T.eq(walked,"up","the way they face steps at once")
g.player.dir,g.strode,walked="up",g.time,nil
g:steer("left")
T.eq(walked,"left","no pause between steps")

local path=os.getenv("BLACK_ROM")
if not path then return T.finish("Black turning") end
love.audio=nil
require("src.core.GameVersion").set("black")
local f=assert(io.open(path,"rb"))
local cart=require("src.import.gen5.Cart").open(f:read("*a"))
f:close()
g=Game5.new()
g:init(cart,{blackMusicVol=0,blackSfxVol=0})
g.player.stage,g.player.starter,g.player.season=5,495,4
g:place({map="zone:202",x=59,y=14,dir="left"})
g:keypressed("right")
local waited=0
repeat g:step(1/60) waited=waited+1 until g.motion or waited==60
T.eq(g.player.dir,"right","turned")
T.eq(waited,9,"held, the step starts eight frames after the turn")
T.finish("Black turning")
