-- Prepared tap targets at the courtyard joints and on all four ramps.
local T=require("tests.harness")
local path=os.getenv("BLACK_ROM")
if not path then print("Set BLACK_ROM to check courtyard projection") return end
local file=assert(io.open(path,"rb"))
local field=require("src.core.game5.Field").new(require("src.import.gen5.Cart").open(file:read("*a")))
file:close()
local Camera=require("src.core.game5.field.RailCamera")
local League=require("src.core.game5.field.League")
local Route=require("src.core.game5.field.Route")
local p={map="zone:137",stage=5,flags={},vars={},dir="up"}
local g={player=p,field=field,mode="field",time=0}
for _,room in ipairs(League.rooms) do
  local j=room.joint
  p.x,p.y,p.rail=j.x,j.y,nil
  local cam=assert(Camera.frame(field,p))
  T.eq(cam.y,1,"joint height")
  local sx,sy=Route.project(g,1,0,0,room.rail)
  Route.tap(g,sx,sy)
  local route=assert(g.route)
  T.check(#route.nodes==3 and route.nodes[2].rail==room.rail and route.nodes[3].x==1,"up onto ramp")
  p.x,p.y,p.rail=1,0,room.rail
  cam=Camera.frame(field,p,{elapsed=1,duration=2,from={x=0,y=0,rail=room.rail}})
  local x,h,z=League.world(field,p,0.5,0,room.rail)
  T.check(cam.rx==1 and cam.rz==0 and cam.y==h and cam.x+cam.heroX/16==x
    and math.abs(cam.z+cam.heroZ/16-z)<0.001,"midstep world position")
  local u,v=field:playerPoint(p)
  local a,b,k=Route.project(g,p.x,p.y,2,p.rail)
  T.check(math.abs(a-u)+math.abs(b-10*k-v)<0.001,"player tap matches sprite")
  local gx,gy=Route.project(g,j.x,j.y+1,0)
  local hit=assert(Route.pick(g,gx,gy))
  T.check(not hit.rail and hit.x==j.x and hit.y==j.y+1,"tap down to grid")
  local down=Route.plan(g,hit)
  T.check(not down.short and #down.nodes==4 and not down.nodes[4].rail,"reverse across joint")
  p.x=room.id%2==1 and 4 or 2
  local wx,wy=Route.project(g,p.x+1,0,0,p.rail)
  local door=assert(Route.pick(g,wx,wy))
  T.check(door.rail==p.rail and door.warp and Route.plan(g,door).face=="up","door target")
end
T.finish("Black League projection")
