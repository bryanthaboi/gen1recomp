-- Pal Park. Its Pokémon come from a Game Boy Advance game in the other slot,
-- which is always empty here, so the man at the counter turns everyone away.
local function answer(value) return function(s,to) s:set(to,value) end end

return {ops={
  -- 0 starts the search, 1 ends it, 2 opens the park.
  [508]={"PalParkAction","h",run=function(s,action)
    if s:get(action)==1 then s:flag(0x971,false) elseif s:get(action)==2 then s:flag(0x971,true) end
  end},
  [509]={"MigratedPokemonIsFull","h",run=answer(0)},
  [510]={"MoveMigratedPokemonToPC","",run=function() end},
  [511]={"PalParkScoreGet","hh",run=function(s,_,to) s:set(to,0) end},
  [528]={"GetAgbCartridgeVersion","h",run=answer(0)},
}}
