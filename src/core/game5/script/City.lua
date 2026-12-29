-- Overlay 20's commands for the residents of Black City. Member 0 entry 2
-- runs for each resident and member 10 owns the market.
local BlackCity=require("src.core.game5.field.BlackCity")
local City={}

local function state(s)
  local services=s.g.player.services
  return assert(services and services.city,BlackCity.missing)
end

local function current(s)
  return assert(BlackCity.find(state(s),s.object and s.object.id or 0),"missing city resident")
end

-- 0x02186d48
local queries={
  [0]=function(s) return BlackCity.person(s.g.cart,current(s).id).trainer end,
  function(s) return current(s).stay<=20 and 1 or 0 end,
  [3]=function(s) return #state(s).residents end,
  [4]=function(s) return state(s).wins end,
  [5]=function(s) return state(s).goal end,
  [6]=function(s) return #state(s).residents>0 and 1 or 0 end,
  [10]=function(s) return current(s).flags%2 end,
  [11]=function(s) return assert(s.object,"missing city resident").id end,
}

function City.install(C)
  C[0x1c2]=function(s) BlackCity.talk(current(s)) end
  C[0x1c3]=function(s) BlackCity.defeat(state(s),current(s)) end
  C[0x1c4]=function(s)
    local query,dest=s:value(),s:word()
    s:write(dest,assert(queries[query],"unsupported city query "..query)(s))
  end
  -- 0x02186e94
  C[0x1c7]=function(s)
    local city=state(s)
    if city.goal<10000 then city.goal=city.goal+10 end
  end
  -- 0x02187000. The White Forest's lines start at nine.
  C[0x1c9]=function(s)
    local dest,line=s:word(),s:value()
    s:write(dest,4*current(s).id+line)
  end
  C[0xf9]=function(s)
    local p=s.g.player
    p.money=math.min(9999999,p.money+s:value())
  end
end

return City
