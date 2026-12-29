-- ARM9 0x0202f498 and overlay 10 +0x16cc0 decide which event Pokémon a
-- scene accepts. The keys are species ids.
local Giveaways={}

local wanted={
  [251]={metLocation=30010},
  [243]={metLocation=30012,shiny=true},
  [244]={metLocation=30012,shiny=true},
  [245]={metLocation=30012,shiny=true},
  [492]={},
  [647]={move=548},
  [648]={move=547},
  [649]={},
}
-- Overlay 10 +0x1d3a8 holds one key for each ticket.
local tickets={[0]="capsule","liberty"}

function Giveaways.matches(mon,species,strict)
  local want=wanted[species]
  if not want or not mon or mon.egg or mon.id~=species or mon.fateful~=true then return false end
  if want.metLocation and mon.metLocation~=want.metLocation then return false end
  if want.metLocation and (mon.shiny==true)~=(want.shiny==true) then return false end
  if strict and want.move then
    for _,move in ipairs(mon.moves) do if move.id==want.move then return false end end
  end
  return true
end

function Giveaways.find(p,species,strict)
  for slot,mon in ipairs(p.party) do
    if Giveaways.matches(mon,species,strict) then return slot,mon end
  end
end

function Giveaways.ticket(p,name)
  local s=p.services
  return s~=nil and s.tickets~=nil and s.tickets[name]==true
end

function Giveaways.admit(p,name)
  assert(name=="liberty" or name=="capsule","unknown ticket")
  p.services=p.services or {visited={},claimed={},care={},objects={}}
  p.services.tickets=p.services.tickets or {}
  p.services.tickets[name]=true
end

function Giveaways.valid(held)
  if type(held)~="table" then return false end
  for name,value in pairs(held) do
    if name~="liberty" and name~="capsule" or value~=true then return false end
  end
  return true
end

function Giveaways.install(C)
  C[0x220]=function(s)
    local species,strict=s:value(),s:value()~=0
    local slot,result=s:word(),s:word()
    local index=Giveaways.find(s.g.player,species,strict)
    if index then s:write(slot,index-1) end
    s:write(result,index and 1 or 0)
  end
  -- ARM9 0x0202f640 moves a relocated Pokémon to the next event location,
  -- so its scene never repeats.
  C[0x228]=function(s)
    local species,slot=s:value(),s:value()
    local mon=s.g.player.party[slot+1]
    if species>=243 and species<=251 and Giveaways.matches(mon,species) then
      mon.metLocation=mon.metLocation+1
    end
  end
  C[0x229]=function(s)
    local name,result=tickets[s:value()],s:word()
    s:write(result,name and Giveaways.ticket(s.g.player,name) and 1 or 0)
  end
end

return Giveaways
