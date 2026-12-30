-- IRBO ARM9 +0x9a026 (unpacked) maps the low 11 bits of each halfword
-- to a zone and the high 5 to an a/1/0/9 index. The first halfword there
-- selects the path. Only the verified zone/lookup pairs are enabled.
local Binary=require("src.import.gen5.Binary")
local RailData={}
local paths={
  [28]={index=5,nodes=8,lines=6},   -- lookup 0
  [36]={index=0,nodes=3,lines=2}, -- lookup 2
  [66]={index=1,nodes=8,lines=7}, -- lookup 3
  [30]={index=6,nodes=18,lines=17}, -- lookup 1, also has ordinary grid tiles
  [209]={index=7,nodes=28,lines=30}, -- lookup 7
  [211]={index=8,nodes=52,lines=59}, -- lookup 8
  [214]={index=9,nodes=76,lines=65,arcs={[9]=true}}, -- lookup 9
  [249]={index=11,nodes=21,lines=20}, -- lookup 11
  [241]={index=10,nodes=7,lines=6}, -- lookup 10, shared by the four entrances
  [242]={index=10,nodes=7,lines=6},
  [243]={index=10,nodes=7,lines=6},
  [244]={index=10,nodes=7,lines=6},
  [255]={index=12,nodes=18,lines=17}, -- lookup 12, also has ordinary grid tiles
  -- Tower lookups 13..16. The roof (342) has only ordinary grid cells.
  [338]={index=13,nodes=3,lines=2},
  [339]={index=14,nodes=4,lines=3},
  [340]={index=15,nodes=4,lines=3},
  [341]={index=16,nodes=5,lines=3},
}
-- Lookup 4. The ice puzzle owns the transitions, so zone 114 must
-- remain outside the ordinary walking and save rules for rail maps.
local ice={index=2,nodes=52,lines=41,arcs={[8]=true,[19]=true,[29]=true,[39]=true}}
local missing="Missing or damaged rail data. Please re-import Black."
local floor,sqrt=math.floor,math.sqrt

local function vector(r,at)
  -- World units are 16 pixels per tile, with 12 fractional bits.
  return r.s32(at)/65536,r.s32(at+4)/65536,r.s32(at+8)/65536
end

local function camera(r,base,index,count)
  assert(index<count)
  local at=base+36*index
  local row={kind=r.u32(at)}
  for i=1,8 do row[i]=r.s32(at+4*i) end
  return row
end

-- Field loader +0x1707c. The RL offsets delimit scale, nodes, lines,
-- camera records and transforms. All references are zero-based.
local function decode(cart,spec)
  local archive=cart:archive("a/0/7/9")
  assert(archive.count==34)
  local r=Binary.reader(archive.member(spec.index))
  local cells=Binary.reader(archive.member(spec.index+17))
  local n,m=spec.nodes,spec.lines
  local nodes,lines,cameras,transforms=r.u32(8),r.u32(12),r.u32(16),r.u32(20)
  assert(r.u32(0)==0x54c52 and r.u32(4)==28 and nodes==32 and r.u32(28)==4096)
  assert(lines==nodes+n*112 and cameras==lines+m*72 and transforms==cameras+(n+m)*36)
  assert(r.u32(24)==r.size and r.size==transforms+m*36 and cells.u32(0)==m)
  local data={nodes={},lines={},count=m,cells=cells}
  for i=0,n-1 do
    local p=nodes+i*112
    local node={links={},camera=camera(r,cameras,r.u32(p+60),n+m)}
    node.x,node.y,node.z=vector(r,p+48)
    for k=0,12,4 do
      local rail=r.u32(p+k)
      if rail~=65535 then
        local dir,width=r.u32(p+k+16),r.u32(p+k+32)
        assert(rail<m and dir>=1 and dir<=4 and width%16==0)
        node.links[#node.links+1]={rail=rail,dir=dir,width=width/16}
      end
    end
    data.nodes[i]=node
  end
  local q=4
  for i=0,m-1 do
    local p=lines+i*72
    local line={start=r.u32(p),finish=r.u32(p+4),dir=r.u32(p+8),
      width=cells.u16(q),length=cells.u16(q+2),offset=q+4,
      camera=camera(r,cameras,r.u32(p+16),n+m)}
    assert(line.start<n and line.finish<n and line.start~=line.finish)
    assert(line.dir>=1 and line.dir<=4 and line.width%2==1)
    assert(line.length>0 and line.length==r.u32(p+20))
    local transform=r.u32(p+12)
    assert(transform<m)
    local at=transforms+transform*36
    line.kind=r.u32(at)
    if spec.arcs and spec.arcs[i] then assert(line.kind==2)
    else assert(line.kind==0 or line.kind==1 or line.kind==2 and spec.index==6 and i==6) end
    local a,b=data.nodes[line.start],data.nodes[line.finish]
    assert(a.x~=b.x or a.z~=b.z)
    if line.kind~=0 then
      line.cx,line.cy,line.cz=vector(r,at+4)
      assert(a.x~=line.cx or a.z~=line.cz)
      assert(b.x~=line.cx or b.z~=line.cz)
      if spec.arcs and spec.arcs[i] then
        local ax,ay,az=a.x-line.cx,a.y-line.cy,a.z-line.cz
        local bx,by,bz=b.x-line.cx,b.y-line.cy,b.z-line.cz
        local crossX,crossY,crossZ=ay*bz-az*by,az*bx-ax*bz,ax*by-ay*bx
        local cross=sqrt(crossX^2+crossY^2+crossZ^2)
        assert(cross>0)
        line.angle=math.atan2(cross,ax*bx+ay*by+az*bz)
        line.radiusA=sqrt(ax^2+ay^2+az^2)
        line.radiusB=sqrt(bx^2+by^2+bz^2)
      elseif line.kind==2 then
        -- The plaza's arc is horizontal.
        assert(a.y==line.cy and b.y==line.cy)
      end
    end
    data.lines[i]=line
    q=line.offset+4*line.width*line.length
    assert(q<=cells.size)
  end
  assert(q==cells.size)
  for i=0,n-1 do
    for _,link in ipairs(data.nodes[i].links) do
      local line=data.lines[link.rail]
      assert(line.start==i or line.finish==i)
      if line.start==i then line.startWidth=link.width else line.endWidth=link.width end
    end
  end
  for i=0,m-1 do
    local line=data.lines[i]
    assert(line.startWidth and line.endWidth)
    assert(2*math.max(line.startWidth,line.endWidth)+1==line.width)
  end
  return data
end

function RailData.supports(zoneId)
  return paths[zoneId]~=nil
end

local function loadPath(cart,spec)
  if not spec then return end
  local ok,data=pcall(decode,cart,spec)
  if ok then return data end
  return nil,missing
end

function RailData.load(cart,zoneId)
  return loadPath(cart,paths[zoneId])
end

function RailData.ice(cart)
  return loadPath(cart,ice)
end

-- Field attribute lookup +0x3323c. Distance is a row, signed lane is
-- relative to its center column. Return blocked cells unchanged.
function RailData.tile(data,rail,distance,lane)
  local line=data.lines[rail]
  if not line or distance%1~=0 or lane%1~=0 or distance<0 or distance>=line.length then return end
  local col=lane+floor(line.width/2)
  if col<0 or col>=line.width then return end
  local p=line.offset+4*(distance*line.width+col)
  return data.cells.u16(p),data.cells.u16(p+2)
end

-- Overlay 21 +0x31e60 rotates the full radius, including height.
-- +0x31b50 uses spherical interpolation of directions, +0x31c24
-- interpolates their lengths. Only the lane offset stays horizontal.
local function arc(line,a,b,t,lane)
  local radius=line.radiusA+(line.radiusB-line.radiusA)*t
  local scale=radius/math.sin(line.angle)
  local u=math.sin((1-t)*line.angle)*scale/line.radiusA
  local v=math.sin(t*line.angle)*scale/line.radiusB
  local x=(a.x-line.cx)*u+(b.x-line.cx)*v
  local y=(a.y-line.cy)*u+(b.y-line.cy)*v
  local z=(a.z-line.cz)*u+(b.z-line.cz)*v
  local lx,lz=x,z
  if x==0 or z==0 then
    -- On the two vertical jumps use the chord crossed with world up.
    lx,lz=a.z-b.z,b.x-a.x
  elseif x*(b.z-a.z)-z*(b.x-a.x)>0 then
    lx,lz=-x,-z
  end
  local offset=lane/sqrt(lx*lx+lz*lz)
  return line.cx+x+lx*offset,line.cy+y,line.cz+z+lz*offset
end

-- Straight spans (+0x31c7c) and horizontal arcs (+0x31d28) use linear height.
-- Fractional distances and the far endpoint are valid for rendering only.
function RailData.point(data,rail,distance,lane)
  local line=data.lines[rail]
  if not line or distance<0 or distance>line.length or math.abs(lane)>floor(line.width/2) then return end
  local a,b=data.nodes[line.start],data.nodes[line.finish]
  local dx,dz=b.x-a.x,b.z-a.z
  local t=distance/line.length
  if line.angle then return arc(line,a,b,t,lane) end
  local y=a.y+(b.y-a.y)*t
  if line.kind==0 then
    local len=sqrt(dx*dx+dz*dz)
    return a.x+t*dx-lane*dz/len,y,a.z+t*dz+lane*dx/len
  end
  local ax,az=a.x-line.cx,a.z-line.cz
  local bx,bz=b.x-line.cx,b.z-line.cz
  local cross=ax*bz-az*bx
  local angle=math.atan2(cross,ax*bx+az*bz)*t
  local cos,sin=math.cos(angle),math.sin(angle)
  local start,finish=sqrt(ax*ax+az*az),sqrt(bx*bx+bz*bz)
  local scale=(start+(finish-start)*t+(cross>0 and -lane or lane))/start
  return line.cx+(ax*cos-az*sin)*scale,y,line.cz+(ax*sin+az*cos)*scale
end

return RailData
