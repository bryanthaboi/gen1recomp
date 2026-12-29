local Tower={}

-- Block 407 has two independent surfaces. The long span meets the
-- raised landings at its ends. The short column has one exposed tip.
local function span(x,y)
  return y==9 and x>=6 and x<=24
end

local function tip(x,y)
  return x==20 and y==17
end

local function ground(block,x,y)
  local at=block.grid+(x+y*32)*8
  local r=block.r
  return r.u16(at),r.u16(at+2),r.u16(at+6)%2==1
end

-- Match Field's layer contract: nil for ground, true for the second
-- surface and false when the two squares have no common edge.
function Tower.layer(block,p,x,y)
  if block.index~=407 or not block.upper then return false end
  local dx,dy=x-(p.x or x),y-(p.y or y)
  local distance=math.abs(dx)+math.abs(dy)
  local shape,height,solid=ground(block,x,y)
  if distance==0 and p.upper~=nil then
    return p.upper==true and (span(x,y) or tip(x,y))
  end
  if distance==1 then
    if p.upper then
      if dy~=0 then return false end
      if span(p.x,p.y) then
        if span(x,y) then return true end
        if x==5 or x==25 then return end
      elseif tip(p.x,p.y) and x==19 then return end
      return false
    end
    if span(x,y) and dy==0 and (p.x==5 or p.x==25) then return true end
    if tip(x,y) and p.x==19 then return true end
  end
  -- The arches have ground at level zero. Raised cells on the same
  -- row are accessible via the span only, including after a reload.
  if span(x,y) and (shape~=0 or height~=0) then return false end
  if distance~=1 or solid then return end
  local previous,level=ground(block,p.x,p.y)
  if previous==0 and shape==0 and level~=height then return false end
  -- Both fallen columns slope north. The western stairs slope west,
  -- with adjacent rows sharing the same tread.
  if (shape==8 or previous==8) and dx~=0 then return false end
  if (shape==24 or previous==24) and dy~=0 and (shape~=previous or height~=level) then return false end
end

return Tower
