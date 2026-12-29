-- Verify the four shared edges and the return from the northern gate.
-- These are movement fixtures only. No script or profile is changed.
local path=os.getenv("BLACK_ROM")
if not path then return end
local T=require("tests.harness").suite("Black plaza steps")
local file=assert(io.open(path,"rb"))
local cart=require("src.import.gen5.Cart").open(file:read("*a"))
file:close()
local field=require("src.core.game5.Field").new(cart)
local p={map="zone:30",stage=5,flags={},vars={}}

local function edge(rail,center,left,right,row)
  for x=left,right do
    p.rail,p.x,p.y=rail,1,center-x
    local kind,gx,gy,line=field:step(p,"up")
    T.check(kind=="floor" and gx==x and gy==row-1 and line==nil,"step onto plaza at "..x..","..row)
    p.rail,p.x,p.y=nil,x,row
    T.eq(field:attribute(p,x,row),163,"matching grid attribute")
    local nextKind,d,lane,id=field:step(p,"down")
    if nextKind=="floor" then
      T.check(id~=nil and d==0 and lane==center-x,"step onto correct signed lane")
      p.rail,p.x,p.y=id,d,lane
      local back,bx,by,br=field:step(p,"up")
      T.check(back=="floor" and br==rail and bx==1 and by==center-x,"return to shared rail tile")
    else
      T.check(nextKind=="wall" and rail==2 and x>=13,"narrow inner lane blocked")
    end
  end
end
edge(11,4,3,8,19)
edge(12,29,25,30,19)
edge(2,12,11,14,22)
edge(4,20,18,21,22)

local function walk(dir,n)
  for _=1,n do
    local kind,x,y,rail=field:step(p,dir)
    assert(kind=="floor",("blocked %s from %s %d,%d"):format(dir,tostring(p.rail),p.x,p.y))
    p.x,p.y,p.rail=x,y,rail
  end
end
p.map,p.rail,p.x,p.y="zone:32",nil,16,62
local target=field:tile(p,16,63)
assert(type(target)=="table" and target.map=="zone:30")
p.map,p.x,p.y,p.rail=target.map,target.x,target.y,target.rail
T.check(p.x==16 and p.y==1 and p.rail==nil,"north return on grid")
walk("down",7)
walk("left",13)
walk("down",11)
T.check(p.x==3 and p.y==19 and p.rail==nil,"remain on grid until blocked step")
walk("down",1)
T.check(p.rail==0 and p.x==0 and p.y==1,"rail zero is distinct from grid")
walk("down",11)
local south=field:step(p,"down")
T.check(type(south)=="table" and south.map=="zone:31" and south.rail==nil,"return south")
T.finish()
