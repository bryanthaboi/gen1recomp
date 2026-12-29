-- Mass outbreaks (swarm.c). Every day one of twenty places has a kind of its
-- own in some of its wild slots. p.swarm is {on, seed}: it starts with a talk
-- in the story and never ends. Days.lua takes the seed away with the day.
local Wild = require("src.core.game4.battle.Wild")
local Binary = require("src.import.gen5.Binary")
local Maps = require("src.core.game4.Maps")
local Swarm = {}

-- By kind: where its species is, and the slots it takes. Grass has two for
-- each time of day, each rod its own.
local kinds = {
  [0]={species=0xBC,slots={20,22,44,46,68,70}},
  {species=0xBE,slots={102}},
  {species=0xC2,slots={0x8A, 0x96,0x9E,0xA2, 0xAA,0xAE,0xB2,0xB6,0xBA},night=true},
}

function Swarm.start(p)
  if type(p.swarm)~="table" then p.swarm={} end
  p.swarm.on=true
end
function Swarm.active(p) return type(p.swarm)=="table" and p.swarm.on==true end

-- Today's place, whether or not the outbreaks have started: the map, its kind
-- and the species.
function Swarm.today(cart,p)
  if type(p.swarm)~="table" then p.swarm={} end
  local swarm=p.swarm
  if type(swarm.seed)~="number" then swarm.seed=math.random(0,2^31-1) end
  local r,row=Binary.reader(cart:table("swarm.maps")),swarm.seed%20
  local map,kind=r.u16(4*row),r.u16(4*row+2)
  local wild=Wild.table(cart, Maps.all[map].land)
  return map,kind,wild.u16(kinds[kind].species)
end

-- The wild Pokémon of a map (what Wild.table returns) with today's outbreak in
-- its slots, if it is here.
function Swarm.table(cart,p,map,wild)
  if not p or not Swarm.active(p) then return wild end
  local place,kind,species=Swarm.today(cart,p)
  if place~=map then return wild end
  local taken={}
  for _,at in ipairs(kinds[kind].slots) do taken[at]=true end
  -- At night one fishing slot is read from here, and both rods lose it too.
  if kinds[kind].night then taken[0xC0]=true end
  return setmetatable({u16=function(at) return taken[at] and species or wild.u16(at) end},{__index=wild})
end

return Swarm
