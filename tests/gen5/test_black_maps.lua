-- Two adjacent synthetic zones, one object, one trigger and paired doors.
local T=require("tests.harness")
local Field=require("src.core.game5.Field")
local Route=require("src.core.game5.field.Route")
local function words(...)
  local out={}
  for i,v in ipairs({...}) do out[i]=string.char(v%256,math.floor(v/256)) end
  return table.concat(out)
end
local blank=string.rep
local function header(event)
  -- Preset zero, no camera confinement rectangle at 0x20.
  return words(0,2,0,6,7,9,10,11,12,13,65535,event)..blank("\0",8)..words(65535)..blank("\0",14)
end
local function door(zone,anchor,x,y,dir)
  return words(zone,anchor,dir,0,x*16,0,y*16,1,1,0)
end
local block="WB"..words(3,20,0,20,0,8216,0,8220,0,32,32)..
  words(0,0,0,1,0,0,4,0)..blank("\0",8180)
local actor=words(8,101,0,0,73,4,2)..blank("\0",14)..words(4,4,0,0)
local trigger=words(42,1,201,0,0,5,6,4,1,0,0)
local events=words(82,0,256,257)..actor..door(1,0,5,5,2)..trigger
local data={
  ["a/0/6/0"]={words(200,0,8192)..blank("\0",12)..words(4640)..blank("\0",24)},
  ["a/0/1/0"]={words(65535,0,0,0,0,0,0,0)},
  ["a/0/1/2"]={header(0)..header(1)},
  ["a/0/4/8"]={words(1,0,101)..blank("\0",14)..words(24)..blank("\0",10)},
  ["a/0/0/9"]={words(1,0,2,1,0,0,0,0,0,0,1,0)},
  ["a/0/0/8"]={block},
  ["a/1/2/5"]={events,words(24,0,0,1)..door(0,0,38,5,1)},
  ["a/2/2/9"]={""},
}
local cart={}
function cart:archive(path) return {count=#data[path]} end
function cart:member(path,id) return assert(data[path][id+1]) end
local f=Field.new(cart)
local p={map="zone:0",x=30,y=3,dir="right",stage=6,flags={},vars={}}
T.eq(f:mapName(0),p.map,"canonical zone zero")
T.eq(f:mapName(2),nil,"invalid zone")
T.eq(f:zone("zone:01"),nil,"reject noncanonical name")
T.eq(f:tile(p,0,0),"wall","solid flag")
T.eq(f:tile(p,1,0),"grass","terrain")
T.eq(f:tile(p,-1,0),"wall","bounds")
T.eq(f:tile(p,4.2,0),"wall","fractional tile")
T.eq(f:tile(p,4,4),"actor","real object collision")
T.eq(f:objectAt(p,4,4).texture,24,"model ID to sprite")
T.eq(f:objectAt(p,4,4).script,4,"object script")
p.flags[73]=true
T.eq(f:tile(p,4,4),"floor","flag hides actor")
T.eq(f:triggerAt(p,5,6),nil,"locked trigger")
p.vars[201]=1
T.eq(f:triggerAt(p,8,6).script,42,"trigger rectangle")
T.eq(f:triggerAt(p,9,6),nil,"outside trigger")
T.same(f:tile(p,5,5),{map="zone:1",x=38,y=4,dir="up"},"linked warp")
local game={player=p,field=f}
local goal=Route.pick(game,Route.project(game,34,3))
T.check(goal.warp and goal.x==32,"tap beyond seam stops at first column")
local route=Route.plan(game,goal)
T.check(route.face=="right" and #route.nodes==2,"route stops before transition")
T.same(f:tile(p,32,3),{map="zone:1",x=32,y=3,dir="right",seamless=true},"east seam")
local warp=f:zone(p.map).warps[0]
warp.anchor=7
T.eq(f:tile(p,5,5),"wall","missing anchor")
warp.zone=55
T.eq(f:tile(p,5,5),"wall","missing destination")
data["a/1/2/5"][2]=""
T.eq(Field.new(cart):tile(p,5,5),"wall","truncated destination")
data["a/0/0/8"][1]=block:sub(1,200)
T.eq(Field.new(cart):tile(p,1,0),"wall","truncated grid")
local calls=0
game.field={tile=function() calls=calls+1 return "floor" end}
local far=Route.plan(game,{x=10000,y=30000})
T.check(far.short and calls<=4*4096,"bounded search on open map")
local rom=os.getenv("BLACK_ROM")
if rom then
  local file=assert(io.open(rom,"rb"))
  local field=Field.new(require("src.import.gen5.Cart").open(file:read("*a")))
  file:close()
  local stairs={map="zone:10",stage=5,x=11,y=7,flags={[541]=true}}
  T.eq(field:tile(stairs,10,2),"wall","blocking occupant on return stairs")
  stairs.services={objects={["zone:9"]={[2]={x=5,y=3,dir="down"},[3]={x=7,y=2,dir="down"}}}}
  T.same(field:tile(stairs,10,2),{map="zone:9",x=7,y=2,dir="left"},"stair uses saved actor placement")
  stairs.flags[541]=nil
  T.eq(field:tile(stairs,10,2),"wall","visible second occupant blocks stairs")
  local library={map="zone:18",stage=5,vars={[0x408a]=6},flags={}}
  local Services=require("src.core.game5.Services")
  Services.visit({player=library,field=field})
  T.eq(field:tile(library,12,9),"wall","no entry from behind the shelf")
  T.eq(field:objectAt(library,13,10).script,31,"last book")
  T.eq(field:tile(library,12,10),"sign","shelf blocks stairs")
  local moved={}
  for i=22,25 do moved[i]={x=i-8,y=10,height=0} end
  library.services.signs={[library.map]=moved}
  library.services.objects[library.map]={[3]={x=14,y=10}}
  library.vars[0x408a]=7
  T.check(Services.valid(library),"persist relocated signs")
  T.eq(field:tile(library,12,10),"floor","shelf moved")
  T.eq(field:tile(library,12,9).map,"zone:19","open stair")
  T.eq(field:objectAt(library,14,10).script,29,"moved shelf sign")
  T.eq(field:objectAt(library,16,10).id,24,"book retains its ID")
  moved[24].x=-1
  T.check(not Services.valid(library),"reject malformed sign coordinates")
  local player={map="zone:7",stage=5,vars={}}
  for row=1,3 do
    local y=44-10*row
    for x=9,15 do
      player.vars[0x4082]=row
      T.eq(field:tile(player,x,y),"wall","curtain closed")
      player.vars[0x4082]=row+1
      T.eq(field:tile(player,x,y),"floor","curtain open")
    end
  end
end
T.finish("Black field matrices and events")
