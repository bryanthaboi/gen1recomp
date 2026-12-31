-- Coordinate, background, trainer and map-entry events share one active
-- coroutine. Saves contain only flags, variables and persistent game state.
local Binary = require("src.import.gen5.Binary")
local Actors = require("src.core.game4.Actors")
local Banks = require("src.core.game4.field.Banks")
local Script = require("src.core.game4.field.Script")
local Days = require("src.core.game4.field.Days")
local Movement = require("src.core.game4.field.Movement")
local Phone = require("src.core.game4.field.Phone")
local Sound = require("src.core.game4.field.Sound")
local Roster = require("src.core.game4.battle.Roster")
local Trainer = require("src.core.game4.battle.Trainer")
local StaticBattle = require("src.core.game4.field.StaticBattle")
local Stage = require("src.core.game4.field.Stage")
local Travel = require("src.core.game4.field.Travel")
local Spawns = require("src.core.game4.field.Spawns")
local Tiles = require("src.core.game4.field.tiles.Index")
local Lifecycle = require("src.core.game4.Lifecycle")
local DSWorld = require("src.mods.DSWorld")
local DSMapScripts = require("src.mods.DSMapScripts")
local Wander = require("src.core.game4.field.Wander")
local Events = {}
Events.__index = Events
-- Where the player wakes up after a lost battle. Without a Pokémon Center it
-- is at home with Mom.
function Events.blackoutSpawn(id)
  local spawn=Spawns[id]
  if id==1 or not spawn or not spawn.blackout then return 63,5,7 end
  return spawn.center.map,spawn.center.x,spawn.center.z
end

local direction={up=0,down=1,left=2,right=3}
local steps={up={0,-1},down={0,1},left={-1,0},right={1,0}}
-- GetInteractedMetatileScript, after higher priority object and sign
-- events. The wall map and PC have different tile types in each Center.
local furniture={
  [224]=2500,[234]=2501,[225]=2502,[226]=2503,[228]=2504,
  [229]=2505,[235]=2506,[236]=2507,[133]=2508,
}

local function readMap(cart,map)
  local banks=Banks[map]
  local data={init={},conditions={},background={},tiles={}}
  local r=Binary.reader(cart:member("a/0/1/2",banks[2]))
  local pos=0
  while r.u8(pos)~=0 do
    local kind=r.u8(pos)
    if kind==1 then
      local at=pos+5+r.u32(pos+1)
      while r.u16(at)~=0 do
        table.insert(data.conditions,{r.u16(at),r.u16(at+2),r.u16(at+4)})
        at=at+6
      end
    else data.init[kind]=r.u16(pos+1) end
    pos=pos+5
  end
  r=Binary.reader(cart:member("a/0/3/2",banks[4]))
  pos=4
  for i=1,r.u32(0) do
    data.background[i]={id=r.u16(pos),kind=r.u16(pos+2),x=r.u32(pos+4),z=r.u32(pos+8),dir=r.u16(pos+16)}
    pos=pos+20
  end
  pos=pos+4+r.u32(pos)*32
  pos=pos+4+r.u32(pos)*12
  for i=1,r.u32(pos) do
    pos=pos+4
    local x,z=r.u16(pos+2),r.u16(pos+4)
    data.tiles[i]={id=r.u16(pos),x=x,z=z,x2=x+r.u16(pos+6),z2=z+r.u16(pos+8),
      value=r.u16(pos+12),var=r.u16(pos+14)}
    pos=pos+12
  end
  return data
end

function Events.new(game)
  return setmetatable({game=game,maps={}},Events)
end

-- Original v1 preview saves have no event variables. Preserve the existing
-- starter, HP, experience, position, options and the local identity.
local function initialize(game)
  local p=game.player
  if p.fieldVersion then return end
  local s=Script.new(game)
  s:execute(9600)
  if p.bag or p.starter or p.map~=64 then
    for i=0x11B,0x11E do s:flag(i,true) end
    s:set(0x4106,2)
  end
  if p.starter then
    s:flag(0x6A,true);s:flag(0x9C,true)
    s:set(0x4108,2);s:set(0x4072,2);s:set(0x407E,1)
    p.contacts["1"]=true
    require("src.core.game4.Inventory").add(p,17,5)
    if p.delivered or (p.map>=67 and p.map<=72) or p.map==144 then
      p.shoes=true
      s:set(0x4073,1);s:flag(408,true)
    end
  end
  p.fieldVersion=2
end

-- FlypointFlagAction: Fly can go to a town from the first visit on. Saves from
-- before these flags get, all at once, the towns they must have been to.
local towns={11,12,13,14,16,18}
local function visit(p)
  if p.starter and not p.flags[tostring(0x9B0+towns[1])] then
    local Profile=require("src.core.game4.Profile")
    local been={}
    for _,town in ipairs(towns) do been[town]=Profile.visited(p,town) end
    for town,yes in pairs(been) do if yes then p.flags[tostring(0x9B0+town)]=true end end
  end
  local town=Spawns.town(p.map)
  if town then p.flags[tostring(Spawns[town].flag)]=true end
end

-- The events of a map, which may be a neighbour of the current one.
function Events:mapData(map)
  if map==self.map and self.data or not self.maps then return self.data end
  self.maps[map]=self.maps[map] or readMap(self.game.cart,map)
  return self.maps[map]
end

-- MapObjectManager creates the actors once per visit. From then on only
-- ShowPerson and HidePerson change who is there: a flag set in the middle
-- of a scene takes effect on the next visit.
local function settle(world,map)
  local shown={}
  for _,o in ipairs(world:objects(map)) do shown[o]=true end
  for _,o in ipairs(world:allObjects(map)) do
    if o.flag~=0 and o.hidden==nil then o.hidden=not shown[o] end
  end
end

-- Coming back to the field, on entering a map and after a battle.
function Events:resume()
  for _,kind in ipairs({4,3}) do
    local id=self.data.init[kind]
    if id then Script.new(self.game):execute(id) end
  end
end

-- Entering a map starts it afresh. Continue (p.actors) puts back the saved
-- actors, temporary variables and puzzle state, and must not run the
-- transition script, which sets up the visit (FieldTask_ContinueGame_Normal).
function Events:enter(via,warp)
  local game=self.game
  local entered=Lifecycle.transition(game,self.map,via,warp)
  local p,world=game.player,game.world
  local restored=type(p.actors)=="table"
  initialize(game)
  Days.update(p,game.cart)
  visit(p)
  world:setPlayer(p)
  if world.reshape then world:reshape(via) end
  -- A map that was left shows its actors by their flags again.
  if self.map then world:resetObjects(self.map) end
  -- The harbour asks where the player came from.
  if self.map and via~="connection" then p.previousMap=self.map end
  self.map=p.map
  world:resetObjects(p.map)
  self.data=nil
  self.data=self:mapData(p.map)
  if not restored then
    for i=0x4000,0x401F do p.vars[tostring(i)]=nil end
    -- Map-temporary flags: a tree removed with Cut grows back on reentry.
    for i=1,64 do p.flags[tostring(i)]=nil end
    if self.data.init[2] then Script.new(game):execute(self.data.init[2]) end
  end
  settle(world,p.map)
  if restored then world:restore(p.map,p.actors) end
  p.actors=nil
  Stage.enter(game)
  Tiles.enter(game,via,warp)
  self:resume()
  for _,o in ipairs(world:allObjects(p.map)) do
    -- The friend, or whom the map's script puts there: the Copycat looks like
    -- the player.
    if o.sprite==101 or o.sprite==102 then o.sprite=Actors.sprite(p,o.sprite) end
  end
  p.spawn=Spawns.center(p.map) or p.spawn
  if p.map~=135 then p.liftUp=nil end
  self.checkFrame=true
  if entered then entered() end
  if p==game.player and self.map==p.map then DSWorld.spawned(game,world:objects(p.map)) end
end

-- vars holds variables that whoever starts the script passes on to it. other
-- is the second trainer of a pair.
function Events:begin(id,actor,vars,other)
  if self.thread or not id or id==0 then return end
  local game=self.game
  Phone.stop(game)
  game.buffer=nil
  Wander.hold(game,actor,other)
  self.id,self.actor=id,actor
  self.context=DSWorld.scriptStarted(game,id,actor)
  self.thread=coroutine.create(function()
    local s=Script.new(game,actor)
    s.context=self.context
    for var,value in pairs(vars or {}) do s:set(var,value) end
    s:execute(id)
  end)
  self:update(0)
  return true
end

function Events:play(actor,fn,finished)
  if self.thread then return end
  local game=self.game
  Phone.stop(game)
  game.buffer=nil
  Wander.hold(game,actor)
  self.id,self.actor,self.finished=0,actor,finished
  self.thread=coroutine.create(fn)
  self:update(0)
  return true
end

local function clear(self)
  local finished=self.finished
  self.finished,self.beside,self.mod=nil,nil,nil
  return finished
end

local function ended(self,completed)
  local context=self.context
  self.thread,self.actor,self.context=nil,nil,nil
  DSWorld.scriptEnded(self.game,context,completed)
end

function Events:abort()
  if not self.thread then return end
  local game=self.game
  self.timer,self.tracks,self.task,self.waitFanfare,self.wild=nil,nil,nil,nil,nil
  self.pendingGear,self.menuGranted=nil,nil
  game.buffer,game.shade,game.showMoney=nil,nil,nil
  game.audio:play(game.player.map)
  Sound.ambient(game)
  local finished=clear(self)
  ended(self,false)
  if finished then finished("battle cancelled") end
end

local function dispatch(self,kind,a,b,gear,marks)
  local game=self.game
  local function done(result) self.value=result end
  if kind=="text" then
    if gear then
      self.pendingGear=true
      self.lastPage=game:say(a,function(result)
        self.pendingGear=nil
        self.menuGranted=true
        done(result)
      end,b)
    else self.lastPage=game:say(a,done,b) end
    game.marks=marks
  elseif kind=="reveal" then
    -- Keep the last message visible through the bottom-screen animation.
    -- Sequence 4 settles on frame 56, including when sound is disabled.
    game.unlock={slot=a,start=game.time,message=self.lastPage}
    self.menuGranted=true
    self.timer=57/Movement.rate
  elseif kind=="townMap" then
    game.menu=require("src.core.game4.FlyMap").new(game,function() game.menu=nil end,true)
    game.fieldPanel=true
  elseif kind=="bank" then
    game.menu=require("src.core.game4.field.Amount").new(game,a,b,function(amount)
      game.menu=nil
      done(amount)
    end)
    game.fieldPanel=true
  elseif kind=="party" then
    local function selected(i)
      game.menu=nil
      done(i and i-1 or 255)
    end
    game.menu=require("src.core.game4.Party").new(game.cart,game.player,selected,selected,29)
    game.menu.audio,game.menu.game=game.audio,game
    game.fieldPanel=true
  elseif kind=="wait" then self.timer=a
  elseif kind=="fanfare" then self.waitFanfare=true
  elseif kind=="move" then self.tracks=a
  elseif kind=="task" then self.task=a
  elseif kind=="hatch" then
    -- Elm wants to hear about the Togepi from Mr. Pokémon's Egg.
    local flags,elm=game.player.flags,tostring(0x983)
    local before=flags[elm]
    game.pc=require("src.core.game4.field.Egg").hatch(game,function()
      if flags[elm] and not before then Phone.trigger(game,Phone.hatched) end
      done()
    end)
  elseif kind=="starter" then self.task=require("src.core.game4.Starter").scene(game)
  elseif kind=="mart" then
    game.menu=require("src.core.game4.Mart").new(game.cart,game.player,function() game.menu=nil end,a)
    game.menu.audio,game.menu.game=game.audio,game
    game.fieldPanel=true
  elseif kind=="pc" then
    game.pc=require("src.core.game4.field.PC").new(game,function() game.pc=nil end,a)
  elseif kind=="name" then
    game:naming(a,b,done)
  elseif kind=="list" then
    local width=72
    for _,v in ipairs(a) do
      local c=v.column
      local wide=c and c.x+game.font:width(c.text) or game.font:width(v.text or "")
      width=math.max(width,math.ceil(wide/8)*8+16)
    end
    game.asks=nil
    game.list={items=a,must=a.must,question=a.asked and self.lastPage,cursor=a.cursor or 1,
      done=done,left=248-width,top=136-16*math.min(#a,8)}
  elseif kind=="wild" then StaticBattle.start(game,a,b,done,gear)
  elseif kind=="tutorial" or kind=="trainer" then game:challenge(kind,a,done,b,gear)
  else error("Invalid field service "..tostring(kind)) end
end

local function busy(game)
  return game.title or game.dialog or game.choice or game.pc or game.menu or game.list
    or game.namingScreen or game.battle or game.fade or game.deferred
end

function Events:update(dt)
  local game=self.game
  local door=game.scriptDoor
  if door and door.clip then door:seek(door.tick+dt*Movement.rate) end
  -- A scripted fade runs beside the script. A fade in removes itself.
  local shade=game.shade
  if shade and shade.time then
    shade.time=shade.time+dt
    if not shade.out and shade.time>=shade.length then game.shade=nil end
  end
  if self.beside then self.beside(dt) end
  if busy(game) then return end
  if self.waitFanfare then
    if game.audio:fanfarePlaying() then return end
    self.waitFanfare=nil
  end
  if self.timer then
    self.timer=self.timer-dt
    if self.timer>0 then return end
    self.timer=nil
    game.unlock=nil
  end
  if self.tracks then
    local grass=game.scene and game.scene.grass
    if grass then
      grass:script(game.player.map,self.tracks,game.time)
      game.scene.ground:script(game.player.map,self.tracks,game.time)
    end
    -- On stairs the player's height follows every update. From the end tile
    -- alone it could be another floor.
    local p,done=game.player,Movement.update(self.tracks,dt,game.audio)
    if p.y then p.y=game.world:height(p.map,p.x,p.z,p.y) end
    if not done then return end
    self.tracks=nil
  end
  if self.task then
    if not self.task:update(dt) then return end
    self.task=nil
  end
  if Wander.holding(game,dt) then return end
  if self.thread then
    local ok,kind,a,b,gear,marks=coroutine.resume(self.thread,self.value)
    self.value=nil
    if not ok then
      error(("%s field map %d, event %d: %s"):format(game.label or "Johto",
        game.player.map,self.id,debug.traceback(self.thread,kind)))
    end
    if coroutine.status(self.thread)~="dead" then return dispatch(self,kind,a,b,gear,marks) end
    local finished=clear(self)
    ended(self,true)
    self.pendingGear,self.menuGranted=nil,nil
    game.buffer,game.shade,game.showMoney=nil,nil,nil
    if finished then
      finished()
      self.checkFrame=self.thread==nil
      return
    end
    local wild=self.wild
    self.wild=nil
    if wild then
      self.checkFrame=true
      return game:startBattle(wild[1],wild[2])
    end
    -- The radio plays on through a script that has no music of its own.
    if not game.audio.radio then game.audio:play(game.player.map) end
    Sound.ambient(game)
    self.checkFrame=true
    -- WhiteOut ends its script with a message still open. The trainer who
    -- won is still looking at the player until the map changes.
    if busy(game) then return end
  end
  if self.checkFrame then
    self.checkFrame=nil
    local s=Script.new(game)
    for _,v in ipairs(self.data.conditions) do
      if s:get(v[1])==s:get(v[2]) then return self:begin(v[3]) end
    end
    return self:sight()
  end
end

-- TrainerSight_FindPlayer. Type 2 trainers look in all four directions. at is
-- where the player is, or is about to be.
local around={"up","down","left","right"}
local function sees(world,p,o,at)
  if not o.trainer or p.trainers[tostring(o.trainer)] or o.type==0 or o.type==3 then return end
  -- A trainer sees only along the floor they stand on.
  local y=world:height(p.map,o.x,o.z,o.floor)
  if math.abs((at.y or y)-y)>=16 then return end
  for _,dir in ipairs(o.type==2 and around or {o.dir}) do
    local d=steps[dir]
    for i=1,o.range do
      local x,z=o.x+i*d[1],o.z+i*d[2]
      if x==at.x and z==at.z then return {actor=o,dir=dir,distance=i} end
      -- TrainerSight_IsPathBlocked makes no difference between land and water.
      if not world:canStand(p.map,x,z,p.liftUp,{y=y})
          and not world:canStand(p.map,x,z,p.liftUp,{y=y,travel="surf"}) then break end
    end
  end
end

-- TryGetSeenByNpcTrainers. A pair needs two healthy Pokémon to battle.
-- With two of them, two trainers who both see the player join forces.
function Events:spotted(at)
  local game=self.game
  local p,world=game.player,game.world
  at=at or p
  if not p.starter or at.map~=p.map or p.map==135 and not p.liftUp then return end
  local objects=world:objects(p.map)
  local first,second
  for _,o in ipairs(objects) do
    first=sees(world,p,o,at)
    if first then break end
  end
  if not first then return end
  local eyes={first,kind=0}
  local pair=Roster.eligibleCount(p)>=2
  if Trainer.isDouble(game.cart,first.actor.trainer) then
    if not pair then return end
    eyes.kind=1
    for _,o in ipairs(objects) do
      if o~=first.actor and o.trainer==first.actor.trainer then
        eyes[2]={actor=o,dir=first.dir,distance=first.distance}
      end
    end
  elseif pair then
    for _,o in ipairs(objects) do
      second=o~=first.actor and sees(world,p,o,at)
      if second then eyes.kind,eyes[2]=2,second;break end
    end
  end
  return eyes
end

function Events:sight()
  local eyes=self:spotted()
  if not eyes then return end
  self.eyes=eyes
  local seen=eyes[1]
  DSWorld.engaged(self.game,seen.actor,Trainer.class(self.game.cart,seen.actor.trainer),seen.actor.trainer,
    {distance=seen.distance,facing=seen.dir})
  return self:begin(3739,eyes[1].actor,nil,eyes[2] and eyes[2].actor)
end

function Events:step()
  local game=self.game
  local p=game.player
  if self:sight() then return true end
  if p.map~=135 then
    for _,ev in ipairs(self.data.tiles) do
      if p.x>=ev.x and p.x<ev.x2 and p.z>=ev.z and p.z<ev.z2
          and (p.vars[tostring(ev.var)] or 0)==ev.value then return self:begin(ev.id) end
    end
  end
end

Events.furniture=setmetatable({[131]=2010,[134]=10100},{__index=furniture})

-- Shared scripts from 8800 up belong to desks and services. Some of those
-- need commands that no file in ops/ has yet. Nobody answers there until then.
function Events:answers(id)
  if id==0 or id==65535 then return false end
  if id<8800 then return true end
  local known=self.known or {}
  self.known=known
  if known[id]==nil then
    local missing=Script.missing(self.game.cart,self.game.player.map,id)
    known[id]=missing~=nil and not missing[1]
  end
  return known[id]
end

-- What the A button uses from a place: p has a map, x, z, y and dir, like the
-- player. Returns the kind of thing, its script and the thing itself.
function Events:ahead(p)
  local world=self.game.world
  local d=steps[p.dir]
  local x,z=p.x+d[1],p.z+d[2]
  local tx,tz=x,z
  local tile=(world:tile(p.map,x,z) or 0)%256
  if tile==128 then tx,tz=x+d[1],z+d[2] end
  for _,o in ipairs(world:objects(p.map)) do
    if o.x==tx and o.z==tz and world:level(p.map,o,p.y) then
      if o.onTalk or self:answers(o.script) or DSMapScripts.speaks(self.game,p.map,o) or DSWorld.listens(self.game,o) then return "npc",o.script,o end
      return
    end
  end
  local cell=world:cell(p.map,x,z)
  for _,ev in ipairs(self:mapData(cell and cell.map or p.map).background) do
    if ev.x==x and ev.z==z and (self:answers(ev.id) or DSMapScripts.reads(self.game,p.map,x,z)) then
      if ev.kind==2 then
        if not p.flags[tostring(ev.id-7200)] then return "hidden_item",ev.id,ev end
      elseif ev.dir==4 or ev.dir==direction[p.dir] then return "sign",ev.id,ev end
    end
  end
  if furniture[tile] then return "script",furniture[tile] end
  if tile==131 and p.dir=="up" then return "script",2010 end
  if tile==134 and p.dir=="up" then return "script",10100 end
  local field=Tiles.action(world,p)
  if field and self:answers(field) then return "script",field end
  if world.headbuttTree and world:headbuttTree(p.map,x,z) then return "script",10014 end
  if Travel.boards(world,p) then return "script",10004 end
end

function Events:talk()
  local game=self.game
  local p=game.player
  local d=steps[p.dir]
  local x,z=p.x+d[1],p.z+d[2]
  local kind,id,target
  local follower=game.follower
  if follower and follower.x==x and follower.z==z then kind,target="follower",follower
  else kind,id,target=self:ahead(p) end
  if (not kind or kind=="script") and DSMapScripts.interact(game,x,z) then
    local after=Lifecycle.interaction(game,"script",x,z)
    if after then after() end
    return true
  end
  if not kind then return end
  local npc=kind=="npc" and target
  local after=Lifecycle.interaction(game,kind,npc and npc.x or x,npc and npc.z or z,target or id)
  local started,claimed
  if kind=="follower" then started=require("src.core.game4.field.Follower").talk(game)
  elseif not npc then started=kind=="sign" and DSMapScripts.sign(game,x,z) or self:answers(id) and self:begin(id)
  else
    started,claimed=DSWorld.talk(game,npc,function()
      if self.thread then return end
      if npc.onTalk then return npc.onTalk(game,npc) end
      if npc.trainer and not p.trainers[tostring(npc.trainer)] then
        DSWorld.engaged(game,npc,Trainer.class(game.cart,npc.trainer),npc.trainer)
      end
      if npc.runtime and DSMapScripts.interact(game,x,z) then return true end
      return self:answers(id) and self:begin(id,npc)
    end)
  end
  if (started or claimed) and after then after() end
  return started or claimed
end
return Events
