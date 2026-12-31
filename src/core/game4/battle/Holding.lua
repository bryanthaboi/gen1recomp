-- Who holds what during a battle, for the moves that take, give and use up
-- items. The player's own Pokémon keep their item in their record, the others
-- in mon.item. mon.holds is what the cartridge says about it, {id=,effect=,
-- amount=}, for the rules that only see the Pokémon, so whoever changes an item
-- has to go through here. battle.knocked has the ones whose item was knocked
-- off, which is back after the battle, and battle.spent what was used up last
-- at each place, for Recycle. Whoever finds something after losing its own has
-- it in mon.volatile.stray, and only until it leaves.
local ItemList = require("src.core.game4.ItemList")
local Abilities = require("src.core.game4.battle.Abilities")
local Inventory = require("src.core.game4.Inventory")
local DSHooks = require("src.mods.DSHooks")
local Holding = {}
local GRISEOUS_ORB = 112

-- The table with the item, and the place on the field as one number.
local function keeper(battle,mon)
  local side,slot=nil,nil
  if battle then side,slot=battle:position(mon) end
  return side==1 and battle:recordAt(side,slot) or mon,side and 2*side+slot or 0
end

function Holding.knocked(battle,mon)
  return battle~=nil and battle.knocked~=nil and battle.knocked[keeper(battle,mon)]==true
end

-- The number of the item, or nil.
function Holding.of(battle,mon)
  if Holding.knocked(battle,mon) then return mon.volatile and mon.volatile.stray end
  local id=keeper(battle,mon).item
  return id and id>0 and id or nil
end

-- item_data: its effect when held (HOLD_EFFECT_*) and how strong that is,
-- what it does to someone who eats it or is hit by it (STEAL_EFFECT_*), and
-- what Fling and Natural Gift make of it.
function Holding.data(cart,id)
  if not cart or not id then return nil end
  local data=ItemList.data(cart,id)
  return {effect=data:byte(3),amount=data:byte(4),eaten=data:byte(5),flung=data:byte(6),
    fling=data:byte(7),gift=data:byte(8),type=data:byte(9)%32}
end

-- The type of each plate, from HOLD_EFFECT_ARCEUS_FIRE (126) on. Arceus has
-- the type of the one it holds.
Holding.plates={10,11,13,12,15,1,3,4,2,14,6,5,7,16,17,8}
-- What goes into mon.holds for an item.
function Holding.record(cart,id)
  local item=id and id>0 and Holding.data(cart,id) or nil
  return item and {id=id,effect=item.effect,amount=item.amount} or nil,item
end
function Holding.hold(cart,mon,id)
  local item
  mon.holds,item=Holding.record(cart,id)
  if mon.species==493 then
    local kind=item and Holding.plates[item.effect-125] or 0
    mon.primary,mon.secondary=kind,kind
  end
end

-- Whether mon gets anything out of an item.
function Holding.able(mon)
  return not (mon.volatile and mon.volatile.embargo) and Abilities.of(mon)~=Abilities.KLUTZ
end
-- The same for what mon holds, if it is able to use it.
function Holding.works(cart,battle,mon)
  return Holding.able(mon) and Holding.data(cart,Holding.of(battle,mon)) or nil
end
-- What mon holds and can use (GetBattlerHeldItemEffect), and how strong that
-- is if it has the effect of that number.
function Holding.held(mon) return mon.holds and Holding.able(mon) and DSHooks.held(mon,mon.holds) or nil end
function Holding.has(mon,effect)
  local held=mon.holds and Holding.able(mon) and DSHooks.held(mon,mon.holds,effect)
  return held and held.effect==effect and held.amount or nil
end

-- The three Choice items hold their owner to the first move it uses. Returns
-- the key of that move for as long as they do.
local choices={[55]=true,[115]=true,[125]=true}
function Holding.locked(mon)
  local held,key=Holding.held(mon),mon.volatile.bound
  if not key or not held or not choices[held.effect] then return nil end
  for _,mv in ipairs(mon.moves or {}) do if mv.key==key then return key,mv end end
end
function Holding.bind(mon,move)
  local held=Holding.held(mon)
  if not held or not choices[held.effect] then mon.volatile.bound=nil
  elseif move.key then mon.volatile.bound=move.key end
end

local function set(cart,battle,mon,id)
  if Holding.knocked(battle,mon) then mon.volatile.stray=id
  else keeper(battle,mon).item=id end
  Holding.hold(cart,mon,id)
end

function Holding.take(cart,battle,mon)
  local id=Holding.of(battle,mon)
  if id then set(cart,battle,mon,nil) end
  return id
end
function Holding.give(cart,battle,mon,id) set(cart,battle,mon,id) end

-- Used up, so that Recycle can find it again.
function Holding.spend(cart,battle,mon)
  local id=Holding.take(cart,battle,mon)
  Holding.remember(battle,mon,id)
  return id
end
function Holding.remember(battle,mon,id)
  if not battle or not id then return end
  local _,place=keeper(battle,mon)
  battle.spent=battle.spent or {}
  battle.spent[place]=id
end
function Holding.recall(battle,mon)
  if not battle or not battle.spent then return nil end
  local _,place=keeper(battle,mon)
  local id=battle.spent[place]
  battle.spent[place]=nil
  return id
end

function Holding.knock(battle,mon)
  if battle then
    battle.knocked=battle.knocked or {}
    battle.knocked[keeper(battle,mon)]=true
    if mon.volatile then mon.volatile.stray=nil end
  else mon.item=nil end
  Holding.hold(nil,mon,nil)
end

-- Letters, and what a Pokémon can't part with.
function Holding.fixed(mon,id)
  return id==GRISEOUS_ORB or Abilities.of(mon)==Abilities.MULTITYPE or id~=nil and id>=137 and id<=148
end

function Holding.name(cart,id) return cart and Inventory.name(cart,id) or "Item "..id end

return Holding
