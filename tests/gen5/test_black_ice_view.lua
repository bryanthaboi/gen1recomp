local T=require("tests.harness")
local path=os.getenv("BLACK_ROM")
if not path then print("Set BLACK_ROM to check ice projection") return end
local Cart=require("src.import.gen5.Cart")
local Field=require("src.core.game5.Field")
local Route=require("src.core.game5.field.Route")
local Ice=require("src.core.game5.field.IceGym")
local View=require("src.core.game5.field.IceGymView")
local file=assert(io.open(path,"rb"))
local cart=Cart.open(file:read("*a"))
file:close()
local field=Field.new(cart)
assert(Ice.available(field))
local p={map="zone:114",stage=5,dir="up",flags={},vars={}}
local g={field=field,player=p,time=0,mode="field"}
function g:walk(dir)
  local x,y=Ice.preview(field,p,dir)
  assert(x and y)
  p.x,p.y,p.dir=x,y,dir
end
function g:interact() self.talk=p.dir end

local function aim(x,y,sx,sy,tx,ty,n)
  p.x,p.y,g.talk=x,y,nil
  Route.tap(g,sx,sy)
  local r=assert(g.route)
  T.check(not r.short and #r.nodes==n,"queued moves to "..tx..","..ty)
  for _=1,n do Route.update(g,1/60) end
  T.check(not g.route and p.x==tx and p.y==ty,"stop at "..tx..","..ty)
end
aim(17,62,128,72,17,60,3)
aim(23,54,128,85,23,53,2)
aim(59,42,128,85,59,41,2)
aim(14,29,146,99,15,29,2)
aim(18,57,182,99,21,57,2)
aim(18,57,128,130,18,59,2)
aim(17,15,128,77,17,15,1)
T.eq(g.talk,"up","leader")

-- A crossing, including the long return slide, is a single action.
-- Test its plan directly because the far end is outside the viewport.
for _,row in ipairs({{29,48,45,48,"right"},{45,48,29,48,"left"},{9,22,15,61,"left"}}) do
  p.x,p.y=row[1],row[2]
  local r=Route.plan(g,{map=p.map,x=row[3],y=row[4]})
  T.check(not r.short and #r.nodes==2 and r.nodes[2].dir==row[5],"crossing from "..p.x..","..p.y)
  g.route=r
  Route.update(g,1/60)
  T.check(p.x==row[3] and p.y==row[4],"crossing dispatched")
end
p.x,p.y=29,48
g.route=Route.plan(g,{map=p.map,x=45,y=48})
local tile=field.tile
function field:tile(player,x,y)
  if x==45 and y==48 then return "actor" end
  return tile(self,player,x,y)
end
Route.update(g,1/60)
T.check(not g.route and p.x==29 and p.y==48,"occupied crossing cancelled before dispatch")
field.tile=tile

local resources=assert(View.load(field))
local function scroll(i,frame) return resources[i]:sample(frame,"lambert3").offsetV end
T.check(scroll(8,0)==scroll(7,9) and scroll(8,9)==scroll(7,0) and scroll(8,9)>0.79,
  "both button clips target the same switch surface")
local bad=Cart.new(function(name)
  local bytes=cart.read(name)
  if name=="a/1/5/3" then return (bytes:gsub("BCA0","????",1)) end
  return bytes
end)
local result,why=View.load(Field.new(bad))
T.check(not result and why==Ice.missing,"damaged turn clip refused")
T.finish("Black ice view")
