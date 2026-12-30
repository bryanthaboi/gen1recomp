-- Building elevators, member 888. Each floor has ten bytes: its name,
-- zone and arrival tile. Overlay 21 +0x2ebfc fills the menu.
local Elevator={}

function Elevator.floors(r,at)
  local out={}
  for i=0,7 do
    local base=at+i*10
    if r.u16(base)==0xffff then return out end
    out[i+1]={name=r.u16(base),zone=r.u16(base+2),x=r.u16(base+4),y=r.u16(base+8)}
  end
  error("unterminated floor list")
end

function Elevator.install(C)
  C[0x1cb]=function(s) s.floors=Elevator.floors(s.r,s:relative()) end
  C[0x1cc]=function(s)
    assert(s.menu and s.floors,"no floor menu")
    for i,floor in ipairs(s.floors) do
      if floor.zone~=s.zone.id then
        s.menu[#s.menu+1]={label=s.g.text:get(s.bank,floor.name,true),value=i-1}
      end
    end
  end
  C[0x1cd]=function(s)
    local floor=s.floors and s.floors[s:value()+1]
    if not floor then return end
    local g=s.g
    local map=g.field:mapName(floor.zone)
    s.target=assert(g.field:zone(map),"missing floor")
    g.blackHold=true
    g:place({map=map,x=floor.x,y=floor.y,dir="down"})
  end
end

return Elevator
