-- Steps onto higher ground, timed on the cartridge in zone 96.
local path=os.getenv("BLACK_ROM")
if not path then print("Black uphill steps skipped (set BLACK_ROM)") return end
love=require("tests.love_stub")
love.audio=nil
local T=require("tests.harness").suite("Black uphill steps")
require("src.core.GameVersion").set("black")
local f=assert(io.open(path,"rb"))
local cart=require("src.import.gen5.Cart").open(f:read("*a"))
f:close()
local Input=require("src.core.Input")
local g=require("src.core.Game5").new()
g:init(cart,{blackMusicVol=0,blackSfxVol=0})
g.player.stage,g.player.starter,g.player.season=5,495,4
local held=Input.isDown
local running
Input.isDown=function(self,key) return key=="b" and running or false end
local function frames(from,dir,steps)
  g:place({map="zone:96",x=180,y=from,dir=dir})
  local out={}
  for _=1,steps do
    g:walk(dir)
    out[#out+1]=g.motion and math.floor(g.motion.duration*60+0.5) or 0
    while g.motion do g:step(1/60) end
  end
  return table.concat(out," ")
end
T.eq(frames(405,"up",5),"16 24 24 24 16","walking up")
T.eq(frames(400,"down",5),"16 16 16 16 16","walking down")
running=true
T.eq(frames(405,"up",5),"8 12 12 12 8","running up")
running=false
g.player.cycling=true
T.eq(frames(405,"up",5),"4 8 8 8 4","cycling up")
T.eq(frames(400,"down",5),"4 4 4 4 4","cycling down")
Input.isDown=held
T.finish()
