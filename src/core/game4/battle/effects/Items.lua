-- Moves that take, give, throw or use up held items.
local ItemList = require("src.core.game4.ItemList")
local Abilities = require("src.core.game4.battle.Abilities")
local HeldItems = require("src.core.game4.battle.HeldItems")
local Holding = require("src.core.game4.battle.Holding")
local Wards = require("src.core.game4.battle.Wards")
local Words = require("src.core.game4.battle.Words")

local min = math.min

local function sticks(a) return Abilities.of(a.target,a.user)==Abilities.STICKY_HOLD end
local function kept(a) return "No effect.",714,a.target end

-- A wild Pokémon or a trainer's never takes anything from the player.
-- src/battle/battle_command.c:3096
local function mayTake(a)
  return not a.battle or a.battle.duel or a.battle:isAlly(a.user)
end

-- Thief and Covet, when the user's hands are empty.
local function steal(a)
  local user,target,battle,cart=a.user,a.target,a.battle,a.opts.cart
  local id=Holding.of(battle,target)
  if Wards.covers(target) or not mayTake(a) or not id or Holding.knocked(battle,user) or target.volatile.hurried
      or Abilities.of(user)==Abilities.MULTITYPE or id==112 or Abilities.of(target)==Abilities.MULTITYPE then return end
  if sticks(a) then return kept(a) end
  if Holding.of(battle,user) or Holding.fixed(target,id) then return end
  Holding.take(cart,battle,target)
  Holding.give(cart,battle,user,id)
  return user.name.." stole "..target.name.."'s item!",
    {id=401,of={user,target},names={user.name,target.name,Holding.name(cart,id)}},user
end

-- Trick and Switcheroo.
local function trade(a)
  local user,target,battle,cart=a.user,a.target,a.battle,a.opts.cart
  local mine,theirs=Holding.of(battle,user),Holding.of(battle,target)
  if not mayTake(a) or Wards.covers(target) or not mine and not theirs or target.volatile.hurried
      or Holding.knocked(battle,user) or Holding.knocked(battle,target)
      or Holding.fixed(user,mine) or Holding.fixed(target,theirs) then return "Failed.",796 end
  if sticks(a) then return kept(a) end
  Holding.take(cart,battle,user)
  Holding.take(cart,battle,target)
  Holding.give(cart,battle,user,theirs)
  Holding.give(cart,battle,target,mine)
  local lines={{user.name.." switched items with its target!",510,user}}
  for _,row in ipairs({{user,theirs},{target,mine}}) do
    local mon,id=row[1],row[2]
    if id then
      lines[#lines+1]={mon.name.." obtained an item.",{id=513,of=mon,names={mon.name,Holding.name(cart,id)}},mon}
    end
  end
  return Words.several(lines)
end

local function recycle(a)
  local battle,cart=a.battle,a.opts.cart
  if Holding.of(battle,a.user) then return "Failed.",796 end
  local id=Holding.recall(battle,a.user)
  if not id then return "Failed.",796 end
  Holding.give(cart,battle,a.user,id)
  return a.user.name.." found its item!",{id=589,of=a.user,names={a.user.name,Holding.name(cart,id)}},a.user
end

local function knock(a)
  local user,target,battle=a.user,a.target,a.battle
  local id=Holding.of(battle,target)
  if Wards.covers(target) or not id or id==112 or Abilities.of(target)==Abilities.MULTITYPE then return end
  if sticks(a) then return kept(a) end
  Holding.knock(battle,target)
  return user.name.." knocked off "..target.name.."'s item!",
    {id=552,of={user,target},names={user.name,target.name,Holding.name(a.opts.cart,id)}},user
end

-- Pluck and Bug Bite.
local function pluck(a)
  local user,target,battle,cart=a.user,a.target,a.battle,a.opts.cart
  local id=Holding.of(battle,target)
  if not id then return end
  if sticks(a) then return kept(a) end
  local data,kind=Holding.data(cart,id),ItemList.base(id)
  if Wards.covers(target) or kind<149 or kind>212 or target.volatile.hurried=="berry" then return end
  Holding.spend(cart,battle,target)
  a.say(user.name.." stole and ate a Berry!",{id=1141,of=user,names={user.name,Holding.name(cart,id)}},user)
  if Holding.able(user) and user.hp>0 then HeldItems.feel(a,user,id,data.eaten,data.amount) end
end

local function naturalGift(a)
  local item=Holding.works(a.opts.cart,a.battle,a.user)
  if not item or item.gift==0 then return "Failed.",796 end
  a.move=setmetatable({power=item.gift,type=item.type},{__index=a.move})
  Holding.spend(a.opts.cart,a.battle,a.user)
end

-- A White Herb and a Leppa Berry already help the target before it is hit,
-- and even if it isn't (TryFling). Returns what is said about that afterwards.
local early={[24]=function(target)
  local low
  for stat,stage in pairs(target.stages) do if stage<0 then target.stages[stat],low=0,true end end
  return low and {905}
end,[6]=function(target,amount)
  local best,most=nil,0
  for _,mv in ipairs(target.moves or {}) do
    local missing=mv.key and (mv.maxPP or 0)-(target.pp[mv.key] or 0) or 0
    if missing>most then best,most=mv,missing end
  end
  if not best then return end
  target.pp[best.key]=min(best.maxPP,target.pp[best.key]+amount)
  return {902,best.name}
end}

-- Only an Embargo keeps the user from throwing something, Klutz doesn't.
local fling={before=function(a)
  local user,cart=a.user,a.opts.cart
  local id=Holding.of(a.battle,user)
  local item=not user.volatile.embargo and Holding.data(cart,id)
  if not item or item.fling==0 or id==112 or Abilities.of(user)==Abilities.MULTITYPE then return "Failed.",796 end
  a.move=setmetatable({power=item.fling},{__index=a.move})
  a.flung={id=id,kind=item.flung,amount=item.amount}
  if early[item.flung] then a.flung.done=early[item.flung](a.target,item.amount) or {} end
  a.say(user.name.." flung its item!",{id=1144,of=user,names={user.name,Holding.name(cart,id)}},user)
  Holding.spend(cart,a.battle,user)
end,hit=function(a)
  local target,flung=a.target,a.flung
  if target.hp<=0 or Wards.covers(target) or target.volatile.embargo then return end
  local done=flung.done
  if done then
    if done[1] then
      a.say("",{id=done[1],of=target,names={target.name,Holding.name(a.opts.cart,flung.id),done[2]}},target)
    end
    return
  end
  HeldItems.feel(a,target,flung.id,flung.kind,flung.amount,"thrown")
end}

return {
  [105]={hit=steal},
  [177]={status=trade},
  [184]={status=recycle},
  [188]={hit=knock},
  [222]={before=naturalGift},
  [224]={hit=pluck},
  [233]=fling,
}
