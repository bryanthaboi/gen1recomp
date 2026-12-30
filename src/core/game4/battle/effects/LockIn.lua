-- Moves that carry on by themselves, and Rage.
local Carry = require("src.core.game4.battle.Carry")

-- Outrage and Uproar go on after a miss, but not when they can't touch the
-- target. start(a) sets them off with the first hit.
local function goesOn(kind,start)
  return {before=function(a)
    a.kept=Carry.kind(a.user)==kind and a.user.volatile.rolling or nil
  end,miss=function(a)
    if a.multiple~=0 then a.user.volatile.rolling=a.kept end
  end,hit=function(a)
    if not a.kept then return start(a) end
  end}
end

-- Bide waits for two turns and gives back twice what it took.
local bide={before=function(a)
  local user,volatile=a.user,a.user.volatile
  local rolling=volatile.rolling
  if not rolling or rolling.kind~="bide" then
    volatile.rolling={kind="bide",turn=1,left=2,stored=0,move=a.move}
    return "",{lines={}}
  end
  rolling.left=rolling.left-1
  if rolling.left>0 then
    return user.name.." is storing energy!",{id=332,names=user.name,of=user,instead=true}
  end
  volatile.rolling=nil
  -- The energy comes out instead of "used Bide".
  a.instead=true
  a.say(user.name.." unleashed energy!",335,user)
  if rolling.stored<=0 then return "Failed.",796 end
  a.stored=rolling.stored
end,damage=function(a) return 2*a.stored end,silent=true}

return {
  [26]=bide,
  [27]=goesOn("rampage",function(a)
    a.user.volatile.rolling={kind="rampage",turn=1,left=a.random(2)+1,move=a.move}
  end),
  [81]={hit=function(a) a.user.volatile.rage=true end}, -- also against a substitute
  [117]={power=function(a,power) -- Rollout and Ice Ball, five hits at most
    local volatile=a.user.volatile
    local turn=volatile.rolling and volatile.rolling.turn+1 or 1
    volatile.rolling=turn<5 and {turn=turn,move=a.move} or nil
    return power*2^(turn-1)*(volatile.curled and 2 or 1)
  end},
  [119]={cuts=true,power=function(a,power) -- Fury Cutter
    local volatile=a.user.volatile
    volatile.cuts=math.min(5,(volatile.cuts or 0)+1)
    return power*2^(volatile.cuts-1)
  end,miss=function(a) a.user.volatile.cuts=nil end},
  [159]=goesOn("uproar",function(a)
    a.user.volatile.rolling={kind="uproar",turn=1,left=a.random(4)+2,move=a.move}
    Carry.roar(a)
    return a.user.name.." caused an uproar!",308,a.user
  end),
}
