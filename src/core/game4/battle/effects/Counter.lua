-- Attacks that answer what the other Pokémon does this turn, and moves that
-- wait for one of others.
local Carry = require("src.core.game4.battle.Carry")

-- Gives back what was taken. Carry.culprit says who gets it.
local function back(kind,times)
  return {before=function(a)
    local blow=Carry.taken(a.user,kind,a.battle)
    if not blow then return "Failed.",796 end
    a.due=math.floor(blow.amount*times)
  end,damage=function(a) return a.due end,silent=true}
end

-- Me First and the two below need someone who has yet to move.
local function someoneLeft(a)
  if not a.battle then return a.target.volatile.pending~=nil end
  for _,action in ipairs(a.battle.actions) do
    if action.move and action.user~=a.user and action.user.hp>0 then return true end
  end
  return false
end

local function wait(key,id,words)
  return {status=function(a)
    if not someoneLeft(a) then return "Failed.",796 end
    a.user.volatile[key]=true
    return a.user.name..words,id,a.user
  end}
end

return {
  [89]=back("physical",2), -- Counter
  [128]={power=function(a,power) return a.opts.switching and power*2 or power end}, -- Pursuit
  [144]=back("special",2), -- Mirror Coat
  [183]=wait("coated",571," shrouded itself with Magic Coat!"),
  [185]={power=function(a,power) -- Revenge and Avalanche
    local struck=a.user.volatile.struck
    return struck and struck[a.target] and power*2 or power
  end},
  [195]=wait("snatching",577," waits for a target to make a move!"),
  [227]=back("last",1.5), -- Metal Burst
  [248]={fails=function(a) -- Sucker Punch, unless the target is about to attack
    local target=a.target
    local pending=target.volatile.pending
    for _,mv in ipairs(pending and target.volatile.encore and target.moves or {}) do
      if mv.key==target.volatile.encore then pending=mv end
    end
    return not pending or pending.power==0
  end},
}
