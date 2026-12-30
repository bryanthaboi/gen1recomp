-- What shields a whole side for a few turns: turns left, in that side's state.
local Holding = require("src.core.game4.battle.Holding")

local function raise(key,turns,words,id,clay)
  return {status=function(a)
    local state=a.battle and a.battle:sideOf(a.user).state
    if state then
      if (state[key] or 0)>0 then return "Failed.",796 end
      state[key]=turns+(clay and Holding.has(a.user,97) or 0) -- Light Clay
    end
    local own=not a.battle or a.battle:isAlly(a.user)
    return words,{id=id+(own and 0 or 1),names=a.move.name},a.user
  end}
end

-- Reflect and Light Screen name the move, and say "slightly" while two share it.
local function screen(key,words,id)
  local entry=raise(key,5,words,id,true)
  local plain=entry.status
  function entry.status(a)
    local text,line,mon=plain(a)
    if type(line)=="table" and a.opts.partner then line.id=line.id+2 end
    return text,line,mon
  end
  return entry
end

return {
  [35]=screen("lightScreen","Sp. Def rose.",190),
  [46]=raise("mist",5,"Shrouded in mist!",271),
  [65]=screen("reflect","Defense rose.",194),
  [124]=raise("safeguard",5,"Shielded from status.",198),
  [186]={reaches=function(a) -- Brick Break, even on someone it can't hurt
    local state=a.battle and a.battle:sideOf(a.target).state
    if state and ((state.reflect or 0)>0 or (state.lightScreen or 0)>0) then
      state.reflect,state.lightScreen,a.broke=nil,nil,true
      a.say("It shattered the barrier!",606)
    end
  end},
  [225]=raise("tailwind",3,"The tailwind blew!",1230),
  [240]=raise("luckyChant",5,"Shielded from critical hits!",1241),
}
