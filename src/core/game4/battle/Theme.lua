-- The music of a battle that isn't a trainer's own (battle_intro_config.c).
-- Songs are sndseq.h numbers, or names from Audio.lua.
local Maps=require("src.core.game4.Maps")
local Theme={}
local vermilion=0x9B5 -- FLAG_SYS_FLYPOINT_VERMILION

-- Mewtwo, Latias and Latios have Kanto's wild theme everywhere.
local wild={[150]=1125,[243]=1123,[244]=1122,[245]=1121,[249]=1133,[250]=1132,
  [380]=1125,[381]=1125,[382]=1174,[383]=1174,[384]=1174}
local kanto={wild=1125,[1116]=1125,[1117]=1126}

-- Kanto has its own themes for wild Pokémon and ordinary trainers, but only
-- once the player has been to Vermilion City.
function Theme.here(player,song)
  local map=Maps[player.map]
  return map and map.kanto and player.flags[tostring(vermilion)] and kanto[song] or song
end

function Theme.wild(player,species)
  return Theme.here(player,wild[species] or "wild")
end

function Theme.start(audio,song) return (audio.fight or audio.play)(audio,song) end

return Theme
