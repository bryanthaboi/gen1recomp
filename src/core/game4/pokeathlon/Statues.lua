-- The three Pokémon that won the last course stand in the Friendship Room
-- (command 744, scrcmd_pokemon_misc.c). They look like followers.
local Actors=require("src.core.game4.Actors")
local Mons=require("src.core.game4.pokeathlon.Mons")
local Save=require("src.core.game4.pokeathlon.Save")
local Statues={first=0xF6,places={{4,10},{7,5},{10,10}}}

function Statues.add(world,player,map)
  local objects=world:allObjects(map)
  for i=#objects,1,-1 do if objects[i].statue then table.remove(objects,i) end end
  for i,mon in ipairs(Save.statues(player)) do
    local at=Statues.places[i]
    objects[#objects+1]={id=Statues.first+i-1,statue=true,sprite=Actors.follower(1)+Mons.offset(mon),movement=0,type=0,
      flag=0,script=0,dir="down",range=0,param0=0,param1=0,param2=2,x=at[1],z=at[2],floor=0,
      home={x=at[1],z=at[2],dir="down",rangeX=-1,rangeZ=-1}}
  end
end
function Statues.set(game) Statues.add(game.world,game.player,game.player.map) end

return Statues
