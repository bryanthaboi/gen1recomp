-- Entree Forest. Overlay 10 +0x111c4 selects a physical map by its
-- exits. The centre of each additional row reuses the same map, so
-- retain the logical position for the next crossing.
local Entree={}
local dirs={[0]="up","down","left","right"}
local offsets={[0]=-3,3,-1,1}

-- Zone 279 has no static warp at the forest arch. Both approach tiles
-- stop at the edge of the walkable grid. Continue in the same lane.
function Entree.approach(g,dir)
  local p=g.player
  if dir~="up" or p.y~=21 or (p.x~=31 and p.x~=32) then return false end
  g.blocked,g.field.entree=dir,nil
  g:event(require("src.core.game5.Story").warp,{map="zone:280",x=p.x-16,y=23,dir=dir})
  return true
end

-- Overlay 10 +0x1cd76. The basic forest has two rows and the Deepest
-- Clearing. Maps 284/286 are the side rooms of an expanded forest.
local function plan(extra)
  local cells={[2]=281}
  -- The sparse first row has only the northern clearing.
  cells[4],cells[5],cells[6]=282,285,283
  local last=extra and 10 or 7
  if extra then cells[7],cells[8],cells[9]=284,285,286 end
  cells[last],cells[last+1],cells[last+2]=287,280,288
  return cells
end

function Entree.enter(s)
  local field,id=s.g.field,s.zone.id
  local current=field.entree
  if current and current.cells[current.at]==id then return current end
  local cells=plan(id==284 or id==286)
  for at=2,12 do
    if cells[at]==id then
      local room={cells=cells,at=at}
      field.entree=room
      return room
    end
  end
  error("invalid Entree Forest room")
end

-- Overlay 10 +0x16184 preserves the lane through the arch. Place the
-- player one step inside the destination, clear of the reverse trigger.
function Entree.cross(s,direction)
  -- A visitor left. The clearing is drawn from the list each time.
  if direction==9 then return end
  local room=Entree.enter(s)
  local g,p=s.g,s.g.player
  local at=room.at+assert(offsets[direction],"invalid forest crossing")
  local id=room.cells[at]
  local x,y=p.x,p.y
  if direction==1 and s.zone.id==280 then
    id,x,y=279,x+16,22
  elseif direction==0 then y=23
  elseif direction==1 then y=10
  elseif direction==2 then x=25
  else x=6 end
  local map=g.field:mapName(assert(id,"missing forest clearing"))
  assert(g.field:walkable({map=map},x,y),"blocked forest crossing")
  local previous=room.at
  room.at=at
  require("src.core.game5.Story").warp(g,{map=map,x=x,y=y,dir=dirs[direction]})
  if p.map~=map then room.at=previous
  elseif id==279 then g.field.entree=nil end
end

return Entree
