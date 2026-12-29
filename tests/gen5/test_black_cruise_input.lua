-- Prepared deck check using the actual scene and fixed input loop.
local rom=os.getenv("BLACK_ROM")
if not rom or rom=="" then return end
love=require("tests.love_stub")
love.audio=nil
local T=require("tests.harness").suite("Black cruise input")
local Game5=require("src.core.Game5")

local file=assert(io.open(rom,"rb"))
local bytes=assert(file:read("*a"))
file:close()
require("src.core.GameVersion").set("black")
assert(require("src.core.SaveData").persistenceFs()==love.filesystem)
local cart=require("src.import.gen5.Cart").open(bytes)
local g=Game5.new()
g:init(cart,{})
local p=g.player
p.map,p.x,p.y,p.stage,p.name="zone:52",5,4,5,"Test"
p.party[1]=g.battle:mon(495,36)
g:scene("field")
local Cruise=require("src.core.game5.field.Cruise")
local function frames(n) for _=1,n do g:step(1/60) end end
local function press(k) g:keypressed(k) g:keyreleased(k) end
for _,k in ipairs({"z","x","left"}) do
  local called=0
  g:event(function(host)
    local elapsed,status=Cruise.play(host,1,0)
    T.check(elapsed and elapsed>30 and status==0,"voluntary return")
    called=called+1
  end)
  local scene=assert(g.cruise)
  g:keypressed(k)
  frames(61)
  g:keypressed(k,true)
  press("escape")
  press("tab")
  frames(1)
  T.check(called==0 and scene.exit==nil and g.mode=="cruise","early/held/repeat/Start/Select locked")
  g:keyreleased(k)
  press(k)
  frames(1)
  T.check(called==1 and not g.cruise,"closed on first tick")
  frames(1)
  T.check(called==1 and not g.cruise and g.mode=="field","return once and restore")
end
g:event(function(host) Cruise.play(host,2,0) end)
frames(66)
press("right")
frames(2)
T.check(g.cruise and not g.cruise.exit,"departure locked")
local scene=g.cruise
g:reset()
T.check(not g.cruise and not scene.objects,"abort cleanup")
T.finish()
