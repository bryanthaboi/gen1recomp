-- The cartridge's whole-number vectors, 4096 to a pixel, and a Pokémon
-- running into a square block. Pennant Capture, Relay Run and Disc Catch need
-- the same rounding, or a bump would send somebody another way.
local ffi=require("ffi")
local bit=require("bit")
local floor=math.floor
local Fixed={one=4096}

local int64=ffi.typeof("int64_t")
local cell=ffi.new("float[1]")
function Fixed.single(v) cell[0]=v;return cell[0] end
-- C drops the fraction, towards zero.
local function trunc(v) return v<0 and math.ceil(v) or floor(v) end
Fixed.trunc=trunc
function Fixed.pixel(v) return trunc(v/4096) end

local function wrap(v) return tonumber(ffi.cast("int32_t",v)) end

function Fixed.vec(x,y) return {x=x or 0,y=y or 0} end
function Fixed.sub(a,b) return {x=a.x-b.x,y=a.y-b.y} end

local function mag(v) return floor((floor(math.sqrt(4*(v.x*v.x+v.y*v.y)))+1)/2) end
Fixed.mag=mag

function Fixed.unit(v)
  local n=v.x*v.x+v.y*v.y
  if n==0 then return {x=0,y=0} end
  local factor=int64(0x0100000000000000LL)/int64(n)*int64(floor(math.sqrt(4*n)))
  local function part(c) return tonumber(bit.arshift(factor*int64(c)+0x100000000000LL,45)) end
  return {x=part(v.x),y=part(v.y)}
end

-- f*v+add
function Fixed.scale(f,v,add)
  return {x=floor(f*v.x/4096)+(add and add.x or 0),y=floor(f*v.y/4096)+(add and add.y or 0)}
end
local function mul(a,b) return floor((a*b+0x800)/4096) end
Fixed.mul=mul
function Fixed.dot(a,b) return floor((a.x*b.x+a.y*b.y+0x800)/4096) end
local function div(n,d)
  if d==0 then return 0 end
  return wrap(bit.arshift(bit.lshift(int64(n),32)/int64(d)+0x80000,20))
end
Fixed.div=div
local function root(v)
  if v<=0 then return 0 end
  local n=v*4294967296
  local r=floor(math.sqrt(n))
  if int64(r)*int64(r)>int64(n) then r=r-1 end
  return floor((r+0x200)/1024)
end

-- The nearest of the four ways: 1 up, 2 down, 3 left, 4 right.
function Fixed.direction(v)
  local n=Fixed.unit(v)
  if n.x==0 and n.y==0 then return 1 end
  if math.abs(n.y)<=math.abs(n.x) then return n.x>0 and 4 or 3 end
  return n.y>0 and 2 or 1
end

-- The sine of whole degrees, from the cartridge's table of 4096 steps.
function Fixed.sine(degrees)
  local step=floor(floor(degrees%360*65536/360+.5)/16)%4096
  return floor(4096*math.sin(2*math.pi*step/4096)+.5)
end

-- No faster than limit.
function Fixed.limit(v,limit)
  if mag(v)<=limit then return v end
  return Fixed.scale(limit,Fixed.unit(v))
end
-- Less by amount, or nothing left of it.
function Fixed.slow(v,amount)
  if mag(v)==0 then return v end
  local unit=Fixed.unit(v)
  local drag={x=mul(unit.x,amount),y=mul(unit.y,amount)}
  return mag(v)>=mag(drag) and Fixed.sub(v,drag) or Fixed.vec()
end

-- ------- a square block

-- How far along the way from a to b the circle around point is entered. The
-- cartridge's own formula, short of a square under the root and of 32 bits.
local function entry(a,b,point,radius)
  local d=Fixed.sub(b,a)
  local m,l=mag(d),mag(point)
  m,l=wrap(m*m),wrap(l*l)
  local dot=wrap(Fixed.dot(d,point))
  local short=wrap(l-wrap(radius*radius))
  local r=root(wrap(int64(dot)-int64(short)*int64(m)))
  return math.min(div(r-dot,m),div(-(dot+r),m))
end

local function left(s,e,p) return p.x*(s.y-e.y)+s.x*(e.y-p.y)+e.x*(p.y-s.y)>=0 end
local function between(v,a,b) return math.min(a,b)<=v and v<=math.max(a,b) end
local function nearest(v)
  local whole=trunc(v/4096)
  return v-whole*4096>=0x800 and whole+1 or whole
end
-- Where the lines a-b and c-d of whole points cross.
function Fixed.cross(a,b,c,d)
  if left(a,b,c)==left(a,b,d) or left(c,d,a)==left(c,d,b) then return end
  local function line(p,q)
    local dx=q.x-p.x
    local slope=dx==0 and 255*4096 or div((q.y-p.y)*4096,dx*4096)
    return slope,p.y*4096-mul(slope,p.x*4096)
  end
  local m1,b1=line(a,b)
  local m2,b2=line(c,d)
  if m1==m2 then return end
  local x=div(b2-b1,m1-m2)
  local y=nearest(b2+mul(m2,x))
  x=nearest(x)
  if between(x,a.x,b.x) and between(y,a.y,b.y) and between(x,c.x,d.x) and between(y,c.y,d.y) then return x,y end
end

-- A walk from one place to another beside a block of 2*half pixels around
-- middle. Returns what it ran into and where it is stopped, or nothing:
-- "edge" or "corner" with 1 to 4 (top right bottom left, or clockwise from
-- the top left corner), "inside" with the side it is pushed out of.
function Fixed.block(from,to,radius,middle,half)
  local x1,y1,x2,y2=middle.x-half,middle.y-half,middle.x+half,middle.y+half
  local corners={{x=x1,y=y1},{x=x2,y=y1},{x=x2,y=y2},{x=x1,y=y2}}
  local edges={{{x=x1,y=y1-radius},{x=x2,y=y1-radius}},{{x=x2+radius,y=y1},{x=x2+radius,y=y2}},
    {{x=x2,y=y2+radius},{x=x1,y=y2+radius}},{{x=x1-radius,y=y2},{x=x1-radius,y=y1}}}
  local start={x=trunc(from.x/4096),y=trunc(from.y/4096)}
  local stop={x=trunc(to.x/4096),y=trunc(to.y/4096)}
  for i,edge in ipairs(edges) do
    local x,y=Fixed.cross(edge[1],edge[2],start,stop)
    if x then return "edge",i,{x=x*4096,y=y*4096} end
    -- Only meant for the upright edges, but the cartridge tests all four so.
    if start.x==edge[1].x and between(start.y,edge[1].y,edge[2].y) then return "edge",i,{x=from.x,y=from.y} end
  end
  for i,corner in ipairs(corners) do
    local point={x=corner.x*4096,y=corner.y*4096}
    if mag(Fixed.sub(to,point))<=radius*4096 then
      return "corner",i,Fixed.scale(entry(from,to,point,radius*4096),Fixed.sub(to,from),from)
    end
  end
  if x1*4096<=to.x and to.x<=x2*4096 and y1*4096<=to.y and to.y<=y2*4096 then
    local l,r=math.abs(x1*4096-to.x),math.abs(x2*4096-to.x)
    local u,d=math.abs(y1*4096-to.y),math.abs(y2*4096-to.y)
    if math.min(l,r)<=math.min(u,d) then
      if l<r then return "inside",4,{x=(x1-radius)*4096,y=to.y} end
      return "inside",2,{x=(x2+radius)*4096,y=to.y}
    end
    if u<d then return "inside",1,{x=to.x,y=(y1-radius)*4096} end
    return "inside",3,{x=to.x,y=(y2+radius)*4096}
  end
end

-- A speed after it: turned round where it still runs into it, times back.
local ways={edge={{0,1},{-1,0},{0,-1},{1,0}},corner={{1,1},{-1,1},{-1,-1},{1,-1}}}
function Fixed.bounce(speed,kind,side,back)
  local way=ways[kind] and ways[kind][side]
  if not way then return speed end
  return {x=way[1]*speed.x>0 and trunc(speed.x*back) or speed.x,y=way[2]*speed.y>0 and trunc(speed.y*back) or speed.y}
end

-- ------- the round part of a Pokémon that bumps

-- mon is one of Mons; size its row in a/1/7/0 12, 14 and 17, all alike.
function Fixed.circle(cart,member,wide)
  local row=cart:member("a/1/7/0",member)
  local function word(at) return row:byte(at+1)+row:byte(at+2)*256 end
  return word((wide-1)*8),row:byte((wide-1)*8+5)
end
local function centre(mon) return mon.top+floor((mon.half*2-mon.top)/2) end
-- The middle of what can be seen of it, from where it stands and back.
function Fixed.toCentre(mon,y) return y+mon.lift-mon.half*2+centre(mon) end
function Fixed.toGround(mon,y) return y-centre(mon)+mon.half*2-mon.lift end
-- The middle of its circle, from the middle of what can be seen.
function Fixed.toCircle(mon,y) return y-centre(mon)+mon.half*2-mon.offset end

return Fixed
