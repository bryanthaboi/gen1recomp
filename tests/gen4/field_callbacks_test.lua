-- Real US map data, field actions and local buses. No mod is loaded.
local T=require("tests.harness").suite("HeartGold field callbacks")
local rom=os.getenv("HEARTGOLD_ROM")
if not rom then T.finish();return end
local file=assert(io.open(rom,"rb"))
local cart=require("src.import.gen4.Cart").open(file:read("*a"))
file:close()
local Run=require("tests.gen4.support.field_run")
local goldenrod=require("tests.gen4.support.goldenrod_save")
local Runtime=require("src.mods.Runtime")
local Loader=require("src.mods.Loader")
local oldEvents,oldHooks,oldErrors=Runtime.events,Runtime.hooks,Runtime.errors
local bus=Loader.new({fs={},generation=4,version="heartgold"})
Runtime.install(bus.events,bus.hooks,bus.errors)

local center,city="GOLDENROD_POKECENTER_1F","GOLDENROD"
local trace={}
local function record(...) trace[#trace+1]={...} end
local function expect(list,label)
  T.same(trace,list,label)
  trace={}
end
bus.events:on("world.stepped",function(e)
  record("step",e.mapId,e.x,e.y,e.tile,e.facing)
end)
bus.events:on("world.interacted",function(e)
  local t=type(e.target)=="table" and e.target or {}
  record("talk",e.mapId,e.x,e.y,e.kind,t.id,t.script,t.x,t.y)
  t.x=0 -- A listener must not move the nurse.
end)
bus.events:on("player.warped",function(e)
  record("warp",e.fromMap,e.toMap,e.x,e.y,e.warp.x,e.warp.y,e.warp.destMap)
end)
bus.events:on("map.reloaded",function(e) record("reload",e.mapId,e.reason) end)
bus.events:on("map.exited",function(e) record("exit",e.mapId,e.toMapId) end)
bus.events:on("map.entered",function(e)
  record("enter",e.mapId,e.map.id,e.via,e.fromMapId)
  e.map.id=false -- The next visit still needs the original header.
end)

local function visit(loader)
  math.randomseed(2638)
  require("src.core.game4.Rng").seed(2638)
  local r=Run.new(cart,goldenrod(0,155))
  local g=r.game
  g.mods=loader
  if loader then loader.game=g end
  local function want(list,label) expect(loader==bus and list or {},label) end
  -- Looking up a path and bumping into the counter never commit a step.
  T.check(r.w:step(185,8,13,"down",155),"the route preview found a step")
  g:action("up")
  g:action("up")
  T.check(not g.motion and r:at(185,8,13),"blocked by the counter")
  expect({},"no movement or talk from collision or preview")
  g:action("z")
  T.check(g.dialog and r.ev.id==1,"the nurse answered across the counter")
  want({{"talk",center,8,11,"npc",0,1,8,11}},"one interaction at the resolved actor")
  T.eq(r.w:object(185,0).x,8,"interaction leaves the real actor in place")
  r:drain()
  g:action("down")
  T.check(not g.motion and r.p.dir=="down" and r:at(185,8,13),"first press from standstill turns down")
  expect({},"turning in place emits no step")
  g:action("down")
  g:updateMotion(0.01)
  T.check(g.motion and r:at(185,8,13),"the first step is still in flight")
  expect({},"no replay on dialogue completion or animation")
  g:updateMotion(1)
  r:drain()
  want({{"step",center,8,14,0,"down"}},"one committed step")
  g:action("z")
  expect({},"nothing to interact with on the empty floor")
  for y=15,19 do
    r:press("down")
    want({{"step",center,8,y,y==19 and 101 or 0,"down"}},"walk onto the exit mat "..y)
  end
  r:press("down")
  T.check(r:at(76,352,369),"crossed the threshold")
  want({{"warp",center,city,352,369,8,19,city},{"exit",center,city},
    {"enter",city,city,"warp",center}},"door exit with no phantom step")
  r:press("up")
  T.check(r:at(185,8,19),"entered the same door from outside")
  want({{"warp",city,center,8,19,352,368,center},{"exit",city,center},
    {"enter",center,center,"warp",city}},"reverse doorway in order")
  T.eq(require("src.core.game4.Maps")[185].id,185,"entry keeps the native header")
  -- Exercise the native recovery after a loss without a battle simulation.
  g:whiteOut()
  r:drain()
  T.check(r:at(185,8,13),"returned to the nurse on the same map")
  want({{"warp",center,center,8,13,nil,nil,center},{"reload",center,"respawn"}},
    "respawn reloads a map once without exiting it")
  return r:save(),{math.random(),math.random(),math.random()}
end

-- Listeners left over from a different host must remain silent.
local plain,rolls=visit(nil)
local observed,after=visit(bus)
T.check(plain==observed,"observing the visit preserves encoded save bytes")
T.same(after,rolls,"observing the visit leaves the next random rolls unchanged")

local r=Run.new(cart,require("tests.gen4.support.route33_save")(0,155))
r.game.mods=bus
bus.game=r.game
r:press("left")
T.check(r:at(74,447,470),"crossed Route 33 into Azalea")
expect({{"exit","ROUTE_33","AZALEA"},{"enter","AZALEA","AZALEA","connection","ROUTE_33"},
  {"step","AZALEA",447,470,0,"left"}},"a walking connection enters before its step, without a warp")
-- Continue restores the map before save.loaded. No stale listener may see
-- the next step once the game no longer owns these buses.
r.p.meta={playthroughId="fixture"}
r.p.modData={}
bus.events:on("save.loading",function() record("loading") end)
bus.events:on("save.loaded",function() record("loaded") end)
require("src.core.game4.State").close(r.game)
T.check(r:continue(),"Continue preserves the saved actors")
expect({{"loading"},{"enter","AZALEA","AZALEA","boot"},{"loaded"}},"entry belongs to the new adoption")
r.ev:resume()
expect({},"resuming field scripts after battle does not re-enter the map")
r.game.mods=Loader.new({fs={},generation=4,version="heartgold"})
T.check(r:press("right"),"walked back over the connection")
expect({},"mismatched buses receive neither steps nor map events")
Runtime.install(oldEvents,oldHooks,oldErrors)
T.finish()
