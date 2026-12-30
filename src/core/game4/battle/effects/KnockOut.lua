-- One-hit moves. Their chance only depends on the two levels.
local Abilities = require("src.core.game4.battle.Abilities")
local Types = require("src.core.game4.battle.Types")
local Wards = require("src.core.game4.battle.Wards")
local Words = require("src.core.game4.battle.Words")

return {
  [38]={silent=true,accuracy=function(a)
    local user,target=a.user,a.target
    if Types.multiplier(a.move.type,target,user)==0 then return 0 end
    if Abilities.of(target,user)==Abilities.STURDY then
      return false,target.name.." was protected!",Words.ability(a.opts.cart,625,target),target
    end
    if user.level<target.level then return false,target.name.." is unaffected!",342,target end
    if Abilities.certain(a) or a.random(100)<=user.level-target.level+a.move.accuracy then return 0 end
    return false,"Missed!",12,user
  end,damage=function(a) return a.target.maxHp end,hit=function(a)
    if a.target.hp<=0 or Wards.covers(a.target) then return "It's a one-hit KO!",775 end
  end},
}
