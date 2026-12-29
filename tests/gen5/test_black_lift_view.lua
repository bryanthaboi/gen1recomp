-- Prepared control and rendering checks. Script execution is tested separately.
local T=require("tests.harness")
local path=os.getenv("BLACK_ROM")
if not path then print("Set BLACK_ROM to check lift projection") return end
local Cart=require("src.import.gen5.Cart")
local Field=require("src.core.game5.Field")
local Route=require("src.core.game5.field.Route")
local LiftView=require("src.core.game5.field.LiftView")
local Lifts=require("src.core.game5.field.Lifts")
local file=assert(io.open(path,"rb"))
local cart=Cart.open(file:read("*a"))
file:close()
local field=Field.new(cart)
local resources=assert(LiftView.load(field))
T.check(resources[7].frames==301 and resources[3].frames==11,"shaft and controls decoded")
local bad=Cart.new(function(name)
  local bytes=cart.read(name)
  if name=="a/1/3/8" then return (bytes:gsub("TEX0","????",1)) end
  return bytes
end)
local data,why=LiftView.load(Field.new(bad))
T.check(not data and why==Lifts.missing,"corrupt texture rejected before drawing")

local p={map="zone:98",x=7,y=15,stage=5,dir="up",flags={[11]=true,[13]=true,[14]=true},vars={}}
local g={field=field,player=p,time=0,mode="field"}
function g:walk(dir)
  local kind,x,y=field:step(p,dir)
  assert(kind=="floor")
  p.x,p.y,p.dir=x,y,dir
end
function g:interact()
  T.eq(p.dir,"up","facing panel")
  self.panel=assert(field:objectAt(p,p.x,p.y-1))
end
local function aim(x,y,script)
  g.panel=nil
  Route.tap(g,x,y)
  local r=assert(g.route)
  T.check(not r.short,"walkable tap")
  for _=1,#r.nodes do Route.update(g,1/60) end
  T.check(not g.route and (g.panel and g.panel.script)==script,"selected control on this deck")
end
aim(127,34)
aim(157,15,1)
p.map,p.x,p.y,p.liftHeight="zone:97",17,25,800
aim(61,74,16)
p.x,p.y=20,25
aim(163,70,3)
T.check(p.x==22 and p.y==25,"stop in front of the down control")
p.liftHeight,p.flags[10]=640,true
aim(59,75,2)
T.check(p.x==18 and p.y==25,"stop in front of the up control")
Route.tap(g,Route.project(g,21,25))
T.check(g.route~=nil,"queued walk")
p.liftHeight,p.flags[10]=800,nil
Route.update(g,1/60)
T.check(not g.route and p.x==18,"deck change invalidates pending route")
p.x,p.y,p.liftHeight,p.flags[15]=15,15,-944,true
-- Include hits between tile centers and across the flat ends of the ramp.
for y=11,18,0.25 do
  for _,x in ipairs({14.75,15,15.25}) do
    local gx,gy=Route.unproject(g,Route.project(g,x,y))
    T.check(math.abs(gx-x)<0.001 and math.abs(gy-y)<0.001,"stair at "..x..","..y)
  end
end
T.finish("Black lift view")
