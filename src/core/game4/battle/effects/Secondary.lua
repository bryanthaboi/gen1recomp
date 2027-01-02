-- Attacks that may also make the target sick, flinch, confused or weaker, or
-- that change the stats of their user.
local Abilities = require("src.core.game4.battle.Abilities")
local Ailments = require("src.core.game4.battle.Ailments")
local Carry = require("src.core.game4.battle.Carry")
local Chatot = require("src.core.game4.Chatot")
local Stats = require("src.core.game4.battle.Stats")

local function sick(kind)
  return function(a) return Ailments.give(a,kind) end
end

local function freeze(a)
  if a.weather~="sun" then return Ailments.give(a,"freeze") end
end

local function toxic(a)
  return Ailments.give(a,"toxic")
end

local function flinch(a)
  if Abilities.of(a.target,a.user)~=Abilities.INNER_FOCUS then a.target.volatile.flinch=true end
end

local function lower(stat,by)
  return function(a)
    if Stats.boost(a.target,stat,-(by or 1),a.user) then return "",by==2 and 765 or 762,a.target,stat end
  end
end

-- Changes to the user itself: {stat,stages} for each. Nothing keeps them
-- off, and a stat at its limit says nothing.
local function change(...)
  local list={...}
  return function(a)
    local stages=a.user.stages
    for _,row in ipairs(list) do
      local stat,by=row[1],row[2]
      local old=stages[stat] or 0
      stages[stat]=math.min(6,math.max(-6,old+by))
      if stages[stat]~=old then
        a.say("",by>1 and 753 or by>0 and 750 or by<-1 and 765 or 762,a.user,stat)
      end
    end
  end
end

local function confuse(a)
  if Ailments.steady(a.target,a.user) then return end
  a.target.volatile.confused=a.random(4)+1
  return "",156,a.target
end

-- The elemental fangs roll for the condition and for the flinch.
-- BtlCmd_CheckChatterActivation: 1, 11 or 31 in a hundred.
local function chatter(a)
  local battle=a.battle
  local mine=battle and battle.player and Chatot.own(battle,a.user)
  return mine and Chatot.chance(battle.player.chatot) or 0
end
local function fang(give)
  local function comes(a)
    return a.comesUp() and a.target.hp>0 and Abilities.of(a.target,a.user)~=Abilities.SHIELD_DUST
  end
  return {hit=function(a)
    if comes(a) then a.say(give(a)) end
    if comes(a) then flinch(a) end
  end}
end

local burn,paralyze=sick("burn"),sick("paralyze")

-- Secret Power by the ground fought on (sSecretPowerEffectTable), plain first.
local grounds={[0]=lower("accuracy"),lower("accuracy"),sick("sleep"),sick("sleep"),flinch,flinch,freeze,
  lower("attack"),freeze,paralyze,lower("speed"),lower("evasion"),paralyze}

return {
  [2]={after=sick("poison")},
  [4]={after=burn},
  [5]={after=freeze},
  [6]={after=paralyze},
  [31]={after=flinch},
  [36]={after=function(a) return ({burn,freeze,paralyze})[a.random(3)](a) end}, -- Tri Attack
  [68]={after=lower("attack")},
  [69]={after=lower("defense")},
  [70]={after=lower("speed")},
  [71]={after=lower("specialAttack")},
  [72]={after=lower("specialDefense")},
  [73]={after=lower("accuracy")},
  [76]={after=confuse},
  [125]={after=burn,thaws=true},
  [138]={own=change({"defense",1})},
  [139]={own=change({"attack",1})},
  [140]={own=change({"attack",1},{"defense",1},{"speed",1},{"specialAttack",1},{"specialDefense",1})},
  [146]={after=flinch,power=Carry.deep}, -- Twister
  [150]={after=flinch,power=function(a,power) -- Stomp
    return a.target.volatile.minimized and power*2 or power
  end},
  [182]={hit=change({"attack",-1},{"defense",-1})}, -- Superpower
  [197]={after=function(a) return grounds[math.min(12,a.battle and a.battle.terrain or 0)](a) end},
  [200]={after=burn,critical=true},
  [202]={after=toxic}, -- Poison Fang
  [204]={own=change({"specialAttack",-2})},
  [209]={after=sick("poison"),critical=true},
  [218]={hit=change({"speed",-1})}, -- Hammer Arm
  [229]={hit=change({"defense",-1},{"specialDefense",-1})}, -- Close Combat
  [260]={after=freeze,accuracy=function(a,value) return a.weather=="hail" and 0 or value end}, -- Blizzard
  -- Chatter depends on how loud the recorded cry is. Without a recording it
  -- confuses once in a hundred, and only for Chatot.
  [267]={hit=function(a)
    if a.user.species==441 and not a.user.volatile.original and a.target.hp>0 and a.random(100)<=1+chatter(a)
        and Abilities.of(a.target,a.user)~=Abilities.SHIELD_DUST then return confuse(a) end
  end},
  [271]={after=lower("specialDefense",2)},
  [273]=fang(burn),
  [274]=fang(freeze),
  [275]=fang(paralyze),
  [276]={own=change({"specialAttack",1})},
}
