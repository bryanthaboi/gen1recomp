-- Attacks that heal or hurt their user.
local Abilities = require("src.core.game4.battle.Abilities")
local Ailments = require("src.core.game4.battle.Ailments")
local Damage = require("src.core.game4.battle.Damage")
local Holding = require("src.core.game4.battle.Holding")
local Types = require("src.core.game4.battle.Types")
local Words = require("src.core.game4.battle.Words")
local floor, max, min = math.floor, math.max, math.min

local function lose(mon,amount) mon.hp=max(0,mon.hp-max(1,floor(amount))) end
-- Half of the damage, and more with a Big Root.
local function drained(a)
  local half,root=max(1,floor(a.damage/2)),Holding.has(a.user,124)
  return root and floor(half*(100+root)/100) or half
end
-- Heal Block keeps the HP from its user.
local function drain(a,words,id)
  local user=a.user
  if user.volatile.healBlock then
    return user.name.." was prevented from healing.",Words.move(a.opts.cart,1054,user,377),user
  end
  user.hp=min(user.maxHp,user.hp+drained(a))
  return a.target.name..words,id,a.target
end

local function reckless(a,power)
  return Abilities.of(a.user)==Abilities.RECKLESS and floor(power*12/10) or power
end

-- An attack that costs its user a part of the damage. after can follow.
local function recoil(part,after,thaws)
  return {power=reckless,after=after,thaws=thaws,hit=function(a)
    local ability=Abilities.of(a.user)
    if ability==Abilities.ROCK_HEAD or ability==Abilities.MAGIC_GUARD then return end
    lose(a.user,a.damage/part)
    return a.user.name.." is hit with recoil!",279,a.user
  end}
end

return {
  [3]={hit=function(a)
    if Abilities.of(a.target)==Abilities.LIQUID_OOZE then
      if Abilities.of(a.user)==Abilities.MAGIC_GUARD then return end
      lose(a.user,drained(a))
      return "It sucked up the liquid ooze!",720
    end
    return drain(a," had its energy drained!",82)
  end},
  [8]={ -- Dream Eater
    accuracy=function(a,value)
      if a.target.status~="sleep" or a.target.volatile.substitute then return false,a.target.name.." wasn't affected!",60,a.target end
      return value
    end,
    hit=function(a) return drain(a,"'s dream was eaten!",139) end,
  },
  -- Jump Kick and Hi Jump Kick. A miss costs half of what the kick would have
  -- done, at most half of the target's HP, and just that against a Ghost.
  [45]={power=reckless,miss=function(a)
    local user,most=a.user,floor(a.target.maxHp/2)
    if Abilities.of(user)==Abilities.MAGIC_GUARD then return end
    local dealt=0
    if Types.multiplier(a.move.type,a.target,user)>0 then
      Damage.ready(a)
      dealt=Damage.roll(a)
    end
    lose(user,dealt>0 and min(most,floor(dealt/2)) or most)
    a.say(user.name.." kept going and crashed!",268,user)
  end},
  [48]=recoil(4),
  [198]=recoil(3),
  [253]=recoil(3,function(a) return Ailments.give(a,"burn") end,true), -- Flare Blitz
  [262]=recoil(3,function(a) return Ailments.give(a,"paralyze") end), -- Volt Tackle
  [269]=recoil(2),
}
