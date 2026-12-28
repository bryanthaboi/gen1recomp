-- The edges of the field of Goal Roll: four straight ones and, for the
-- Pokémon only, a slanted one before each goal (pokeathlon_goal_roll_field.c,
-- geometry_math.c). Lines are met on whole pixels, so its rounding is kept.
local Fx=require("src.core.game4.pokeathlon.events.CirclePushMath")
local one,pixel=Fx.one,Fx.pixel
local Walls={}

-- Whether x,y lies on the left of the way from a to b, or on it.
local function left(ax,ay,bx,by,x,y) return x*(ay-by)+ax*(by-y)+bx*(y-ay)>=0 end
local function crosses(ax,ay,bx,by,cx,cy,dx,dy)
  return left(ax,ay,bx,by,cx,cy)~=left(ax,ay,bx,by,dx,dy) and left(cx,cy,dx,dy,ax,ay)~=left(cx,cy,dx,dy,bx,by)
end
local function line(x1,y1,x2,y2)
  local slope=x1~=x2 and Fx.div((y2-y1)*one,(x2-x1)*one) or 255*one
  return slope,y1*one-Fx.mul(slope,x1*one)
end
local function round(v) return v>=0 and math.floor((v+one/2)/one) or Fx.trunc(v/one) end
local function between(v,a,b) return v>=math.min(a,b) and v<=math.max(a,b) end
-- Where a-b and c-d meet, on the nearest pixel.
local function meet(ax,ay,bx,by,cx,cy,dx,dy)
  if not crosses(ax,ay,bx,by,cx,cy,dx,dy) then return end
  local m1,n1=line(ax,ay,bx,by)
  local m2,n2=line(cx,cy,dx,dy)
  if m1==m2 then return end
  local at=Fx.div(n2-n1,m1-m2)
  local x,y=round(at),round(n2+Fx.mul(m2,at))
  if between(x,ax,bx) and between(y,ay,by) and between(x,cx,dx) and between(y,cy,dy) then return x,y end
end
Walls.left=left

-- The slanted edges by quarter: from, to and the way into the field.
local slants={[0]={-32,112,96,-16,1,1},{160,-16,288,112,-1,1},{96,224,-32,96,1,-1},{288,96,160,224,-1,-1}}
local function slant(quarter,radius)
  local s=slants[quarter]
  local nx,ny=Fx.normal(s[5]*one,s[6]*one)
  return pixel(s[1]*one+radius*nx),pixel(s[2]*one+radius*ny),pixel(s[3]*one+radius*nx),pixel(s[4]*one+radius*ny)
end

-- 0 upper left, 1 upper right, 2 lower left, 3 lower right.
function Walls.quarter(x,y) return (x>=128 and 1 or 0)+(y>=112 and 2 or 0) end

-- One straight edge. Something that lies on it stays there; the upper one
-- asks for a place it can't have, as in the original.
local function straight(side,radius,x,y,px,py)
  local at,rests,ax,ay,bx,by
  if side=="top" then
    at=(radius+16)*one
    rests,ax,ay,bx,by=y<at and py==(16-radius)*one,8,radius+16,247,radius+16
  elseif side=="bottom" then
    at=(183-radius)*one
    rests,ax,ay,bx,by=y>at and py==at,247,183-radius,8,183-radius
  elseif side=="left" then
    at=(radius+8)*one
    rests,ax,ay,bx,by=x<at and px==at,radius+8,183,radius+8,16
  else
    at=(247-radius)*one
    rests,ax,ay,bx,by=x>at and px==at,247-radius,16,247-radius,183
  end
  if rests then return true end
  if not crosses(ax,ay,bx,by,pixel(px),pixel(py),pixel(x),pixel(y)) then return end
  -- How far along it goes is only ever a pixel, whatever the way was.
  if ay==by then
    local before,after=math.abs(at-py),math.abs(at-y)
    if after==0 then return end
    local along=Fx.div(before,before+after)
    return false,px+(bx>ax and along or -along),at
  end
  local before,after=math.abs(at-px),math.abs(at-x)
  if after==0 then return end
  local along=Fx.div(before,before+after)
  return false,at,py+(by>ay and along or -along)
end
-- Whether the place on the slanted edge comes before the one on this edge.
local nearer={
  top=function(x,y,hx,hy) return y>=hy end,bottom=function(x,y,hx,hy) return y<=hy end,
  left=function(x,y,hx) return x>=hx end,right=function(x,y,hx) return x<=hx end}

-- Something round that went from px,py to x,y: the edge it met and where it
-- is then, or nothing. slanted for a Pokémon.
function Walls.keep(x,y,px,py,radius,slanted)
  local quarter=(x>=128*one and 1 or 0)+(y>=112*one and 2 or 0)
  local corner,cx,cy,beyond
  local ax,ay,bx,by
  if slanted then
    ax,ay,bx,by=slant(quarter,radius)
    cx,cy=meet(ax,ay,bx,by,pixel(px),pixel(py),pixel(x),pixel(y))
    if cx then
      corner="corner"
      if left(ax,ay,bx,by,cx,cy) then cx,cy=cx*one,cy*one else cx,cy,beyond=px,py,true end
    end
  end
  for i=1,2 do
    local side=i==1 and (quarter<2 and "top" or "bottom") or i==2 and (quarter%2==0 and "left" or "right")
    local rests,hx,hy=straight(side,radius,x,y,px,py)
    if rests then return side,px,py end
    if hx then
      if beyond or corner and nearer[side](cx,cy,hx,hy) then return corner,cx,cy end
      if slanted and meet(ax,ay,bx,by,pixel(px),pixel(py),pixel(hx),pixel(hy)) then return side,px,py end
      return side,hx,hy
    end
  end
  return corner,cx,cy
end

return Walls
