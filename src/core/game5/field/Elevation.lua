-- Overlay 21 +0x495c4: ground height from a tile's normal and plane.
-- Heights are in field units, 16 to a tile.
local Binary=require("src.import.gen5.Binary")
local Elevation={archive="terrain_tables"}
local floor=math.floor

local function tables(field)
  if field.terrain==nil then
    local ok,archive=pcall(function() return field.cart:archive(Elevation.archive) end)
    field.terrain=ok and {normals=Binary.reader(archive.member(0)),planes=Binary.reader(archive.member(1))}
      or false
  end
  return field.terrain or nil
end

local function plane(t,normal,record,x,z)
  local at=normal*6
  local nx,ny,nz=t.normals.s16(at),t.normals.s16(at+2),-t.normals.s16(at+4)
  if ny==0 then return 0 end
  return -(t.planes.s32(record*4)+nx*x+nz*z)/ny
end

function Elevation.sample(t,block,x,y,upper)
  local r,grid=block.r,upper and block.upper or block.grid
  x,y=x+0.5,y+0.5
  local tx,ty,fx,fz=floor(x)%block.width,floor(y)%block.height,x%1,y%1
  local at=grid+(tx+ty*block.width)*8
  local shape,record=r.u16(at),r.u16(at+2)
  local mode=shape%4
  local cx,cz=(tx+fx-block.width/2)*16,(ty+fz-block.height/2)*16
  if mode==0 then return plane(t,floor(shape/4),record,cx,cz) end
  if mode~=2 then return 0 end
  -- The sign bit chooses the diagonal between a tile's two triangles.
  local first
  if r.u32(at+4)>=2^31 then first=fx>fz else first=fx+fz<1 end
  local pair=grid+block.width*block.height*8+record*8
  if first then return plane(t,floor(r.u16(pair)/4),r.u16(pair+4),cx,cz) end
  return plane(t,r.u16(pair+2),r.u16(pair+6),cx,cz)
end

function Elevation.height(field,p,x,y,upper)
  if p.rail~=nil or not field.ids or not field.gridCell then return 0 end
  local index=field:gridCell(p,floor(x+0.5),floor(y+0.5))
  local block=index and field:block(index)
  local t=block and block.grid and tables(field)
  if not t then return 0 end
  return Elevation.sample(t,block,x,y,upper)
end

-- Ground and bridge heights of a tile. Most of the second grid repeats the
-- ground, so a bridge is an open tile there at a height of its own.
-- Pinwheel Forest matches its logs and walkways in field/Maps.
function Elevation.levels(field,p,x,y)
  if not field.ids or not field.gridCell then return end
  local index=field:gridCell(p,x,y)
  local block=index and field:block(index)
  if not block or not block.grid then return end
  local ground=Elevation.height(field,p,x,y)
  if not block.upper or p.map=="zone:155" then return ground end
  local pos=(x%block.width+y%block.height*block.width)*8
  local r,at=block.r,block.upper+pos
  local attr=r.u16(at+4)
  if r.u32(at)==r.u32(block.grid+pos) or r.u16(at+6)%2==1 or attr>=61 and attr<=68 then return ground end
  local upper=Elevation.height(field,p,x,y,true)
  if math.abs(upper-ground)<=8 then return ground end
  return ground,upper
end

-- The bridge height under a character whose record places it there.
function Elevation.standing(field,p,a)
  if not a.altitude then return end
  local ground,bridge=Elevation.levels(field,p,floor(a.x+0.5),floor(a.y+0.5))
  local h=a.altitude*16
  return bridge and math.abs(bridge-h)<math.abs(ground-h) and bridge or nil
end

-- A step keeps to the surface nearest in height: nil for the ground, true
-- for a bridge and false when neither surface can be reached.
function Elevation.layer(field,p,x,y)
  local ground,bridge=Elevation.levels(field,p,x,y)
  local distance=math.abs(x-(p.x or x))+math.abs(y-(p.y or y))
  if distance==0 then
    if p.upper~=nil then return p.upper==true and bridge~=nil end
    return
  end
  if distance~=1 or not ground then return end
  local below,above=Elevation.levels(field,p,p.x,p.y)
  if p.upper and not above then return false end
  if not below or not bridge and not above then return end
  local from=p.upper and above or below
  local up=bridge and math.abs(bridge-from)<math.abs(ground-from)
  if math.abs((up and bridge or ground)-from)>=20 then return false end
  return up or nil
end

-- A step onto higher ground takes 24, 12 or 8 frames instead of 16, 8 or 4.
function Elevation.rises(field,p,x,y,upper,rail)
  if p.rail~=nil or rail~=nil then return false end
  return Elevation.height(field,p,x,y,upper)-Elevation.height(field,p,p.x,p.y,p.upper)>0.5
end

local function floors(field,p,x,y)
  local index=field:gridCell(p,x,y)
  local block=index and field:block(index)
  local ground=Elevation.height(field,p,x,y)
  if not block or not block.upper then return ground,ground end
  local at=block.upper+(x%block.width+y%block.height*block.width)*8
  if block.r.u16(at+6)%2==1 then return ground,ground end
  return ground,Elevation.height(field,p,x,y,true)
end

-- pokeblack/asm/overlay_010_02155160.s:25664
function Elevation.steep(field,p,x,y)
  if p.rail~=nil or p.map=="zone:97" or not field.gridCell or not p.x or not p.y
    or math.abs(x-p.x)+math.abs(y-p.y)~=1 then return false end
  local a,b=floors(field,p,p.x,p.y)
  local c,d=floors(field,p,x,y)
  return math.min(math.abs(a-c),math.abs(a-d),math.abs(b-c),math.abs(b-d))>=20
end

-- Touch the highest open surface in view that the ray reaches. The rail
-- of a stairwell is a wall in front of the lower steps.
function Elevation.pick(field,p,focus,at)
  local heights,seen,bridges={},{},{}
  for y=p.y-9,p.y+9 do
    for x=p.x-10,p.x+10 do
      local h=Elevation.height(field,p,x,y)
      if not seen[h] then seen[h]=true heights[#heights+1]=h end
      local _,bridge=Elevation.levels(field,p,x,y)
      if bridge then
        bridges[y*65536+x]=bridge
        if not seen[bridge] then seen[bridge]=true heights[#heights+1]=bridge end
      end
    end
  end
  table.sort(heights,function(a,b) return a>b end)
  local wx,wy
  for _,h in ipairs(heights) do
    local x,y=at(h-focus)
    local tx,ty=floor(x+0.5),floor(y+0.5)
    if bridges[ty*65536+tx]==h then return x,y,true end
    if Elevation.height(field,p,tx,ty)==h then
      if field:tile(p,tx,ty)~="wall" then return x,y end
      wx,wy=wx or x,wy or y
    end
  end
  if wx then return wx,wy end
  return at(0)
end

return Elevation
