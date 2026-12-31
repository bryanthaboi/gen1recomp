-- Only the buses bound to this game may see its actions. Runtime can still
-- have listeners from another game while HeartGold has no mod loader.
local DSHooks=require("src.mods.DSHooks")
local DSMapScripts=require("src.mods.DSMapScripts")
local Runtime = require("src.mods.Runtime")
local Ids = require("src.mods.gen4.Ids")
local SaveData = require("src.core.SaveData")
local SaveSerializer = require("src.core.SaveSerializer")
local State = require("src.core.game4.State")
local SaveCheck = require("src.core.game4.SaveCheck")
local Pokerus = require("src.core.game4.field.Pokerus")
local Logger = require("src.core.Logger")
local Lifecycle = {}

local active=require("src.mods.DSHost").active

local function current(game,loader,token)
  return token and token==game.adopted and token.player==game.player and loader==active(game)
end

function Lifecycle.mapId(game,map) return Ids.map(map or game.player.map) end
function Lifecycle.mapNumber(_,id) return Ids.mapNumber(id) end
function Lifecycle.saveView(game) return game.player end

-- Map entry can run scripts. Consume the continuation before handing control
-- to listeners, and never deliver an old result to a later Continue.
function Lifecycle.once(game,callback)
  local loader,token=active(game),game.adopted
  return function(...)
    local run=callback
    callback=nil
    if not run or not loader or not current(game,loader,token) then return false end
    return run(...)
  end
end

-- Only committed field actions use these sites. A tile's public y is its
-- matrix z, never the player's height over a bridge.
function Lifecycle.stepped(game)
  local loader=active(game)
  if not loader or not Runtime.wants("world.stepped") or not current(game,loader,game.adopted) then return end
  local p=game.player
  local tile=game.world:tile(p.map,p.x,p.z)
  Runtime.emit("world.stepped",{mapId=Ids.map(p.map),x=p.x,y=p.z,tile=tile and tile%256,facing=p.dir})
end

-- A script may move its actor or even warp before yielding. Remember the
-- resolved tile (including the far side of a counter) before starting it.
function Lifecycle.interaction(game,kind,x,z,target)
  if not active(game) or not Runtime.wants("world.interacted") then return end
  local mapId=Ids.map(game.player.map)
  if type(target)=="table" then
    target={id=target.id,script=target.script,sprite=target.sprite,x=x,y=z,dir=target.dir}
  end
  return Lifecycle.once(game,function()
    Runtime.emit("world.interacted",{mapId=mapId,x=x,y=z,kind=kind,target=target})
  end)
end

-- The destination is committed, but the old map's actors are still present.
-- Announce the new map only after its entry scripts and actor restoration.
function Lifecycle.transition(game,previous,via,warp)
  local loader,token=active(game),game.adopted
  if not loader or not current(game,loader,token) then return end
  local p=game.player
  if via=="boot" then previous=nil end
  local map=p.map
  -- Same-map script warps and respawns restart the map. A plain repeat of
  -- place() or a resumed scene is not a map change.
  if previous==map and not (via=="respawn" or warp or game.events.thread) then return end
  local from,to=Ids.map(previous),Ids.map(map)
  via=via or (from and "warp" or "boot")
  if from and via~="connection" and Runtime.wants("player.warped") then
    local source={destMap=to}
    if warp then source.x,source.y=warp.fromX,warp.fromZ end
    Runtime.emit("player.warped",{fromMap=from,toMap=to,x=p.x,y=p.z,warp=source})
    if not current(game,loader,token) or p.map~=map then return end
  end
  if previous==map then
    local scripted=DSMapScripts.handles(game,to,"onEnter")
    if scripted or Runtime.wants("map.reloaded") then
      return Lifecycle.once(game,function()
        if p.map~=map then return end
        if scripted then DSMapScripts.entered(game,to) end
        if p.map==map and Runtime.wants("map.reloaded") then Runtime.emit("map.reloaded",{mapId=to,reason=via}) end
      end)
    end
    return
  end
  if from and Runtime.wants("map.exited") then
    Runtime.emit("map.exited",{mapId=from,toMapId=to})
    if not current(game,loader,token) or p.map~=map then return end
  end
  local scripted=DSMapScripts.handles(game,to,"onEnter")
  if scripted or Runtime.wants("map.entered") then
    return Lifecycle.once(game,function()
      if p.map~=map then return end
      if scripted then DSMapScripts.entered(game,from) end
      if p.map~=map or not Runtime.wants("map.entered") then return end
      local header=require("src.mods.Merge").deepCopy(require("src.core.game4.Maps")[map])
      header.id=to
      Runtime.emit("map.entered",{mapId=to,map=header,fromMapId=from,via=via})
    end)
  end
end

-- Only a battle started for this adoption can report subsequent turns.
-- The catching demonstration uses a separate loan party.
local battles=setmetatable({},{__mode="k"})
local function battleOwner(b)
  local owner=battles[b]
  if owner and b.game.battle==b and b.player==b.game.player
      and current(b.game,owner.loader,owner.token) then return owner end
end

function Lifecycle.battleStarted(b)
  local game=b.game
  local loader=active(game)
  if not loader or battles[b] or game.battle~=b or b.player~=game.player
      or not current(game,loader,game.adopted) then return end
  battles[b]={loader=loader,token=game.adopted}
  if not Runtime.wants("battle.started") then return end
  local trainer,foe=b.trainer or {},b.foe
  Runtime.emit("battle.started",{battle=b,kind=b.trainer and "trainer" or "wild",double=b.double,
    trainerId=trainer.id,trainerClass=trainer.class,level=foe.level,
    species=Ids.of(b.cart):name("species",foe.species),speciesId=foe.species})
end

-- Public battler positions alternate sides. They stay put when the active
-- party index changes. Read the chosen target, never roll a target for a view.
local function position(b,mon)
  if mon then
    if not b.double then return mon==b.ally and 0 or 1 end
    for i=1,2 do
      if b.allies[i]==mon then return 2*i-2 end
      if b.foes[i]==mon then return 2*i-1 end
    end
  end
end

local function partyIndex(b,pos)
  local slot=math.floor(pos/2)+1
  if pos%2==0 then return b.double and b.activeSlots[slot] or b.active end
  return b.double and b.enemySlots[slot] or b.enemyIndex
end

-- A retained event must still name the same Pokémon after a replacement.
-- Use the same copied records and positions as mod.battle:snapshot().
local function battler(b,mon,pos,index)
  local own=pos%2==0
  index=index or partyIndex(b,pos)
  local view=require("src.mods.gen4.Records").view(b.cart,mon,own and b.player.party[index] or nil)
  view.id,view.side,view.speciesId=pos,own and "player" or "enemy",mon.species
  if own or b.trainer then view.partyIndex=index end
  view.active,view.absent=mon.hp>0,mon.hp<=0
  return view
end

function Lifecycle.moveUsed(b,user,target,move,called)
  if not battleOwner(b) or not Runtime.wants("battle.move_used") then return end
  local src,dst=position(b,user),position(b,target)
  local actor=battler(b,user,src)
  local num=move.id or 165 -- Struggle has no move slot.
  local id=Ids.of(b.cart):name("move",num)
  local view={id=id,num=num,name=move.name,type=require("src.core.game4.TypeList").names[move.type],
    power=move.power,accuracy=move.accuracy,priority=move.priority,category=move.category,
    pp=move.maxPP,target=move.target}
  Runtime.emit("battle.move_used",{battle=b,turn=b.turns,user=actor,userId=src,side=actor.side,
    target=user==target and actor or battler(b,target,dst),targetId=dst,
    move=view,moveId=id,moveNum=num,isCalled=called==true})
end

local function battlerChange(b,mon)
  local pos=position(b,mon)
  local row=battler(b,mon,pos)
  local side={index=pos%2+1,battlers={}}
  side.battlers[math.floor(pos/2)+1]=row
  if b.double then
    local other=pos<2 and pos+2 or pos-2
    local slot=math.floor(other/2)+1
    local partner=(pos%2==0 and b.allies or b.foes)[slot]
    if partner then side.battlers[slot]=battler(b,partner,other) end
  end
  return {battle=b,turn=b.turns,battler=row,battlerId=pos,side=side,sideName=row.side,
    species=row.species,speciesId=mon.species,partyIndex=row.partyIndex}
end

function Lifecycle.fainted(b,mon)
  if not battleOwner(b) or not Runtime.wants("battle.fainted") then return end
  Runtime.emit("battle.fainted",battlerChange(b,mon))
end

function Lifecycle.switched(b,mon,old,oldIndex,reason)
  if not battleOwner(b) or not Runtime.wants("battle.battler_switched") then return end
  local event=battlerChange(b,mon)
  event.previous=battler(b,old,event.battlerId,oldIndex)
  event.reason=reason
  Runtime.emit("battle.battler_switched",event)
end

local function actionsFor(b,kind,id,index)
  local ids=Ids.of(b.cart)
  local actions={}
  local function add(pos,kind,item,index)
    local action={kind=kind,battler=pos,partyIndex=partyIndex(b,pos),index=index}
    if item then action.itemId,action.item=item,ids:name("item",item) end
    actions[pos]=action
    return action
  end
  -- In singles a non-move command isn't part of the enemy action queue.
  if kind then add(0,kind,id,index) end
  for _,a in ipairs(b.actions) do
    if a.move then
      local pos=position(b,a.user)
      local view=add(pos,"move")
      view.moveNum,view.slot=a.move.id,a.moveSlot
      view.id=ids:name("move",a.move.id)
      view.move=view.id
      view.target=not b.double and 1-pos or position(b,a.target)
      if not view.slot then
        for i,m in ipairs(a.user.moves) do if m.id==a.move.id then view.slot=i;break end end
      end
    elseif a.kind=="switch" then add(2*a.slot-2,"switch",nil,a.to)
    elseif a.kind=="item" then add(2*a.slot-2,"item",a.item,a.targetIndex)
    elseif a.kind=="trainerItem" then add(position(b,a.user),"item",a.item)
    elseif a.kind=="roamerFlee" then add(1,"run") end
  end
  -- A blocked ball in a trainer double consumes the command without
  -- inserting an action. A fainted position has no command.
  if b.double then
    for i=1,2 do
      local pos=2*i-2
      if b.allies[i] and b.allies[i].hp>0 and not actions[pos] then add(pos,"noop") end
    end
  end
  return actions
end

function Lifecycle.turnStarted(b,kind,id,index)
  local owner=battleOwner(b)
  if not owner or owner.turn==b.turns then return end
  owner.turn=b.turns
  if not Runtime.wants("battle.turn_started") then return end
  local actions=actionsFor(b,kind,id,index)
  Runtime.emit("battle.turn_started",{battle=b,turn=b.turns,actions=b.double and actions or nil,
    playerAction=actions[0] or actions[2],enemyAction=actions[1] or actions[3]})
end

function Lifecycle.turnEnded(b)
  local owner=battleOwner(b)
  if not owner or not owner.turn then return end
  local turn=owner.turn
  owner.turn=nil
  if Runtime.wants("battle.turn_ended") then Runtime.emit("battle.turn_ended",{battle=b,turn=turn}) end
end

local outcomes={won="win",lost="lose",fled="run",caught="catch"}
function Lifecycle.battleEnded(b)
  -- Pokérus comes, and passes on, after every battle however it ends.
  if not b.tutorialMode then Pokerus.afterBattle(b.player.party,DSHooks.owner(b.player)) end
  if not battleOwner(b) then return end
  battles[b]=nil
  if b.result=="won" and b.trainer then DSMapScripts.won(b.game) end
  if Runtime.wants("battle.ended") then Runtime.emit("battle.ended",{battle=b,result=outcomes[b.result]}) end
end

local function identity(p) return p end

-- Keep the checked player and the world's reference to it. Only an edit
-- that can survive Continue may replace its contents.
local function edit(game,loader,fresh,upgrade)
  local p,token=game.player,game.adopted
  local draft=require("src.mods.Merge").deepCopy(p)
  local failure
  if fresh then
    loader.modSave=draft.modData
    draft=Runtime.call("save.new_game",identity,draft)
  else
    Runtime.emit("save.loading",{raw=draft})
    if upgrade and game.player==p and game.adopted==token and loader==active(game) then
      local ok,err=pcall(SaveData.runMigrations,draft,loader.migrations,game.modStatus.loaded,true)
      if not ok then failure=tostring(err) end
    end
  end
  if game.player~=p or game.adopted~=token or loader~=active(game) then return end
  if fresh then loader.modSave=p.modData end
  local ok,why=SaveCheck.check(game.cart,draft,game.world)
  if failure or not ok or (p.modData and not draft.modData) or draft.options~=nil
      or SaveSerializer.encode(draft.meta or {})~=SaveSerializer.encode(p.meta or {}) then
    Logger.warn("Ignored %s save edit: %s",game.label or "HeartGold",failure or why or "changed metadata, options or missing mod data")
    return false
  end
  if draft==p then return end
  for k in pairs(p) do p[k]=nil end
  for k,v in pairs(draft) do p[k]=v end
end

-- A preview never reaches place(). New Game already has its own identity.
-- Doors, script warps and blackouts keep their player and do not re-adopt.
function Lifecycle.enter(game,fresh)
  local p,loader=game.player,active(game)
  local retry
  if loader and not fresh and not game.adopted then
    local upgrade=p.modData and loader.migrations and next(loader.migrations)
    if upgrade or Runtime.wants("save.loading") then
      retry=edit(game,loader,false,upgrade)==false and upgrade
    end
    if game.player~=p then return end
  end
  local opened=State.adopt(game)
  if opened and retry then game.adopted.keepModVersions=true end
  SaveCheck.prepare(game.cart,p)
  if not loader or loader~=active(game) then return end
  if fresh then
    local token=game.adopted
    if Runtime.wantsHook("save.new_game") then edit(game,loader,true) end
    if not current(game,loader,token) then return end
    loader.modSave=p.modData
    Runtime.emit("save.created",{save=p})
  elseif opened and Runtime.wants("save.loaded") then
    local stored=p.meta and type(p.meta.mods)=="table" and p or {}
    local diff=SaveData.modsDiff(stored,game.modStatus and game.modStatus.loaded)
    return Lifecycle.once(game,function()
      Runtime.emit("save.loaded",{save=p,meta=p.meta,modsDiff=diff})
    end)
  end
end

local function allow() return true end

local function prepare(game,loader,token,id,modData)
  if Runtime.call("save.write",allow,game)==false then return false,"save cancelled",true end
  if not current(game,loader,token) then return false,"adventure changed",true end
  local p=token.player
  -- A rejected migration leaves the old data and versions together for a
  -- later Continue, without preventing an ordinary progress save.
  local loaded=not token.keepModVersions and game.modStatus and game.modStatus.loaded or nil
  local meta=SaveData.buildMeta(loaded,p.meta)
  if meta.playthroughId~=id then return false,"save identity changed" end
  p.meta=meta
  Runtime.emit("save.writing",{save=p,meta=meta})
  if not current(game,loader,token) then return false,"adventure changed",true end
  if p.meta~=meta or meta.playthroughId~=id then return false,"save identity changed" end
  if p.modData~=modData or loader.modSave~=modData then return false,"mod save data was replaced" end
  return State.ready(game)
end

function Lifecycle.prepareSave(game)
  if game.saving then return false,"already saving",true end
  local loader,token,p=active(game),game.adopted,game.player
  if game.mods and game.mods.events and (not loader or not current(game,loader,token)) then
    return false,"no adventure is open",true
  end
  local ok,why,wait=State.ready(game)
  if not ok then return ok,why,wait end
  local previous=p.meta
  if not loader then
    -- Keep native sync stamps fresh even if the old mod list is unreadable.
    if previous and type(previous.mods)~="table" then previous.mods=nil end
    p.meta=SaveData.buildMeta(nil,previous)
    return true
  end
  local id=previous and previous.playthroughId
  local modData=loader.modSave
  if p.modData~=modData then return false,"mod save data was replaced" end
  game.saving=true
  local ran,ready,reason,busy=pcall(prepare,game,loader,token,id,modData)
  game.saving=nil
  if not ran or not ready then
    if previous then previous.playthroughId=id end
    p.meta,p.modData=previous,modData
    if current(game,loader,token) then loader.modSave=modData end
  end
  if not ran then error(ready,0) end
  return ready,reason,busy
end

return Lifecycle
