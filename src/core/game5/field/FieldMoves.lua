-- Flash lighting state for dark caves. Wellspring B1F, Mistralton 1F/2F
-- and Challenger's Cave stay lit until the player leaves this map or loads
-- a save; Flash does not alter the zone's weather.
local FieldMoves={}
local dark={["zone:325"]=true,["zone:333"]=true,["zone:334"]=true,
  ["zone:352"]=true,["zone:353"]=true,["zone:354"]=true}

function FieldMoves.dim(g)
  local map=g.player.map
  return dark[map]==true and g.field.litMap~=map
end

function FieldMoves.shade(g)
  if not FieldMoves.dim(g) then return end
  local lg=love.graphics
  lg.push("all")
  lg.setColor(0,0,0,0.48)
  lg.rectangle("fill",0,0,256,192)
  lg.pop()
end

return FieldMoves
