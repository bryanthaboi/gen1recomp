-- Black sessions own their player table. Only an adopted adventure has
-- storage or a world, never the temporary title preview.
local DSHost = require("src.mods.DSHost")
local Runtime = require("src.mods.Runtime")
local SaveData = require("src.core.SaveData")
local Serializer = require("src.core.SaveSerializer")
local Persistence = require("src.core.game5.Persistence")
local copy = require("src.mods.Merge").deepCopy
local Lifecycle = {}

function Lifecycle.adventure(game)
  local token=game.adopted
  if token and not game.done and token.player==game.player and token.loader==DSHost.active(game) then
    return game.player
  end
end

local function view(p)
  return {version="black",modData=p.modData,meta=copy(p.meta)}
end

-- Migrations receive only the mod portion. Discard a failed migration as
-- a unit, including its version change, so the next load can retry it.
local function migrate(p,loader,mods)
  local draft=copy(view(p))
  draft.meta.format=require("src.core.Version").saveFormat
  local meta=Serializer.encode(draft.meta)
  SaveData.runMigrations(draft,loader.migrations,mods,true)
  assert(draft.version=="black" and Serializer.encode(draft.meta)==meta)
  for id,bucket in pairs(draft.modData) do
    assert(type(id)=="string" and type(bucket)=="table")
  end
  Serializer.encode(draft.modData)
  return draft.modData
end

function Lifecycle.close(game)
  local loader=game.mods
  if loader and loader.game==game then loader.modSave={} end
  game.adopted,game.modDefaults=nil,nil
  DSHost.close(game)
end

local function adopt(game,loader,fresh)
  local p,mods=game.player,game.modStatus.loaded
  game.modDefaults=game.modDefaults or copy(loader.modSave)
  p.meta=p.meta or SaveData.buildMeta()
  local id=p.meta.playthroughId
  if fresh or type(id)~="string" or not id:match("^[%w_%-]+$") then
    p.meta.playthroughId=SaveData.newPlaythroughId()
  end
  local token={player=p,loader=loader}
  if type(p.modData)~="table" then p.modData={} end
  if not fresh and next(loader.migrations) and next(p.modData) then
    local ok,buckets=pcall(migrate,p,loader,mods)
    if ok then p.modData=buckets
    else
      token.keepVersions=true
      require("src.core.Logger").warn("Ignored Black mod migration: %s",buckets)
    end
  end
  if loader~=DSHost.active(game) or p~=game.player then return end
  for key,bucket in pairs(game.modDefaults) do
    if type(p.modData[key])~="table" then p.modData[key]=copy(bucket) end
  end
  game.adopted,loader.modSave=token,p.modData
  if fresh then
    Runtime.emit("save.created",{save=view(p)})
  elseif Runtime.wants("save.loaded") then
    local save=view(p)
    Runtime.emit("save.loaded",{save=save,meta=save.meta,modsDiff=SaveData.modsDiff(save,mods)})
  end
end

function Lifecycle.write(game)
  if not game.mods then return Persistence.write(game) end
  local p=Lifecycle.adventure(game)
  local token=game.adopted
  if not p or token.writing or token.loader.modSave~=p.modData then return false,"invalid" end
  local previous=p.meta
  token.writing=true
  p.meta=SaveData.buildMeta(not token.keepVersions and game.modStatus.loaded or nil,previous)
  if Runtime.wants("save.writing") then
    local save=view(p)
    Runtime.emit("save.writing",{save=save,meta=save.meta})
  end
  local ok,reason=false,"invalid"
  if Lifecycle.adventure(game)==p and game.adopted==token and p.modData==token.loader.modSave then
    ok,reason=Persistence.write(game)
  end
  token.writing=nil
  if not ok then p.meta=previous end
  return ok,reason
end

-- Ending state 11 follows member 866 entry 2. That script has already
-- awarded the unlocks, healed the party and placed the player at home.
-- Retry only the write. The caller still owns the later script commands.
function Lifecycle.firstClear(game)
  local p=game.player
  if type(p)~="table" or p.postgame~=false or p.credits~=0 or p.stage==0
      or type(p.flags)~="table" or p.flags[0x960]~=true or p.map~="bedroom"
      or p.x~=5 or p.y~=6 or p.dir~="down" then return false,"invalid" end
  p.postgame,p.credits=true,1
  local saved,reason=Lifecycle.write(game)
  if not saved then p.postgame,p.credits=false,0 end
  return saved,reason
end

local function mapId(id)
  if id then return "ZONE_"..id end
end

function Lifecycle.current(game)
  local p=Lifecycle.adventure(game)
  if not p then return nil,"no adventure is open" end
  local token=game.adopted
  if game.background~="field" or token.battle then return nil,"no overworld" end
  local zone=game.field:zone(p.map)
  if not zone then return nil,"no overworld" end
  local badges=0
  for _,earned in pairs(p.badges) do if earned then badges=badges+1 end end
  return {mapId=mapId(zone.id),zone=zone.id,x=p.x,y=p.y,facing=p.dir,
    block={kind="tile",tileSize=16,cellSize=16,coordinateBase=0},
    partyCount=#p.party,badges=badges,money=p.money,slot=token.slot,player=1}
end

-- Menus, scripts and battles can each return to the same field.
function Lifecycle.enter(game,fresh)
  local loader=DSHost.active(game)
  if not loader then return end
  if not Lifecycle.adventure(game) then adopt(game,loader,fresh) end
  local p=Lifecycle.adventure(game)
  if not p then return end
  local token=game.adopted
  if not token.slot then
    -- Looking up a slot through activeSlot can move a legacy save.
    local slots=SaveData.loadOptions().saveSlots
    local registry=type(slots)=="table" and slots.black
    local slot=type(registry)=="table" and registry.active
    token.slot=tonumber(tostring(slot):match("^slot(%d+)$")) or 1
  end
  local zone=game.field:zone(p.map)
  if not zone or token.zone==zone.id then return end
  local from,to=mapId(token.zone),mapId(zone.id)
  token.zone=zone.id
  if from and Runtime.wants("map.exited") then
    Runtime.emit("map.exited",{mapId=from,toMapId=to})
    if token~=game.adopted or p~=Lifecycle.adventure(game) then return end
  end
  if Runtime.wants("map.entered") then
    Runtime.emit("map.entered",{mapId=to,map={id=to,zone=zone.id},fromMapId=from,
      via=from and "zone" or "boot"})
  end
end

function Lifecycle.stepped(game)
  local p=Lifecycle.adventure(game)
  if p and Runtime.wants("world.stepped") then
    Runtime.emit("world.stepped",{mapId=mapId(game.adopted.zone),x=p.x,y=p.y,facing=p.dir})
  end
end

local formats={[0]="single","double","triple","rotation","multi"}
function Lifecycle.battleStarted(game)
  if not Lifecycle.adventure(game) then return end
  local token,b=game.adopted,game.battle
  token.battle,token.turn=b,nil
  if Runtime.wants("battle.started") then
    local format=formats[b.format or 0]
    Runtime.emit("battle.started",{kind=b.trainer and "trainer" or "wild",format=format,
      double=format=="double",trainerId=b.opponent and b.opponent.id})
  end
end

function Lifecycle.battleChanged(game)
  if not Lifecycle.adventure(game) then return end
  local token,b=game.adopted,game.battle
  if token.battle~=b then return end
  if b.result then
    token.battle=nil
    if Runtime.wants("battle.ended") then
      Runtime.emit("battle.ended",{result=b.result=="caught" and "catch" or b.result,turn=b.turn})
    end
  elseif b.mode=="commands" and b.turn~=token.turn then
    token.turn=b.turn
    if Runtime.wants("battle.turn_started") then
      Runtime.emit("battle.turn_started",{turn=b.turn,weather=type(b.weather)=="number" and b.weather or 0})
    end
  end
end

return Lifecycle
