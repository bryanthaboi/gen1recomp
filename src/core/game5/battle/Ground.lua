-- What Nature Power, Secret Power and Camouflage make of the battlefield.
-- Move 290's animation (0x021e0ed8) groups the terrains of Arena.lua the same
-- way. Groups 2 and 3 are only known from their place in the list.
local Ground={}
local groups={[0]=7,1,1,1,0,7,5,3,1,2,6,5,5,4,0,1}
local plain={move=161,kind=0,ailment=1}
local mud={move=426,kind=4,stat=5}
local kinds={[0]=plain,{move=89,kind=4,stat=6},mud,mud,{move=58,kind=14,ailment=3},{move=56,kind=10,stat=1},
  {move=157,kind=5,flinch=true},{move=402,kind=11,ailment=2}}

function Ground.group(b) return groups[b.place and b.place.terrain or 0] or 0 end
function Ground.of(b) return kinds[Ground.group(b)] or plain end

return Ground
