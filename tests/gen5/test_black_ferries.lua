-- Use each edition's ROM for the two Castelia ferries. The real game
-- handles input, walking, camera playback and both landing scripts.
local version=...=="white" and "white" or "black"
local path=os.getenv(version:upper().."_ROM")
if not path or path=="" then print("SKIP "..version.." ferries (no ROM)") return end
love=require("tests.love_stub")
love.audio=nil
local T=require("tests.harness").suite(version.." ferries")
require("src.core.GameVersion").set(version)
local file=assert(io.open(path,"rb"))
local cart=require("src.import.gen5.Cart").open(file:read("*a"),version)
file:close()
local Game5=require("src.core.Game5")
local Script=require("src.core.game5.script.Script")
local Inventory=require("src.core.game5.Inventory")
local Harbor=require("src.core.game5.field.Harbor")
local Records=require("src.core.game5.script.Records")
local Tower=require("src.core.game5.script.UnityTower")
local Giveaways=require("src.core.game5.script.Giveaways")
local Clock=require("src.core.game5.Clock")
local Profile=require("src.core.game5.Profile")

local function key(g,k)
  g:keypressed(k)
  g:keyreleased(k)
  g:update(1/60)
end

local function finish(g,allowError)
  local scene
  for i=1,3000 do
    if not allowError then assert(not g.scriptError,g.scriptError) end
    if not g.script then return scene end
    if g.cruise and not scene then
      scene={frames=g.cruise.frames,models=#g.cruise.objects,fade=g.cruise.fade}
    end
    if i%12==0 then key(g,"z") else g:update(1/60) end
  end
  error("ferry script did not finish in "..g.mode)
end

local function start(zone,x,y,rail)
  local g=Game5.new(version)
  g:init(cart,{blackMusicVol=0,blackSfxVol=0})
  local effect,stop=g.audio.effect,g.audio.stopEffect
  g.cues={}
  function g.audio:effect(id,...)
    if g.cruise then g.cues[#g.cues+1]=id end
    return effect(self,id,...)
  end
  function g.audio:stopEffect(id)
    if g.cruise then g.cues[#g.cues+1]=-id end
    return stop(self,id)
  end
  local p=g.player
  p.name,p.stage,p.starter,p.trainerId="Port",6,495,77
  p.party={g.battle.data:mon(495,40)}
  g:place({map="zone:"..zone,x=x,y=y,dir="down",rail=rail})
  g:event(function() assert(Script.enter(g,g.field:zone(p.map),true)) end)
  finish(g)
  return g,p
end

local function board(g,dir,allowError)
  require("tests.support.black_turn")(g,dir)
  key(g,dir)
  for _=1,20 do g:update(1/60) end
  key(g,"z")
  return finish(g,allowError)
end

local function corruptCamera(g,id,dir)
  local p=g.player
  local map,x,y,rail=p.map,p.x,p.y,p.rail
  g.cart=setmetatable({member=function(_,path,member)
    if path=="a/1/6/0" and member==id then return "truncated" end
    return cart:member(path,member)
  end},{__index=cart})
  board(g,dir,true)
  T.check(g.scriptError and g.scriptError:find("cruise data",1,true),"reports a damaged camera")
  T.check(p.map==map and p.x==x and p.y==y and p.rail==rail,"failed scene leaves the player at the pier")
  T.check(not g.cruise and not g.blackHold and not g.script and #g.cues==0,"no lingering scene or sound")
  g.cart,g.scriptError=cart,nil
end

local date=Clock.date
for _,hour in ipairs({10,22}) do
  Clock.date=function() return {month=1,hour=hour} end
  local g,p=start(36,0,3,0)
  Inventory.add(p,574,1)
  T.check(not board(g,"left") and p.map=="zone:36","a pass alone does not grant event access")
  Giveaways.admit(p,"liberty")
  corruptCamera(g,248,"left")
  T.check(not p.vars[0x4091] and not p.flags[0x151],"failed departure rolls back the visit")
  T.same(board(g,"left"),{frames=241,models=3,fade={210,30}},"Liberty Garden departure")
  T.same(g.cues,{2007,2008,-2007},"Liberty Garden engine and horn")
  T.check(p.map=="zone:235" and p.x==296 and p.y==748 and not p.rail,"Liberty Garden landing")
  T.check(Harbor.uses(p),"the ship is moored")
  p.vars[0x4091]=5
  g:event(function() assert(Script.enter(g,g.field:zone(p.map),true)) end)
  finish(g)
  T.check(not Harbor.uses(p),"the ship is gone after Victini")
  board(g,"left")
  local sailor=g.field:zone("zone:36").actors[2]
  T.check(p.map=="zone:36" and p.rail==sailor.rail and p.x==3 and p.y==sailor.y,"return to the rail pier")
  T.check(Profile.valid(p,g.field,g.battle),"the return position can be saved")
  g:reset()

  g,p=start(37,12,11)
  p.geonet={country=1,region=0}
  local guest={name="Guest",gender="girl",trainerId=33,geonet={country=2,region=0}}
  Tower.meet(p,guest)
  T.check(not board(g,"up") and p.map=="zone:37","a meeting without a trade does not open Unity Tower")
  Records.traded(p,guest.name,495,501)
  Tower.meet(p,guest)
  corruptCamera(g,104,"up")
  T.same(board(g,"up"),{frames=151,models=4,fade={130,20}},"Unity Tower departure")
  T.same(g.cues,{2007,2008,-2007},"Unity Tower engine and horn")
  T.check(p.map=="zone:147" and p.x==404 and p.y==762 and p.dir=="left" and not p.rail,"Unity Tower landing")
  T.check(Profile.valid(p,g.field,g.battle),"the island position can be saved")
  require("tests.support.black_turn")(g,"up")
  key(g,"up")
  for _=1,20 do g:update(1/60) end
  board(g,"right")
  T.check(p.map=="zone:37" and p.x==13 and p.y==11 and not p.rail,"return to Castelia City")
  T.check(Profile.valid(p,g.field,g.battle),"the pier position can be saved")
  T.check(not g.cruise and not g.blackHold and not g.script,"the player has control")
  g:reset()
end
Clock.date=date
T.finish()
