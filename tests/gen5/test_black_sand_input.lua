-- Prepared host regression. A tap and the B press that modifies it can
-- both arrive before the first fixed tick. Check the motion at launch.
local rom=os.getenv("BLACK_ROM")
if not rom or rom=="" then return end
love=require("tests.love_stub")
love.audio=nil
local T=require("tests.harness").suite("Black castle input")
local Game5=require("src.core.Game5")
local Route=require("src.core.game5.field.Route")
local file=assert(io.open(rom,"rb"))
local bytes=assert(file:read("*a"))
file:close()
require("src.core.GameVersion").set("black")
assert(require("src.core.SaveData").persistenceFs()==love.filesystem)
local cart=require("src.import.gen5.Cart").open(bytes)
for _,run in ipairs({true,false}) do
  for _,tap in ipairs({true,false}) do
    local g=Game5.new()
    g:init(cart,{})
    local p=g.player
    p.map,p.x,p.y,p.dir,p.stage="zone:160",16,12,"down",5
    p.name,p.season,p.starter="Test",1,495
    p.party[1]=g.battle:mon(495,36)
    g:scene("field")
    if run then g:keypressed("x") end
    if tap then
      local x,y=Route.project(g,16,14,0)
      local l,t,s=require("src.core.game4.Preferences").viewport(g.dualScreen)
      g:pointer(l+x*s*2,t+y*s*2)
      T.check(g.route and g.route.running==run,"B state latched on tap")
      g:keyreleased("x")
    else
      g:step(1/60)
      g:keypressed("down")
    end
    g:step(1/60)
    g:keyreleased("down")
    g:keyreleased("x")
    local m=assert(g.motion)
    T.check(m.from.x==16 and m.from.y==12 and m.from.dir=="down","step origin and heading")
    T.eq(m.from.running,run,"run state survives input release")
    T.eq(m.duration,run and 8/60 or 16/60,"consistent step duration")
    T.check(not g:quickSaveAllowed(),"in-flight save lock")
    g:reset()
  end
end
T.finish()
