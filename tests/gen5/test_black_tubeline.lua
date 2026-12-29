-- Isolated winter route geometry. No story flags or event dispatch.
local T=require("tests.harness")
local path=os.getenv("BLACK_ROM")
if not path then print("Set BLACK_ROM to check Tubeline Bridge") return end
local file=assert(io.open(path,"rb"))
local field=require("src.core.game5.Field").new(require("src.import.gen5.Cart").open(file:read("*a")))
file:close()
local Route=require("src.core.game5.field.Route")
local Ice=require("src.core.game5.field.IceGym")
local p={season=4,dir="right",stage=5,flags={},vars={}}
local g={player=p,field=field,mode="field",time=0}
local function place(id,x,y)
  p.map,p.x,p.y=field:mapName(id),x,y
  assert(field:tile(p,x,y)=="floor")
end
function g:walk(dir) self.walked=dir end

-- Stop against both a wall and a live actor on Route 8.
for _,q in ipairs({{221,182,225},{219,185,223}}) do
  place(345,q[1],q[2])
  local sx,sy=Route.project(g,p.x+1,p.y)
  Route.tap(g,sx,sy)
  local r=assert(g.route)
  T.check(not r.short and #r.nodes==2 and r.nodes[2].x==q[3] and r.nodes[2].y==p.y,"one ice slide")
  T.eq(g.tapMark.goal.x,q[3],"marker at actual stop")
  g.walked=nil
  Route.update(g,0)
  T.eq(g.walked,"right","ordinary input")
end

-- Check approach up to the story event only. Its actor visibility
-- depends on earlier scripts, and this fixture does not unlock it.
place(113,184,196)
local crossing=Route.plan(g,{map=p.map,x=210,y=191,warp=true})
T.check(not crossing.short and crossing.face=="up","reach winter matrix seam")
place(345,210,191)
local plan=Route.plan(g,{map=p.map,x=242,y=180})
T.check(not plan.short,"reach gate approach with mandatory slides")
for i=2,#plan.nodes do
  local a,b=plan.nodes[i-1],plan.nodes[i]
  p.x,p.y=a.x,a.y
  local x,y=Ice.preview(field,p,b.dir)
  T.check(x==b.x and y==b.y,"no turn in mid-slide")
end
p.season=1
T.check(not Ice.uses(p),"seasonal ice disabled")
p.season=4

-- Three one-tile exits share each bridge end. Each return warp is
-- eighteen tiles across. Both are grid anchors, never distance/lane pairs.
local function landing(x,y,id,tx,ty,dir)
  local target=field:tile(p,x,y)
  T.check(type(target)=="table" and target.map==field:mapName(id) and target.x==tx and target.y==ty
    and target.dir==dir and not target.rail,"grid landing on "..id)
end
for y=7,9 do
  place(347,14,y)
  landing(15,y,254,16,158,"up")
  place(349,1,y)
  landing(0,y,254,16,33,"down")
end
place(254,16,158)
local bridge=field:zone(p.map)
T.check(bridge.warps[0].width==18 and bridge.warps[1].width==18,"bridge spans")
landing(16,159,347,14,8,"left")
for y=157,33,-1 do
  assert(field:tile(p,16,y)=="floor")
  p.y=y
end
landing(16,32,349,1,8,"right")
for _,q in ipairs({{349,1,8,14,348,336,175},{348,336,175,377,131,2,5},{131,2,5,15,120,385,175}}) do
  place(q[1],q[2],q[3])
  for x=q[2]+1,q[4]-1 do
    assert(field:tile(p,x,p.y)=="floor")
    p.x=x
  end
  landing(q[4],p.y,q[5],q[6],q[7],"right")
end
T.finish("Black winter corridor")
