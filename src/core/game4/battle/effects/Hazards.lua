-- What is laid out on one side of the field, in that side's state.
local Words = require("src.core.game4.battle.Words")

local function lay(key,most,words,id)
  return {status=function(a)
    local battle=a.battle
    if battle then
      local state=battle:sideAgainst(a.user).state
      if (state[key] or 0)>=most then return "Failed.",796 end
      state[key]=(state[key] or 0)+1
    end
    return words,{id=battle and battle:isAlly(a.user) and id+1 or id}
  end}
end

-- Clears keys from state, with a message for each.
local function sweep(a,state,rows,id)
  local lines={}
  for _,row in ipairs(rows) do
    if (state[row[1]] or 0)>0 then
      state[row[1]]=row[1]=="spikes" and 0 or nil
      lines[#lines+1]={a.user.name.." blew it away!",Words.move(a.opts.cart,id,a.user,row[2]),a.user}
    end
  end
  return lines
end

local hazards={{"spikes",191},{"toxicSpikes",390},{"stealthRock",446}}
local shields={{"reflect",115},{"lightScreen",113},{"mist",54},{"safeguard",219}}

return {
  [112]=lay("spikes",3,"Spikes scattered.",427),
  [129]={hit=function(a) -- Rapid Spin
    local user=a.user
    local volatile,lines=user.volatile,{}
    if volatile.wrap then
      lines[1]={user.name.." got free!",{id=459,of={user,a.target},
        names={user.name,a.target.name,Words.moveName(a.opts.cart,volatile.wrapMove or 35)}},user}
      volatile.wrap,volatile.wrapMove,volatile.wrapper=nil,nil,nil
    end
    if volatile.seeded then
      volatile.seeded=nil
      lines[#lines+1]={user.name.." blew it away!",Words.move(a.opts.cart,466,user,73),user}
    end
    for _,line in ipairs(sweep(a,a.battle and a.battle:sideOf(user).state or {},hazards,466)) do
      lines[#lines+1]=line
    end
    if #lines>0 then a.line={Words.several(lines)} end
  end},
  [249]=lay("toxicSpikes",2,"Poison spikes scattered.",1063),
  [258]={status=function(a) -- Defog
    local lines={{require("src.core.game4.battle.effects.Stages")[24].status(a)}}
    local state=a.battle and a.battle:sideOf(a.target).state or {}
    for _,rows in ipairs({shields,hazards}) do
      for _,line in ipairs(sweep(a,state,rows,1042)) do lines[#lines+1]=line end
    end
    if a.battle and a.battle.weather=="fog" then
      a.battle.weather,a.battle.field.weatherTurns=nil,nil
      lines[#lines+1]={"The fog cleared.",{id=1045,names={a.user.name,a.move.name},of=a.user},a.user}
    end
    return Words.several(lines)
  end},
  [266]=lay("stealthRock",1,"Pointed stones float in the air.",1077),
}
