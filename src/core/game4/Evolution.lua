-- Which Pokémon evolve into what, and what changes when they do (GetMonEvolution
-- and evolution_scene.c). EvolutionScene shows it.
local ItemList = require("src.core.game4.ItemList")
local Binary = require("src.import.gen5.Binary")
local Inventory = require("src.core.game4.Inventory")
local Roster = require("src.core.game4.battle.Roster")
local Rules = require("src.core.game4.battle.Rules")
local Seen = require("src.core.game4.dex.Seen")
local DSHooks = require("src.mods.DSHooks")
local DSMechanics = require("src.mods.DSMechanics")
local Evolution = {}

local function night()
  local hour=os.date("*t").hour
  return hour<4 or hour>=20
end

-- The methods that a new level can set off, by their number in the cartridge.
-- 5 and 6 are trades, see Evolution.traded.
-- 24 to 26 need a place that HeartGold doesn't have. 14 only says that the
-- Pokémon leaves a Shedinja behind.
local ready={
  function(r) return r.mon.friendship>=220 end,
  function(r) return r.mon.friendship>=220 and not night() end,
  function(r) return r.mon.friendship>=220 and night() end,
  function(r) return r.old end,
  [8]=function(r) return r.old and r.mon.attack>r.mon.defense end,
  [9]=function(r) return r.old and r.mon.attack==r.mon.defense end,
  [10]=function(r) return r.old and r.mon.attack<r.mon.defense end,
  [11]=function(r) return r.old and r.high%10<5 end,
  [12]=function(r) return r.old and r.high%10>=5 end,
  [13]=function(r) return r.old end,
  [15]=function(r) return r.param<=(r.record.beauty or 0) end,
  [18]=function(r) return r.param==r.record.item and not night() end,
  [19]=function(r) return r.param==r.record.item and night() end,
  [20]=function(r)
    for _,id in ipairs(r.record.moves) do if id==r.param then return true end end
  end,
  [21]=function(r)
    for _,other in ipairs(r.p.party) do
      if not other.egg and other.species==r.param then return true end
    end
  end,
  [22]=function(r) return r.old and r.mon.gender==0 end,
  [23]=function(r) return r.old and r.mon.gender==1 end,
}
local stones={[7]=true,[16]=0,[17]=1}

local function facts(cart,p,record)
  return {p=p,record=record,mon=Roster.mon(cart,record),high=math.floor((record.pid or 0)/65536)}
end
local function fits(r,method,param,item)
  if item then
    local gender=stones[method]
    return gender~=nil and param==item and (gender==true or gender==r.mon.gender)
  end
  r.param,r.old=param,param<=r.record.level
  return ready[method]~=nil and ready[method](r)==true
end
local function swaps(record,method,param) return method==5 or method==6 and param==record.item end
function Evolution.check(game,record,method,param,trigger)
  if trigger.kind=="trade" then return swaps(record,method,param) end
  local item=trigger.item
  if type(item)=="string" then item=require("src.mods.gen4.Records").number(game,"item",item) end
  return fits(facts(game.cart,game.player,record),method,param or 0,item)
end

-- The species it turns into and the method. item is a stone used on it.
-- Everstones stop everyone but Kadabra, and never a stone.
function Evolution.target(cart,p,record,item)
  if record.egg or record.species==172 and record.form==1 then return end -- the Pichu with the spiky ear
  if not item and ItemList.base(record.item)==229 and record.species~=64 then return end
  local data=Binary.reader(cart:member("a/0/3/4",record.species))
  local r=facts(cart,p,record)
  local game,trigger=DSHooks.owner(p),item and "item" or "level"
  for pos=0,math.min(data.size,42)-6,6 do
    local method,target=data.u16(pos),data.u16(pos+4)
    local param=data.u16(pos+2)
    if target~=0 and DSMechanics.evolves(game,record,method,param,target,trigger,item,
      function() return fits(r,method,param,item) end) then return target,method end
  end
end

-- A species without a name of its own shows the new species' name by itself.
function Evolution.change(cart,p,record,species)
  local ability=record.ability
  record.species,record.ability=species,nil
  local mon=Roster.recount(cart,record)
  if ability then record.ability=mon.ability end
  Roster.sync(p)
  return mon
end

function Evolution.trigger(method)
  return stones[method]~=nil and "item" or (method==5 or method==6) and "trade" or DSMechanics.via(method) or "level"
end

function Evolution.register(p,species,record)
  Seen.catch(p,{species=species,gender=record.gender,form=record.form,pid=record.pid,language=record.language})
end

-- EvolutionScene_ApplyEvolutionEffects: the held item is used up, and a Poké
-- Ball in the Bag and a place in the party bring a Shedinja.
function Evolution.after(cart,p,record,method)
  if method==18 or method==19 then record.item=nil
  elseif method==13 and #p.party<6 and Inventory.remove(p,4) then
    local other={}
    for k,v in pairs(record) do
      if type(v)=="table" then
        local copy={}
        for key,value in pairs(v) do copy[key]=value end
        v=copy
      end
      other[k]=v
    end
    other.species,other.ball=292,4
    other.item,other.nickname,other.mood,other.status,other.sleep,other.isStarter,other.capsule=nil,nil,nil,nil,nil,nil,nil
    p.party[#p.party+1]=other
    Evolution.change(cart,p,other,292)
    Evolution.register(p,292,{gender=2})
  end
end

-- The moves of its level, as far as there is room. The scene asks about more.
local function quick(cart,p,record,species,method)
  local from=record.species
  Evolution.change(cart,p,record,species)
  Evolution.register(p,species,record)
  DSHooks.evolved(DSHooks.owner(p),record,from,Evolution.trigger(method))
  for _,id in ipairs(Roster.newMoves(cart,record)) do
    if #record.moves<4 then
      Rules.learn(record.moves,id)
      DSHooks.learned(DSHooks.owner(p),record,id)
      Roster.store(record,Roster.mon(cart,record))
    end
  end
  Evolution.after(cart,p,record,method)
end

-- src/pokemon.c:2962
function Evolution.traded(cart,p,record)
  if record.egg or ItemList.base(record.item)==229 and record.species~=64 then return end
  local data=Binary.reader(cart:member("a/0/3/4",record.species))
  local game=DSHooks.owner(p)
  for pos=0,math.min(data.size,42)-6,6 do
    local method,param,target=data.u16(pos),data.u16(pos+2),data.u16(pos+4)
    if target~=0 and DSMechanics.evolves(game,record,method,param,target,"trade",nil,
      function() return swaps(record,method,param) end) then
      if method==6 then record.item=nil end
      quick(cart,p,record,target,method)
      return target
    end
  end
end

-- opts.cancel: B stops it. opts.battle: it comes after a battle. done gets
-- whether it evolved. Without a game there is nothing to show it on.
function Evolution.play(game,cart,p,record,species,method,opts,done)
  if not game then
    quick(cart,p,record,species,method)
    return done(true)
  end
  local before=game.battle
  game.battle=require("src.core.game4.EvolutionScene").new(game,record,species,method,opts,function(evolved)
    game.battle=before
    done(evolved)
  end)
end

-- BattleSystem_CheckEvolution asks everyone who gained a level, in the order
-- of the party. One evolution can be what the next one waited for.
function Evolution.afterBattle(game,cart,p,leveled,done)
  local slots={}
  for i=1,#p.party do if leveled[i] then slots[#slots+1]=i end end
  local at=0
  local function following()
    at=at+1
    local record=p.party[slots[at]]
    if not slots[at] then return done() end
    local species,method=Evolution.target(cart,p,record)
    if not species then return following() end
    Evolution.play(game,cart,p,record,species,method,{cancel=true,battle=true},following)
  end
  following()
end

return Evolution
