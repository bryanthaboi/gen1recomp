-- Unova sessions own their player table. Only an adopted adventure has
-- storage or a world, never the temporary title preview.
local DSHost = require("src.mods.DSHost")
local DSMapScripts = require("src.mods.DSMapScripts")
local Runtime = require("src.mods.Runtime")
local SaveData = require("src.core.SaveData")
local Serializer = require("src.core.SaveSerializer")
local Persistence = require("src.core.game5.Persistence")
local copy = require("src.mods.Merge").deepCopy
local Events = require("src.core.game5.BattleEvents")
local Rails = require("src.core.game5.field.Rails")
local Lifecycle = {}

function Lifecycle.adventure(game)
  local token=game.adopted
  if token and not game.done and token.player==game.player and token.loader==DSHost.active(game) then
    return game.player
  end
end

local function view(p)
  return {version=p.version,modData=p.modData,meta=copy(p.meta)}
end

-- Migrations receive only the mod portion. Discard a failed migration as
-- a unit, including its version change, so the next load can retry it.
local function migrate(p,loader,mods)
  local draft=copy(view(p))
  draft.meta.format=require("src.core.Version").saveFormat
  local meta=Serializer.encode(draft.meta)
  SaveData.runMigrations(draft,loader.migrations,mods,true)
  assert(draft.version==p.version and Serializer.encode(draft.meta)==meta)
  for id,bucket in pairs(draft.modData) do
    assert(type(id)=="string" and type(bucket)=="table")
  end
  Serializer.encode(draft.modData)
  return draft.modData
end

local function identity(p) return p end

local function edit(game,loader,fresh)
  local p=game.player
  local draft=copy(p)
  local meta=Serializer.encode(p.meta)
  if fresh then draft=Runtime.call("save.new_game",identity,draft)
  else Runtime.emit("save.loading",{raw=draft}) end
  if game.player~=p or loader~=DSHost.active(game) then return end
  local ok,why=pcall(function()
    assert(type(draft)=="table" and type(draft.modData)=="table","missing mod data")
    assert(Serializer.encode(draft.meta)==meta,"changed metadata")
    local valid,reason=require("src.core.game5.Profile").valid(draft,game.field,game.battle)
    assert(valid,reason or "invalid adventure")
    Serializer.encode(draft)
  end)
  if not ok then
    require("src.core.Logger").warn("Ignored Unova save edit: %s",why)
    return
  end
  if draft==p then return end
  for key in pairs(p) do p[key]=nil end
  for key,value in pairs(draft) do p[key]=value end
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
  game.field.extras,game.field.traits,game.field.strides=nil,nil,nil
  p.meta=p.meta or SaveData.buildMeta()
  local id=p.meta.playthroughId
  if fresh or type(id)~="string" or not id:match("^[%w_%-]+$") then
    p.meta.playthroughId=SaveData.newPlaythroughId()
  end
  local token={player=p,loader=loader}
  if type(p.modData)~="table" then p.modData={} end
  if not fresh and Runtime.wants("save.loading") then edit(game,loader,false) end
  if loader~=DSHost.active(game) or p~=game.player then return end
  if not fresh and next(loader.migrations) and next(p.modData) then
    local ok,buckets=pcall(migrate,p,loader,mods)
    if ok then p.modData=buckets
    else
      token.keepVersions=true
      require("src.core.Logger").warn("Ignored Unova mod migration: %s",buckets)
    end
  end
  if loader~=DSHost.active(game) or p~=game.player then return end
  for key,bucket in pairs(game.modDefaults) do
    if type(p.modData[key])~="table" then p.modData[key]=copy(bucket) end
  end
  if fresh and Runtime.wantsHook("save.new_game") then
    edit(game,loader,true)
    if loader~=DSHost.active(game) or p~=game.player then return end
  end
  game.adopted,loader.modSave=token,p.modData
  if fresh then
    Runtime.emit("save.created",{save=view(p)})
  elseif Runtime.wants("save.loaded") then
    local save=view(p)
    Runtime.emit("save.loaded",{save=save,meta=save.meta,modsDiff=SaveData.modsDiff(save,mods)})
  end
end

local function allow() return true end

local function write(game)
  if not game.mods then return Persistence.write(game) end
  local p=Lifecycle.adventure(game)
  local token=game.adopted
  if not p or token.writing or token.loader.modSave~=p.modData then return false,"invalid" end
  local previous=p.meta
  token.writing=true
  if Runtime.wantsHook("save.write") and Runtime.call("save.write",allow,game)==false
      or Lifecycle.adventure(game)~=p or game.adopted~=token then
    token.writing=nil
    return false,"cancelled"
  end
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

function Lifecycle.write(game)
  return require("src.core.game5.field.UnionRoom").atOrigin(game,function() return write(game) end)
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

function Lifecycle.mapId(game,map)
  local zone=game.field.zone and game.field:zone(map or game.player.map)
  return zone and mapId(zone.id)
end

function Lifecycle.mapNumber(game,id)
  local number=type(id)=="string" and tonumber(id:match("^ZONE_(%d+)$"))
  local map=number and game.field:mapName(number)
  return map and game.field:zone(map) and map or nil
end

function Lifecycle.saveView(game) return view(game.player) end

local function spot(game,p,x,y,rail)
  local at,line=Rails.spot(game.field,p,x,y,rail)
  return at or x,line or y
end

function Lifecycle.current(game)
  local p=Lifecycle.adventure(game)
  if not p then return nil,"no adventure is open" end
  local token=game.adopted
  if game.background~="field" or token.battle then return nil,"no overworld" end
  local zone=game.field:zone(p.map)
  if not zone then return nil,"no overworld" end
  local x,y=spot(game,p,p.x,p.y,p.rail)
  local badges=0
  for _,earned in pairs(p.badges) do if earned then badges=badges+1 end end
  return {mapId=mapId(zone.id),zone=zone.id,x=x,y=y,facing=p.dir,
    rail=p.rail and {line=p.rail,distance=p.x,lane=p.y} or nil,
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
    local registry=type(slots)=="table" and slots[p.version]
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
  DSMapScripts.entered(game,from)
  if token~=game.adopted or p~=Lifecycle.adventure(game) then return end
  if Runtime.wants("map.entered") then
    Runtime.emit("map.entered",{mapId=to,map={id=to,zone=zone.id},fromMapId=from,
      via=from and "zone" or "boot"})
    if token~=game.adopted or p~=Lifecycle.adventure(game) then return end
  end
  if game.field.actors then require("src.mods.DSWorld").spawned(game,game.field:actors(p)) end
end

function Lifecycle.warped(game,from)
  local p=Lifecycle.adventure(game)
  local token=game.adopted
  if not from or not p or not token.zone then return end
  local old,new=game.field:zone(from.map),game.field:zone(p.map)
  if not old or not new then return end
  local to=mapId(new.id)
  if Runtime.wants("player.warped") then
    local x,y=spot(game,p,p.x,p.y,p.rail)
    local fromX,fromY=spot(game,from,from.x,from.y,from.rail)
    Runtime.emit("player.warped",{fromMap=mapId(old.id),toMap=to,x=x,y=y,
      warp={x=fromX,y=fromY,destMap=to}})
  end
  if old.id~=new.id or not Runtime.wants("map.reloaded") then return end
  return function()
    if token==game.adopted and Lifecycle.adventure(game)==p and token.zone==new.id then
      Runtime.emit("map.reloaded",{mapId=to,reason="warp"})
    end
  end
end

local ground={floor=true,grass=true,wall=true}
function Lifecycle.interacted(game,kind,x,y,rail)
  local p=Lifecycle.adventure(game)
  if not p or not Runtime.wants("world.interacted") then return end
  local object=game.field.objectAt and game.field:objectAt(p,x,y,rail)
  if not object and (type(kind)~="string" or ground[kind]) then return end
  local target=object and {id=object.id,script=object.script,sprite=object.sprite,x=x,y=y,dir=object.dir}
  x,y=spot(game,p,x,y,rail)
  if target then target.x,target.y=x,y end
  Runtime.emit("world.interacted",{mapId=mapId(game.adopted.zone),x=x,y=y,
    kind=kind=="sign" and "sign" or "npc",target=target})
end

function Lifecycle.setFlag(game,id,on)
  local flags=game.player.flags
  local before=flags[id]==true
  flags[id]=on and true or nil
  require("src.mods.DSHooks").flagChanged(game.player,id,before,on)
end

function Lifecycle.stepped(game)
  local p=Lifecycle.adventure(game)
  if p and Runtime.wants("world.stepped") then
    local x,y=spot(game,p,p.x,p.y,p.rail)
    Runtime.emit("world.stepped",{mapId=mapId(game.adopted.zone),x=x,y=y,facing=p.dir})
  end
end

local formats={[0]="single","double","triple","rotation","multi"}
function Lifecycle.battleStarted(game)
  if not Lifecycle.adventure(game) then return end
  local token,b=game.adopted,game.battle
  if b.tape and b.tape.playing then return end
  token.battle=b
  Events.begin(b,token)
  if Runtime.wants("battle.started") then
    local format=formats[b.format or 0]
    Runtime.emit("battle.started",{battle=b,species=b.foe and b.foe.id,speciesId=b.foe and b.foe.id,
      level=b.foe and b.foe.level,trainerClass=b.opponent and b.opponent.class,kind=b.trainer and "trainer" or "wild",format=format,
      double=format=="double",trainerId=b.opponent and b.opponent.id})
  end
end

function Lifecycle.battleChanged(game)
  if not Lifecycle.adventure(game) then return end
  local token,b=game.adopted,game.battle
  if token.battle~=b then return end
  if b.result then
    Events.turnEnded(b)
    token.battle=nil
    Events.close(b)
    if b.result=="win" and b.trainer then DSMapScripts.won(game) end
    if Runtime.wants("battle.ended") then
      Runtime.emit("battle.ended",{battle=b,result=b.result=="caught" and "catch" or b.result,turn=b.turn})
    end
  end
end

return Lifecycle
