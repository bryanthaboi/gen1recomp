local T=require("tests.harness")
local path=os.getenv("BLACK_ROM")
if not path then print("Set BLACK_ROM to check forest tap routes") return end
local file=assert(io.open(path,"rb"))
local cart=require("src.import.gen5.Cart").open(file:read("*a"))
file:close()
local field=require("src.core.game5.Field").new(cart)
local Route=require("src.core.game5.field.Route")
local Forest=require("src.core.game5.field.Forest")
local p={map="zone:155",stage=5,vars={},flags={},dir="up"}
local g={player=p,field=field,mode="field",time=0}
local function pathTo(x,y)
  return Route.plan(g,{map=p.map,x=x,y=y})
end
p.x,p.y=25,50
local vertical=pathTo(25,43)
T.check(not vertical.short and #vertical.nodes==8,"north through log")
for i=2,7 do T.check(vertical.nodes[i].upper,"log plane "..i) end
T.check(not vertical.nodes[8].upper,"leave north log")
p.x,p.y=15,53
local horizontal=pathTo(22,53)
T.check(not horizontal.short and #horizontal.nodes==8,"east through log")
T.check(horizontal.nodes[5].upper and not horizontal.nodes[8].upper,"east joins platform")
p.x,p.y=24,48
local under=pathTo(26,48)
T.check(#under.nodes==3 and not under.nodes[2].upper,"remain underneath")
p.x,p.y,p.upper=25,48,true
T.check(#pathTo(26,48).nodes~=2,"cannot step off side")
local h=Forest.cameraHeight(field,p,{from={x=25,y=49,upper=true},elapsed=1,duration=2})
T.check(math.abs(h-43.2)<0.001,"interpolate on slope")
p.x,p.y,p.upper=25,51,nil
local sx,sy=Route.project(g,25,53)
local target=Route.pick(g,sx,sy)
T.check(target.x==25 and target.y==53,"pick raised surface")
p.x,p.y=63,35
Route.tap(g,Route.project(g,65,35))
T.check(g.route and #g.route.nodes==2 and g.route.nodes[2].x==65,"jump skips wall")
function g:walk(dir) self.last=dir end
Route.update(g,0)
T.eq(g.last,"right","dispatch movement once")
p.x=65
T.check(#pathTo(63,35).nodes~=2,"no reverse jump")
p.x,p.y=48,55
T.check(#pathTo(46,55).nodes==2,"west ledge")
T.finish("Black forest routes")
