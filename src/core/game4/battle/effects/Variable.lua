-- Attacks whose power, type or damage depends on something else.
local Ailments = require("src.core.game4.battle.Ailments")
local Carry = require("src.core.game4.battle.Carry")
local Damage = require("src.core.game4.battle.Damage")
local Holding = require("src.core.game4.battle.Holding")
local Stats = require("src.core.game4.battle.Stats")
local Wards = require("src.core.game4.battle.Wards")
local Words = require("src.core.game4.battle.Words")
local floor, max, min = math.floor, math.max, math.min

-- The same move with another type or power.
local function turned(a,change) a.move=setmetatable(change,{__index=a.move}) end

local function record(a,mon)
  local side,slot=nil,nil
  if a.battle then side,slot=a.battle:position(mon) end
  return side==1 and a.battle:recordAt(side,slot) or nil
end

-- A trainer's Pokémon are as friendly as can be, or not at all if they know
-- Frustration. Others start out the way their species does.
local function friendship(a)
  local user,own=a.user,record(a,a.user)
  if a.battle and a.battle.duel then return user.friendship end
  if own and own.friendship then return own.friendship end
  if not own and a.battle and a.battle.trainer then
    for _,mv in ipairs(user.moves) do if mv.id==218 then return 0 end end
    return 255
  end
  return a.opts.cart and a.opts.cart:member("a/0/0/2",user.species):byte(19) or 70
end

-- How full the HP bar would be if it were 64 pixels long.
local flails={{1,200},{5,150},{12,100},{21,80},{42,40},{64,20}}
local function flail(a)
  local pixels=max(1,floor(a.user.hp*64/a.user.maxHp))
  for _,row in ipairs(flails) do if pixels<=row[1] then return row[2] end end
end

-- Hidden Power reads the lowest bits of the six IVs for its type and the ones
-- above them for its power.
local function hidden(a)
  local ivs,type_,power=a.user.ivs or a.user.iv,0,0
  for i=1,6 do
    local iv=type(ivs)=="table" and (ivs[i] or 15) or tonumber(ivs) or 15
    type_=type_+iv%2*2^(i-1)
    power=power+floor(iv/2)%2*2^(i-1)
  end
  type_=floor(type_*15/63)+1
  turned(a,{type=type_>=9 and type_+1 or type_,power=floor(power*40/63)+30})
end

local cards={[0]=200,80,60,50,40} -- Trump Card by the PP left

local function raised(mon)
  local count=0
  for _,stage in pairs(mon.stages) do count=count+max(0,stage) end
  return count
end

local function speed(a,mon) return a.battle and a.battle:_speed(mon) or Stats.stat(mon,"speed") end

local function healthy(a) return max(1,floor(a.move.power*a.user.hp/a.user.maxHp)) end

-- Twice as strong against a condition, which the hit ends.
local function rouse(status,id,words)
  return {power=function(a,power)
    return a.target.status==status and not Wards.covers(a.target) and power*2 or power
  end,after=function(a)
    if a.target.status~=status then return end
    Ailments.cure(a.target)
    return a.target.name..words,id,a.target
  end}
end

-- Present is an attack or makes the target better. A Pokémon it can't hurt
-- can still be healed.
local present={before=function(a)
  local roll=a.random(256)-1
  a.gift=roll<102 and 40 or roll<178 and 80 or roll<204 and 120 or nil
  if not a.gift then turned(a,{type=-1}) end
end,power=function(a)
  if a.gift then return a.gift end
  local target=a.target
  if target.volatile.healBlock then
    return false,target.name.." was prevented from healing.",
      {id=1054,of=target,names={target.name,Words.moveName(a.opts.cart,377)}},target
  end
  if target.hp>=target.maxHp then return false,target.name.."'s HP is full!",187,target end
  target.hp=min(target.maxHp,target.hp+max(1,floor(target.maxHp/4)))
  return false,target.name.." regained health!",184,target
end}

local sick={poison=true,toxic=true,burn=true,paralyze=true}

return {
  [40]={damage=function(a) return max(1,floor(a.target.hp/2)) end,silent=true}, -- Super Fang
  [41]={damage=function() return 40 end,silent=true},
  [87]={damage=function(a) return a.user.level end},
  [88]={damage=function(a) return max(1,floor(a.user.level*(a.random(11)+4)/10)) end,silent=true}, -- Psywave
  [99]={power=flail}, -- Flail and Reversal
  [101]={spares=true}, -- False Swipe
  [121]={power=function(a) return max(1,floor(friendship(a)*10/25)) end}, -- Return
  [122]=present,
  [123]={power=function(a) return max(1,floor((255-friendship(a))*10/25)) end}, -- Frustration
  [126]={power=function(a) -- Magnitude is rolled once for everyone it hits
    local power=a.opts.magnitudePower
    if not power then power,a.size=Damage.magnitude(a.random) end
    return Carry.deep(a,power)
  end},
  [130]={damage=function() return 20 end,silent=true},
  [135]={before=hidden},
  [147]={power=Carry.deep}, -- Earthquake
  [149]={power=Carry.deep}, -- Gust
  [169]={power=function(a,power) return sick[a.user.status] and power*2 or power end}, -- Facade
  [171]=rouse("paralyze",136," was healed of paralysis!"), -- SmellingSalt
  [189]={before=function(a) -- Endeavor
    if a.target.hp<=a.user.hp then return "Failed.",796 end
  end,damage=function(a) return a.target.hp-a.user.hp end,silent=true},
  [190]={power=healthy}, -- Eruption and Water Spout
  [196]={power=function(a) return Damage.byWeight(a.target) end},
  [217]=rouse("sleep",302," woke up!"), -- Wake-Up Slap
  [219]={power=function(a) -- Gyro Ball
    return min(150,1+floor(25*speed(a,a.target)/max(1,speed(a,a.user))))
  end},
  [221]={power=function(a,power) return a.target.hp*2<=a.target.maxHp and power*2 or power end}, -- Brine
  [230]={power=function(a,power) -- Payback, once the target has had its turn
    return a.battle and not a.target.volatile.pending and power*2 or power
  end},
  [231]={power=function(a,power) return a.target.volatile.hurt and power*2 or power end},
  [235]={power=function(a) return cards[min(4,a.user.pp[a.move.key] or 0)] end}, -- Trump Card
  [237]={power=function(a) return 1+floor(120*a.target.hp/a.target.maxHp) end}, -- Wring Out
  [245]={power=function(a) return min(200,60+20*raised(a.target)) end}, -- Punishment
  [257]={power=Carry.deep}, -- Surf
  [268]={before=function(a) -- Judgment takes the type of the plate
    local item=Holding.works(a.opts.cart,a.battle,a.user)
    local kind=item and Holding.plates[item.effect-125]
    if kind then turned(a,{type=kind}) end
  end},
}
