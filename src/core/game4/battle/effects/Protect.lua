-- Moves that shield their user for one turn, Substitute, and Focus Punch,
-- which nothing shields.
local Wards = require("src.core.game4.battle.Wards")

-- Nobody else has anything left to do this turn.
local function last(a)
  if not a.battle then return false end
  for _,action in ipairs(a.battle.actions) do
    local actor=action.user
    if (action.move or action.kind and action.kind~="residual") and not (actor and actor.hp<=0) then return false end
  end
  return true
end

-- Protect, Detect and Endure share a count. Each use in a row is half as
-- likely to work as the one before, down to one in eight.
local function guard(key,id)
  return function(a)
    local volatile=a.user.volatile
    local chain=volatile.protectChain or 0
    if (chain==0 or a.random(2^math.min(chain,3))==1) and not last(a) then
      volatile[key],volatile.protectChain=true,chain+1
      return a.user.name..(id==282 and " protected itself!" or " braced itself!"),id,a.user
    end
    volatile.protectChain=nil
    return "Failed.",796
  end
end

return {
  [79]={status=function(a) -- Substitute
    local user=a.user
    if user.volatile.substitute then return user.name.." already has a substitute!",351,user end
    if not Wards.raise(user) then return "It was too weak to make a substitute!",819 end
    return user.name.." made a substitute!",348,user
  end},
  [111]={chain=true,status=guard("protected",282)},
  [116]={chain=true,status=guard("enduring",442)},
  [170]={before=function(a) -- Focus Punch; Upkeep:_tighten starts it
    if a.user.volatile.hurt then
      return a.user.name.." lost its focus!",{id=600,names=a.user.name,of=a.user,instead=true}
    end
  end},
  [172]={status=function(a) -- Follow Me
    a.user.volatile.followed=true
    return a.user.name.." became the center of attention!",484,a.user
  end},
  [223]={before=function(a) -- Feint
    if not a.target.volatile.protected then return "Failed.",796 end
    a.target.volatile.protected=nil
  end,hit=function(a)
    a.line={a.target.name.." fell for the feint!",1048,a.target}
  end},
}
