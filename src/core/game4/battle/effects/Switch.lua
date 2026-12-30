-- Moves that take a Pokémon out of the battle. The battle itself carries out
-- "force" and "teleport", and what user.volatile.pivoting asks for.
local Abilities = require("src.core.game4.battle.Abilities")

-- Roar and Whirlwind can fail against a higher-level target.
local function drivesOff(a)
  local user,target=a.user,a.target
  if user.level>=target.level then return true end
  return math.floor((a.random(256)-1)*(user.level+target.level)/256)+1>math.floor(target.level/4)
end

-- With a partner nobody gets away from two wild ones.
local function stay(a)
  return a.battle~=nil and a.battle.partner~=nil and not a.battle.trainer
end

return {
  [127]={status=function(a) -- Baton Pass; Carry.pass says what the next one gets
    if not a.battle or not a.battle:_hasReserve(a.user) then return "Failed.",796 end
    a.user.volatile.pivoting,a.user.volatile.passing=true,true
    return "",{lines={}}
  end},
  [28]={status=function(a)
    if Abilities.of(a.target,a.user)==Abilities.SUCTION_CUPS then return "No effect.",659,a.target end
    if a.target.volatile.rooted then return "Rooted.",542,a.target end
    return "Forced out.",not stay(a) and drivesOff(a) and "force" or 796
  end},
  [153]={status=function(a)
    -- What keeps it from running away keeps it here too.
    local foes=a.battle and a.battle:mons(a.battle:isAlly(a.user) and 2 or 1) or {a.target}
    if a.opts.trainer or stay(a) or require("src.core.game4.battle.Rules").trappedBy(a.user,foes,true) then
      return "Failed.",796
    end
    return "Fled from battle.","teleport",a.user
  end},
  [228]={hit=function(a) -- U-turn, also off a substitute
    if a.user.hp>0 and a.battle and a.battle:_canPivot(a.user) then a.user.volatile.pivoting=true end
  end},
}
