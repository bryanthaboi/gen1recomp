-- Heights sampled at tile centers on the winter mountain and city
-- models. A cell can also contain a cliff face or a lower snow layer.
local Elevation=require("src.core.game5.field.Elevation")
local Winter={}
local floor=math.floor
local decks={
  [199]={[565]=40,[24]=-8,[735]=-40,[573]=-56,[693]=-72,[595]=-88,
    [858]=-120,[872]=-136,[875]=-152},
  [113]={[101]=96,[102]=64,[463]=48,[35]=32,[14]=16,[120]=8,[24]=-8,[1]=-24},
}
local levels={
  [199]={40,0,-8,-40,-56,-72,-88,-120,-136,-152},
  [113]={96,64,48,42,32,26,16,10,8,0,-8,-24},
}

function Winter.uses(p)
  return p.season==4 and (p.map=="zone:199" or p.map=="zone:113")
end

function Winter.height(field,p,x,y)
  x,y=floor(x+0.5),floor(y+0.5)
  local id,owner=field:gridCell(p,x,y)
  local block=decks[owner] and field:block(id)
  if not block or not block.grid then return 0 end
  local at=block.grid+(x%32+y%32*32)*8
  local kind,record=block.r.u16(at),block.r.u16(at+2)
  if kind==0 and decks[owner][record] then return decks[owner][record] end
  if owner==113 and kind==8 and record==115 and y>=198 and y<=200 then
    return 10+(200-y)*16
  end
  return Elevation.height(field,p,x,y)
end

function Winter.focus(field,p,x,y)
  local tx,ty=floor(x+0.5),floor(y+0.5)
  local h=Winter.height(field,p,tx,ty)
  local dx,dy=x-tx,y-ty
  if dx~=0 then return h+(Winter.height(field,p,tx+(dx<0 and -1 or 1),ty)-h)*math.abs(dx) end
  if dy~=0 then return h+(Winter.height(field,p,tx,ty+(dy<0 and -1 or 1))-h)*math.abs(dy) end
  return h
end

function Winter.pick(field,p,focus,at)
  for _,h in ipairs(levels[field.ids[p.map]]) do
    local x,y=at(h-focus)
    if Winter.height(field,p,x,y)==h then return x,y end
  end
end

return Winter
