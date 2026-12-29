-- Observe complete replies from the active console. The worker reuses its
-- BlackFrame buffer, so keep only scalar values between replies.
local bit=require("bit")
local C
local DSHost=require("src.mods.DSHost")
local Runtime=require("src.mods.Runtime")
local Lifecycle={}
local facing={[0]="up","down","left","right"}
local positions=setmetatable({},{__mode="k"})
local formats={[0]="single","double","triple","rotation","multi"}
local outcomes={[0]="win","lose","run","catch","draw"}

local function mapId(zone)
  if zone then return "ZONE_"..zone end
end

function Lifecycle.adventure(game)
  if not game.native then return require("src.core.game5.LuaLifecycle").adventure(game) end
  C=C or require("src.core.game5.native.Client").bind()
  local f=game.native.frame
  if f and not (game.done or game.problem or game.loading) and bit.band(f.flags,C.BLACK_IN_GAME)~=0 then
    return f
  end
end

local function inField(f)
  return bit.band(f.flags,C.BLACK_FIELD)~=0 and f.zone>=0
end

function Lifecycle.current(game)
  if not game.native then return require("src.core.game5.LuaLifecycle").current(game) end
  local f=Lifecycle.adventure(game)
  if not f then return nil,"no adventure is open" end
  if not inField(f) then return nil,"no overworld" end
  -- On curved paths x, y and elevation mean distance, lane and rail.
  return {mapId=mapId(f.zone),zone=f.zone,x=f.x,y=f.z,elevation=f.height,
    facing=facing[f.direction],curved=bit.band(f.map,0x40000000)~=0,
    block={kind="tile",tileSize=16,cellSize=16,coordinateBase=0},
    partyCount=f.party,badges=f.badges,money=f.money,slot=f.slot,player=game.player or 1}
end

local function enter(game,loader,previous,zone)
  local from,to=mapId(previous),mapId(zone)
  if from and Runtime.wants("map.exited") then
    Runtime.emit("map.exited",{mapId=from,toMapId=to})
    if DSHost.active(game)~=loader then return end
  end
  if Runtime.wants("map.entered") then
    Runtime.emit("map.entered",{mapId=to,map={id=to,zone=zone},fromMapId=from,
      via=from and "zone" or "boot"})
  end
end

-- The native event table distinguishes actual battle starts and outcomes
-- from a battle menu temporarily covering the field.
local function battle(game,loader,f)
  if bit.band(f.mod_events,C.BLACK_MOD_BATTLE)~=0 and Runtime.wants("battle.started") then
    Runtime.emit("battle.started",{kind=f.mod_wild~=0 and "wild" or "trainer",
      format=formats[f.mod_format],double=f.mod_format==1,trainerId=f.mod_opponent~=0 and f.mod_opponent or nil})
    if DSHost.active(game)~=loader then return end
  end
  if bit.band(f.mod_events,C.BLACK_MOD_TURN)~=0 and Runtime.wants("battle.turn_started") then
    Runtime.emit("battle.turn_started",{turn=f.mod_turn,weather=f.mod_weather})
    if DSHost.active(game)~=loader then return end
  end
  if bit.band(f.mod_events,C.BLACK_MOD_RESULT)~=0 and Runtime.wants("battle.ended") then
    Runtime.emit("battle.ended",{result=outcomes[f.mod_result],turn=f.mod_turn})
  end
end

function Lifecycle.received(game)
  if not game.native then return end
  local loader=DSHost.active(game)
  if not loader then return end
  local f=Lifecycle.adventure(game)
  require("src.core.game5.ModSave").received(game,loader,f)
  if not f then positions[game]=nil return end
  if DSHost.active(game)~=loader then return end
  battle(game,loader,f)
  if DSHost.active(game)~=loader then return end
  local last=positions[game]
  local player=game.player or 1
  if not last or last.slot~=f.slot or last.player~=player then
    last={slot=f.slot,player=player}
    positions[game]=last
  end
  -- Menus and battles can hide a field without leaving its zone.
  if not inField(f) then last.x=nil return end
  local zone=last.zone
  if zone~=f.zone or last.map~=f.map then last.x=nil end
  last.zone,last.map=f.zone,f.map
  -- A moving frame may already contain the destination. Wait for the
  -- landing, and only count adjacent tiles on the same grid.
  local x,y=last.x,last.y
  if bit.band(f.flags,C.BLACK_MOVING)==0 then last.x,last.y=f.x,f.z end
  if zone~=f.zone then return enter(game,loader,zone,f.zone) end
  if x and Runtime.wants("world.stepped") and math.abs(last.x-x)+math.abs(last.y-y)==1 then
    Runtime.emit("world.stepped",{mapId=mapId(zone),x=f.x,y=f.z,facing=facing[f.direction]})
  end
end

return Lifecycle
