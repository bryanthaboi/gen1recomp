-- Isolated screen-to-field routing. The fall scripts run separately.
local T=require("tests.harness")
local path=os.getenv("BLACK_ROM")
if not path then print("Set BLACK_ROM to check sand taps") return end
local file=assert(io.open(path,"rb"))
local field=require("src.core.game5.Field").new(require("src.import.gen5.Cart").open(file:read("*a")))
file:close()
local Route=require("src.core.game5.field.Route")
local Sand=require("src.core.game5.field.RelicCastle")
local p={map="zone:160",x=19,y=15,stage=5,flags={},vars={},dir="up"}
local g={field=field,player=p,time=0,mode="field"}
local delta={left={-1,0},right={1,0},up={0,-1},down={0,1}}
function g:walk(dir)
  local d=delta[dir]
  local x,y=p.x+d[1],p.y+d[2]
  assert(field:tile(p,x,y)=="floor")
  p.x,p.y,p.dir=x,y,dir
  self.fell=Sand.falls(field,p,x,y,self.route.running)
end
local function aim(x,y,running,fall)
  local u,v=Route.project(g,x,y)
  local tx,ty=Route.unproject(g,u,v)
  T.check(math.abs(tx-x)+math.abs(ty-y)<0.001,"projected sand tap")
  Route.tap(g,u,v,running)
  local r=assert(g.route)
  T.eq(r.running,running,"latched input")
  g.fell=false
  for i=2,#r.nodes do
    Route.update(g,0)
    assert(not g.fell or i==#r.nodes,"route continued through a pit")
  end
  T.eq(g.fell,fall,"fall only at the terminal step")
end
aim(16,14,false,false)
aim(14,16,false,false)
aim(17,16,false,false)
aim(16,15,false,true)
T.check(p.x==16 and p.y==15,"walk to center")
p.x,p.y,p.dir=19,15,"up"
aim(16,14,true,true)
T.check(p.x==18 and p.y==14 and p.dir=="left","running stops at first rim")
p.map,p.x,p.y="zone:163",10,21
local first=Sand.pitAt(field,p,10,21)
local second=Sand.pitAt(field,p,11,21)
assert(first and second and first~=second)
local pathToSecond=Route.plan(g,{map=p.map,x=13,y=20},true)
local last=assert(pathToSecond.fall)
T.eq(Sand.pitAt(field,p,last.x,last.y),second,"adjacent pit identity")
T.finish("Black sand taps")
