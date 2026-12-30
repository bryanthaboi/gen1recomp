-- The same plaza contains curved streets and ordinary grid coordinates.
local T=require("tests.harness")
local path=os.getenv("BLACK_ROM")
if not path then print("Set BLACK_ROM to check plaza projection") return end
local file=assert(io.open(path,"rb"))
local cart=require("src.import.gen5.Cart").open(file:read("*a"))
file:close()
local field=require("src.core.game5.Field").new(cart)
local Camera=require("src.core.game5.field.RailCamera")
local Route=require("src.core.game5.field.Route")
local p=assert(field:warp({stage=5,flags={}},30,1))
p.stage,p.flags,p.vars=5,{},{}
local g={field=field,player=p,time=0,mode="field"}

-- Use the same directional step resolver as the game for each tap.
function g:walk(dir)
  local kind,x,y,rail=field:step(p,dir)
  if type(kind)=="table" then self.warp=kind return end
  assert(kind=="floor")
  p.x,p.y,p.rail=x,y,rail
end
local function tap(rail,x,y)
  local sx,sy=Route.project(g,x,y,0,rail)
  local hit=assert(Route.pick(g,sx,sy))
  T.check(hit.x==x and hit.y==y and hit.rail==rail,"pick uses visible coordinates")
  Route.tap(g,sx,sy)
  local route=assert(g.route)
  T.check(not route.short,"reachable target")
  for _=1,#route.nodes do Route.update(g,1/60) end
  T.check(not g.route and p.rail==rail and p.x==x and p.y==y,"tap reaches exact surface")
end

-- The approach looks ahead of the player. Its curved rail is almost
-- vertical and the player stands below the center of the LCD.
local px,py=Route.project(g,p.x,p.y,0,p.rail)
local x,y=Route.project(g,p.x-1,p.y,0,p.rail)
T.check(math.abs(px-128.214)<0.001 and math.abs(py-143.669)<0.001,"plaza approach framing")
T.check(math.abs(x-px)<0.1 and y<py-12,"up faces the plaza")
T.check(Route.project(g,p.x,p.y+1,0,p.rail)<px,"positive lane is left on the approach")
for _=1,12 do g:walk("up") end
T.check(p.rail==11 and p.x==1 and p.y==1,"arrive at west seam")
local cam=Camera.frame(field,p)
local dx,dy,dz=Camera.offset(cam,nil,3,19)
T.eq(dy,-4,"the camera target is four units above the street")
T.same({dx,dy,dz},{cam.heroX,cam.heroY,cam.heroZ},"grid and street share tile center")
local from={map=p.map,rail=p.rail,x=p.x,y=p.y}
tap(nil,3,17)
local grid={x=3,y=18,map=p.map}
local mid=Camera.frame(field,grid,{duration=1,elapsed=0.5,from=from})
T.check(mid.x==3.5 and mid.z==19,"continuous street to grid")
local reverse=Camera.frame(field,from,{duration=1,elapsed=0.5,from=grid})
T.check(reverse.x==mid.x and reverse.z==mid.z,"continuous grid to street")
tap(0,0,1)
tap(nil,3,18)
local goal={map=p.map,x=16,y=0,warp=true}
g.route=Route.plan(g,goal)
T.check(not g.route.short and g.route.face=="up","walk around the fountain")
for _=1,#g.route.nodes do Route.update(g,1/60) end
T.check(g.warp and g.warp.map=="zone:32" and g.warp.x==16 and g.warp.y==62,"north warp dispatched")
T.finish("Black plaza view")
