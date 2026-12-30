local T=require("tests.harness")
local path=os.getenv("BLACK_ROM")
if not path then print("Set BLACK_ROM to check cold storage taps") return end
local file=assert(io.open(path,"rb"))
local cart=require("src.import.gen5.Cart").open(file:read("*a"))
file:close()
local read=cart.read
cart.read=function(name)
  assert(name~="a/1/5/3" and name~="a/0/7/9","unexpected gym or rail access")
  return read(name)
end
local field=require("src.core.game5.Field").new(cart)
local Route=require("src.core.game5.field.Route")
local p={map="zone:192",stage=5,dir="up",x=8,y=24,flags={},vars={}}
local g={mode="field",time=0,player=p,field=field}
function g:walk(dir) self.walked=dir end
local function aim(y,dest)
  Route.tap(g,128,y)
  local r=assert(g.route)
  local last=r.nodes[2]
  T.check(not r.short and #r.nodes==2 and last.x==8 and last.y==dest and last.dir=="up",
    "one slide from a tap at y="..y)
  T.eq(g.tapMark.goal.y,dest,"touch marker at actual stop")
end
aim(85,15)
Route.update(g,1/60)
T.eq(g.walked,"up","one directional input")
g.walked=nil
aim(50,15)
local tile=field.tile
function field:tile(player,x,y)
  if x==8 and y==18 then return "actor" end
  return tile(self,player,x,y)
end
Route.update(g,1/60)
T.check(not g.route and not g.walked,"stale path cancelled before moving")
aim(72,19)
T.finish("Black cold storage touch")
