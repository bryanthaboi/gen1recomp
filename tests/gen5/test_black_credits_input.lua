-- Prepared host input and cleanup checks, independent of the story save.
local rom=os.getenv("BLACK_ROM")
if not rom or rom=="" then return end
love=require("tests.love_stub")
love.audio=nil
local T=require("tests.harness").suite("Black credits input")
local Game5=require("src.core.Game5")
local Credits=require("src.core.game5.Credits")
local file=assert(io.open(rom,"rb"))
local cart=require("src.import.gen5.Cart").open(file:read("*a"))
file:close()
require("src.core.GameVersion").set("black")
assert(require("src.core.SaveData").persistenceFs()==love.filesystem)
local g=Game5.new()
g:init(cart,{})
g:scene("field")
local resources=assert(Credits.load(cart))
local function tick(n)
  for _=1,n do g:step(1/60) end
end
local function key(k)
  g:keypressed(k)
  g:keyreleased(k)
end
local function start(part,data)
  local result={count=0}
  g:event(function(host)
    result.ok,result.err=host:playCredits(part,data)
    result.count=result.count+1
    result.mode=host.mode
  end)
  return result,g.credits
end
local missing=start("end",nil)
T.check(not missing.ok and missing.err==Credits.missing and not g.credits,"missing preflight")
for _,k in ipairs({"z","x","escape"}) do
  local result,s=start("end",resources)
  T.check(not g:quickSaveAllowed() and g:logicSpeed()==1,"playback lock")
  local dual=g.dualScreen
  g:keypressed(k)
  key("f1")
  key("f2")
  key("f6")
  g:pointer(10,10)
  tick(16)
  T.check(s.phase=="wait" and s.tick==0 and not s.dismiss,"early edge ignored")
  g:keypressed(k,true)
  key("up")
  tick(2)
  T.check(s.phase=="wait" and s.tick==2,"no repeats or held input")
  T.check(g.dualScreen==dual and not g.pendingTap and not g.motion,"no control leakage")
  g:keyreleased(k)
  key(k)
  tick(16)
  T.check(s.phase=="fadeOut" and s.light==1 and result.count==0,"wait for fade")
  tick(2)
  T.check(result.ok and result.count==1 and result.mode=="field","single resume for "..k)
  T.check(s.released and not g.credits and not g.creditsView and g:quickSaveAllowed(),"controls restored")
end
for _,part in ipairs({"credits","demo"}) do
  local result,s=start(part,resources)
  key("escape")
  tick(1)
  T.check(g.credits==s and not s.dismiss and result.count==0,"cannot skip "..part)
  s.error="deferred draw failure"
  require("src.core.game5.Scenes").update(g,0,true)
  T.eq(result.count,0,"only the clock may resume")
  tick(2)
  T.check(not result.ok and result.err==s.error and result.count==1 and s.released,"failure cleanup")
end
T.check(not love.filesystem.getInfo("saves/black/slot1.lua"),"no save during playback")
local interrupted,state=start("end",resources)
g:reset()
T.check(state.released and not g.credits and interrupted.count==0,"reset abandons playback")
T.finish()
