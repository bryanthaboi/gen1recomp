-- Real directional steps and visible surfaces on both Gym planes.
local T=require("tests.harness")
local path=os.getenv("BLACK_ROM")
if not path then print("Set BLACK_ROM to check dragon projection") return end
local file=assert(io.open(path,"rb"))
local field=require("src.core.game5.Field").new(require("src.import.gen5.Cart").open(file:read("*a")))
file:close()
local Camera=require("src.core.game5.field.RailCamera")
local Dragons=require("src.core.game5.field.Dragons")
local Route=require("src.core.game5.field.Route")
local p={map="zone:121",stage=5,flags={},vars={[0x4020]=180},dir="up"}
local g={player=p,field=field,mode="field",time=0}
assert(Dragons.available(field))
function g:walk(dir)
  local kind,x,y,rail,_,upper=field:step(p,dir)
  assert(kind=="floor")
  p.x,p.y,p.rail,p.upper,p.dir=x,y,rail,upper,dir
end
local function aim(dir)
  local kind,x,y,rail,_,upper=field:step(p,dir)
  assert(kind=="floor")
  local sx,sy=Route.project(g,x,y,0,rail,upper)
  Route.tap(g,sx,sy)
  local r=assert(g.route)
  T.check(not r.short and #r.nodes==2 and r.nodes[2].dir==dir,"one step toward tap")
  Route.update(g,1/60)
  T.check(p.x==x and p.y==y and p.rail==rail and p.upper==upper,"same path and plane as walking")
  local u,v=field:playerPoint(p)
  local a,b,k=Route.project(g,p.x,p.y,2,p.rail,p.upper)
  T.check(math.abs(a-u)+math.abs(b-10*k-v)<0.001,"fixed camera agrees with sprite")
end
for _,row in ipairs({{13,29},{28,27,true}}) do
  p.x,p.y,p.upper,p.rail=row[1],row[2],row[3],nil
  aim("left")
  aim("right")
  aim("right")
  T.check(not p.rail and p.upper==row[3],"back on original deck")
end
p.x,p.y,p.upper=40,41,true
local sx,sy,k=Route.project(g,41,41,2,nil,true)
local hit=assert(Route.pick(g,sx,sy-10*k))
T.check(hit.use and hit.x==41 and hit.y==41 and hit.upper,"raised trainer")
local route=Route.plan(g,hit)
T.check(route.face=="right" and #route.nodes==1,"face trainer on same plane")
p.x,p.y,p.upper=28,27,true
local ax,ay=Route.project(g,29,27,0,nil,true)
Route.tap(g,ax,ay)
T.check(g.route and g.route.nodes[2].upper,"approach ramp")
g.route.nodes[2].upper=nil
Route.update(g,0)
T.check(not g.route and p.x==28,"cancel stale plane")
p.rail,p.x,p.y,p.upper=43,1,0,nil
local cam=Camera.frame(field,p,{elapsed=1,duration=2,from={x=0,y=0,rail=43}})
local x,h,z=Dragons.world(field,p,0.5,0,43)
T.check(cam.rx==1 and cam.rz==0 and cam.y==h and cam.x+cam.heroX/16==x
  and math.abs(cam.z+cam.heroZ/16-z)<0.001,"fixed orientation on rising path")
for _,sw in ipairs({{6,29},{21,27,true}}) do
  p.x,p.y,p.upper,p.rail=sw[1],sw[2],sw[3],nil
  field.dragonMotion={fromX=p.x,toX=p.x+1,y=p.y,dir="right",start=0,duration=8/60}
  local top=Camera.frame(field,p,nil,nil,1/60)
  T.check(top.hop.heightOffset==16 and top.x==p.x+0.625,"switch hop")
  local last=Camera.frame(field,p,nil,nil,8/60)
  field.dragonMotion=nil
  p.x=p.x+1
  T.eq(last.y*16+last.hop.heightOffset,Camera.frame(field,p).y*16,"hop lands on pad")
end
T.finish("Black dragon projection")
