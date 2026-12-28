-- Swarms, Pokémon that roam and Pokérus: 211, 238, 463 and 588.
local Pokerus=require("src.core.game4.field.Pokerus")
local Swarm=require("src.core.game4.field.Swarm")
return {ops={
  [211]={"GetSwarmMapAndSpecies","hh",run=function(s,to,species)
    local map,_,sort=Swarm.today(s.cart,s.p)
    s:set(to,map);s:set(species,sort)
  end},
  -- The nurse asks once. She counts those who are over it, too.
  [238]={"PartyHasPokerus","h",run=function(s,to)
    local had=false
    for _,record in ipairs(s.p.party) do had=had or Pokerus.had(record) end
    s:set(to,had)
  end},
  [463]={"SetOutbreakActive","",run=function(s) Swarm.start(s.p) end},
  -- Asked after the battle with the twin in Pewter City. Despite its name, 0
  -- means caught, and any other end is 1.
  [588]={"LatiCaughtCheck","h",run=function(s,to) s:set(to,s.outcome~=4) end},
}}
