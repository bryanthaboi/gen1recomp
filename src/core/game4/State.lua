-- The adventure that is open, and checked changes to it for mods.
--
-- game.adopted is nil on the title. Every New Game and Continue puts a new
-- table there, also for the same slot. Code that runs later can keep it and
-- see whether its adventure is still open: game.adopted==kept. Its player
-- field is the save table; game.save is the method that writes it.
-- game.titleRevision does the same for the title: it goes up when the title
-- opens, shows another slot or a New Game is left. Others only read these.
local SaveData = require("src.core.SaveData")
local SaveCheck = require("src.core.game4.SaveCheck")
local Profile = require("src.core.game4.Profile")
local Inventory = require("src.core.game4.Inventory")
local Roster = require("src.core.game4.battle.Roster")
local Script = require("src.core.game4.field.Script")
local State = {}

-- Copies tables and remembers in origin what each one was copied from.
local function copy(value,origin,done)
  if type(value)~="table" then return value end
  done=done or {}
  if done[value] then return done[value] end
  local out={}
  done[value]=out
  if origin then origin[out]=value end
  for k,v in pairs(value) do out[copy(k,origin,done)]=copy(v,origin,done) end
  return out
end

-- ------- which adventure is open

-- What mods stored while they loaded, per loader. Never handed out, so no
-- adventure can change what the next one starts with.
local defaults=setmetatable({},{__mode="k"})

function State.close(game)
  game.adopted=nil
  game.titleRevision=(game.titleRevision or 0)+1
  local loader=game.mods
  if not loader then return end
  defaults[loader]=defaults[loader] or copy(loader.modSave or {})
  -- What mods change on the title is for the New Game started from it.
  loader.modSave=copy(defaults[loader])
end

-- Returns true when this opened an adventure, not for a door inside one.
function State.adopt(game,fresh)
  local p=game.player
  if game.adopted and game.adopted.player==p then return end
  local loader=game.mods
  if fresh then
    if loader then p.modData=copy(loader.modSave or {}) end
    -- Even with mods disabled, a replacement must not inherit the slot's
    -- old storage on its first save. Leave untouched slots without an ID.
    if loader or SaveData.selectedPlaythroughId(p) then
      p.meta={playthroughId=SaveData.newPlaythroughId()}
    end
  elseif loader then
    if type(p.modData)~="table" then p.modData={} end
    for id,bucket in pairs(defaults[loader] or {}) do
      if p.modData[id]==nil then p.modData[id]=copy(bucket) end
    end
    -- A save from before mods has no identity. It gets one now, because one
    -- that appears while a mod handles a save would stop that save.
    SaveData.ensurePlaythroughId(p)
  end
  if loader then loader.modSave=p.modData end
  game.adopted={player=p}
  return true
end

-- The player of the open adventure, for whoever wants to change it.
function State.open(game)
  local open=game.adopted
  if not open or open.player~=game.player then return nil,"no adventure is open" end
  -- While mods set up a New Game they work on a copy that replaces this one.
  if game.mods and game.mods.modSave~=open.player.modData then return nil,"world is busy" end
  return open.player
end

-- Saves and changes both wait until these are over.
local function occupied(game)
  return game.battle or game.namingScreen or game.dialog
    or game.events and game.events.thread and not game.saveDesk -- that script is saving
end

-- ------- saving

-- Whether the open adventure may be written now: true, or nil, the reason and
-- whether it only has to wait. Without mods nothing can put a bad value there.
function State.ready(game)
  if not game.player then return nil,"no adventure is open",true end
  -- SaveData routes by the player's version, even if another game is active.
  if game.version and game.player.version~=game.version then
    return nil,"version must stay "..game.version
  end
  if not game.mods then return true end
  if occupied(game) then
    return nil,"the game is in the middle of something",true
  end
  local ok,why=SaveCheck.check(game.cart,game.player,game.world)
  return ok,why
end

-- ------- changes

-- Puts the edited copy into the tables the game is using, so that whatever
-- holds a record still holds the same one.
local function commit(value,origin,done)
  if type(value)~="table" then return value end
  if done[value] then return done[value] end
  local live=origin[value] or {}
  done[value]=live
  local fields={}
  for k,v in pairs(value) do fields[k]=commit(v,origin,done) end
  for k in pairs(live) do if fields[k]==nil then live[k]=nil end end
  for k,v in pairs(fields) do live[k]=v end
  return live
end

-- Calls edit with a copy of the player and keeps the result only if it could
-- be saved. Returns true, or nil and the reason with nothing changed. edit can
-- also give up with false and a reason.
function State.change(game,edit)
  local p,closed=State.open(game)
  if not p then return nil,closed end
  if occupied(game) then return nil,"world is busy" end
  local open,origin=game.adopted,{}
  -- What mods keep for themselves is no part of this.
  local modData=p.modData
  p.modData=nil
  local draft=copy(p,origin)
  p.modData=modData
  local ran,ok,why=pcall(edit,draft)
  if not ran then return nil,tostring(ok) end
  if ok==false then return nil,why or "refused" end
  if draft.modData~=nil then return nil,"modData can't be changed here" end
  for _,key in ipairs({"map","x","y","z","liftUp","travel"}) do
    if draft[key]~=p[key] then return nil,"the place can't be changed here" end
  end
  -- The player's own level, HP and so on follow the starter, unless the edit
  -- changed them itself. The check then says that they don't match.
  if draft.hp==p.hp and draft.maxHp==p.maxHp and draft.level==p.level and draft.experience==p.experience then
    Roster.sync(draft)
  end
  local good,problem=SaveCheck.check(game.cart,draft)
  if not good then return nil,problem end
  if game.adopted~=open then return nil,"another adventure was opened" end
  commit(draft,origin,{})
  p.modData=modData
  Roster.sync(p)
  return true
end

function State.setMoney(game,amount)
  return State.change(game,function(p) p.money=amount end)
end

function State.addItem(game,id,count)
  return State.change(game,function(p) return Inventory.add(p,id,count),"there is no room for it" end)
end

function State.removeItem(game,id,count)
  return State.change(game,function(p) return Inventory.remove(p,id,count),"there are not enough" end)
end

-- Badge 0 is Zephyr, 15 is Earth.
function State.giveBadge(game,id)
  return State.change(game,function(p)
    if type(id)~="number" or id%1~=0 or id<0 or id>15 then return false,"unknown badge" end
    Profile.giveBadge(p,id)
  end)
end

-- Flags from 0x550 say which Trainers were beaten. The game keeps those apart.
local firstTrainer,trainers=0x550,738
local function trainer(id)
  return id>=firstTrainer and id<firstTrainer+trainers and tostring(id-firstTrainer) or nil
end
local function flagNumber(id) return type(id)=="number" and id%1==0 and id>=1 and id<=2911 end

function State.flag(p,id)
  if not flagNumber(id) then return nil,"unknown flag" end
  if trainer(id) then return p.trainers[trainer(id)]==true end
  return p.flags[tostring(id)]==true
end

function State.writeFlag(p,id,on)
  if not trainer(id) then return Script.flag({p=p},id,on) end
  local before=State.flag(p,id)
  p.trainers[trainer(id)]=on or nil
  require("src.mods.DSHooks").flagChanged(p,id,before,on)
end

function State.setFlag(game,id,on)
  if not flagNumber(id) then return nil,"unknown flag" end
  if type(on)~="boolean" then return nil,"a flag is true or false" end
  local before=State.flag(game.player,id)
  local ok,why=State.change(game,function(p)
    if trainer(id) then p.trainers[trainer(id)]=on or nil
    else Script.flag({p=p},id,on) end -- some flags also unlock the Gear, the Pokédex and so on
  end)
  if ok then require("src.mods.DSHooks").flagChanged(game.player,id,before,on) end
  return ok,why
end

function State.swapParty(game,from,to)
  return State.change(game,function(p)
    local party=p.party
    if not party[from] or not party[to] then return false,"invalid party slot" end
    party[from],party[to]=party[to],party[from]
  end)
end

function State.setVar(game,id,value)
  if type(id)~="number" or id%1~=0 or id<0x4000 or id>=0x8000 then return nil,"unknown variable" end
  return State.change(game,function(p) Script.set({p=p},id,value) end)
end

return State
