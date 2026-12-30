-- Real model and projection checks without a display or a save.
local T=require("tests.harness")
local path=os.getenv("BLACK_ROM")
if not path then print("Set BLACK_ROM to check rail projection") return end
local file=assert(io.open(path,"rb"))
local cart=require("src.import.gen5.Cart").open(file:read("*a"))
file:close()
local field=require("src.core.game5.Field").new(cart)
local Camera=require("src.core.game5.field.RailCamera")
local Route=require("src.core.game5.field.Route")
local Nitro=require("src.core.game4.Nitro")
local Model=require("src.core.game4.title.Model")
local bank=Nitro.textures(cart:member("a/0/1/4",field:zone("zone:28").area))
for _,id in ipairs({635,636}) do
  local r=field:block(id).r
  local source=r.sub(r.u32(4),r.u32(8)-r.u32(4))
  local parts=Model.new(source,bank):skin()
  local mapped=0
  for _,part in ipairs(parts) do
    if part.environment then
      mapped=mapped+1
      local v=part.vertices[1]
      local u,t=Model.environmentUV(part.effect,v,0,1,1,0)
      local side=Model.environmentUV(part.effect,v,0,1,0,1)
      local inclined=Model.environmentUV(part.effect,v,0.6,0.8,1,0)
      T.eq(t,v[5],"effect matrix locks vertical UV")
      if id==635 then
        T.check(side>u+1.9,"sky changes with yaw")
      else
        -- Both Y and Z have coefficient 3. At a 3:4 incline the
        -- transformed vertical normal contributes 1.4 instead of 1.
        T.check(side==u and math.abs(inclined-u-0.6*v[11])<1e-6 and v[11]>0,"window changes with pitch")
      end
    end
  end
  T.eq(mapped,id==635 and 1 or 2,"mapped parts only")
  local index=id==635 and 1 or 8
  local pos=assert(source:find(string.char(12,index,0,5),1,true))
  for _,bad in ipairs({string.char(255,0),string.char(index,1)}) do
    local broken=source:sub(1,pos)..bad..source:sub(pos+3)
    T.raises(function() Model.new(broken,bank) end,"Invalid environment map","bad command operands")
  end
end

local function aim(id,anchor,u,v)
  local p=assert(field:warp({stage=5,flags={}},id,anchor))
  p.stage,p.flags,p.vars=5,{},{}
  local g={field=field,player=p,time=0,mode="field"}
  local hit=assert(Route.pick(g,u,v))
  local x,y,k=Route.project(g,hit.x,hit.y,0,hit.rail)
  T.check(math.abs(x-u)<k*12 and math.abs(y-v)<k*12,"pick projects to tap")
  Route.tap(g,u,v)
  local route=assert(g.route)
  T.check(not route.short and #route.nodes>1,"walkable selection")
  function g:walk(dir)
    local kind,a,b,rail=field:step(p,dir)
    assert(kind=="floor")
    p.x,p.y,p.rail=a,b,rail
  end
  for _=1,#route.nodes do Route.update(g,1/60) end
  T.check(not g.route and p.rail==hit.rail and p.x==hit.x and p.y==hit.y,"finish on picked tile")
end
aim(249,0,128,62)
aim(28,9,102,146)
local p={map="zone:249",stage=5,rail=13,x=7,y=0,dir="up"}
local g={field=field,player=p}
local goal={map=p.map,rail=0,x=1,y=0}
local route=Route.plan(g,goal)
T.check(not route.short and #route.nodes==3 and route.nodes[2].rail==0,"cross rail joint")
local start=Camera.frame(field,p)
local from={rail=p.rail,x=p.x,y=p.y}
p.rail,p.x=0,0
local finish=Camera.frame(field,p)
local mid=Camera.frame(field,p,{from=from,duration=1,elapsed=0.5})
T.check(math.abs(2*mid.x-start.x-finish.x)<1e-6,"continuous position across joint")
T.check(math.abs(mid.rx^2+mid.rz^2-1)<1e-6,"unit camera basis")
T.finish("Black rail view")
