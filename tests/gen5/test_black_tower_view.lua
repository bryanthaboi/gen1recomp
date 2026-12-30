local T=require("tests.harness")
local path=os.getenv("BLACK_ROM")
if not path then print("Set BLACK_ROM to check tower projection") return end
local file=assert(io.open(path,"rb"))
local field=require("src.core.game5.Field").new(require("src.import.gen5.Cart").open(file:read("*a")))
file:close()
local Camera=require("src.core.game5.field.RailCamera")
local Data=require("src.core.game5.field.RailData")
local Route=require("src.core.game5.field.Route")
local Effects=require("src.core.game5.field.Effects")
local p={stage=5,flags={[676]=true,[780]=true},vars={}}
local g={player=p,field=field,mode="field",time=0}
function g:walk(dir)
  local kind,x,y,rail=field:step(p,dir)
  assert(kind=="floor")
  p.x,p.y,p.rail,p.dir=x,y,rail,dir
end
local function aim(dir)
  local kind,x,y,rail=field:step(p,dir)
  assert(kind=="floor")
  local sx,sy=Route.project(g,x,y,0,rail)
  Route.tap(g,sx,sy)
  local r=assert(g.route)
  T.check(not r.short and #r.nodes==2 and r.nodes[2].dir==dir,"one step on "..p.map)
  Route.update(g,1/60)
  T.check(p.x==x and p.y==y and p.rail==rail,"touch landed on projected cell")
end
for _,row in ipairs({{338,14,25,"left"},{339,15,8,"right"},{340,16,22,"left"},{341,14,10,"right"}}) do
  p.map,p.x,p.y,p.dir,p.rail="zone:"..row[1],row[2],row[3],row[4],nil
  aim(row[4])
  local back=row[4]=="left" and "right" or "left"
  aim(back)
  aim(back)
  T.check(not p.rail,"return to ordinary grid")
  for _=1,5 do g:walk(row[4]) end
  aim(row[4])
  local cam=Camera.frame(field,p)
  local x,h,z=Data.point(field:railData(p.map),p.rail,p.x,p.y)
  T.check(cam.x==x and cam.y==h+0.25 and cam.z==z and h>0,"camera looks four units above the elevated path")
  T.same({cam.heroX,cam.heroY,cam.heroZ},{0,-4,0},"player stands on the path")
end
p.map,p.rail,p.x,p.y="zone:342",nil,16,17
for y=16,21 do
  local gx,gy=Route.unproject(g,Route.project(g,16,y))
  T.check(math.abs(gx-16)<0.001 and math.abs(gy-y)<0.001,"roof stair "..y)
end
local prop={map=p.map,id=290,started=1}
T.eq(Effects.propFrame(p,prop,290,246,2),30,"ringing")
T.eq(Effects.propFrame(p,prop,290,246,10),245,"clamped end")
T.eq(Effects.propFrame(p,nil,290,246,10),0,"at rest")
T.finish("Black tower view")
