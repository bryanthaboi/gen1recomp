-- Whirlpools (17). They carry the collision bit, so nobody swims into one by
-- themselves. On the water the A button asks about the move, and without the
-- Badge or a Pokémon that knows it the script only describes them.
local offsets={up={0,-1},down={0,1},left={-1,0},right={1,0}}
local pool,script=17,10016

return {action=function(world,p)
  if p.travel~="surf" then return end
  local d=offsets[p.dir]
  if (world:tile(p.map,p.x+d[1],p.z+d[2]) or 0)%256==pool then return script end
end}
