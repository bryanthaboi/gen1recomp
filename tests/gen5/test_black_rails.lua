-- Use the actual field and collision data, without loading a player save.
local path=os.getenv("BLACK_ROM")
if not path then return end
local T=require("tests.harness").suite("Black curved routes")
local Field=require("src.core.game5.Field")
local Rails=require("src.core.game5.field.Rails")
local file=assert(io.open(path,"rb"))
local cart=require("src.import.gen5.Cart").open(file:read("*a"))
file:close()
local field=Field.new(cart)
local p={map="zone:251",x=12,y=1,dir="up",stage=5,flags={},vars={}}
local dirs={left={-1,0},right={1,0},up={0,-1},down={0,1}}

local function walk(dir,n)
  for _=1,n or 1 do
    local kind,x,y,rail
    if p.rail then
      kind,x,y,rail=field:step(p,dir)
    else
      x,y=p.x+dirs[dir][1],p.y+dirs[dir][2]
      kind=field:tile(p,x,y)
    end
    if type(kind)=="table" then
      p.map,p.x,p.y,p.rail,p.dir=kind.map,kind.x,kind.y,kind.rail,kind.dir
    else
      assert(kind=="floor",("blocked %s from %s/%s %d,%d"):format(dir,p.map,tostring(p.rail),p.x,p.y))
      p.x,p.y,p.rail,p.dir=x,y,rail,dir
    end
    assert(field:tile(p,p.x,p.y)=="floor","cannot stand at destination")
  end
end
local function position(map,rail,x,y,dir)
  T.check(p.map==map and p.rail==rail and p.x==x and p.y==y and p.dir==dir,
    ("expected %s/%s %d,%d %s"):format(map,tostring(rail),x,y,dir))
end

local bridge=field:zone("zone:249")
local city=field:zone("zone:28")
T.eq(bridge.warps[0].y,-3,"signed bridge anchor")
T.eq(bridge.warps[1].y,-2,"opposite anchor")
T.eq(city.warps[9].y,-1,"city anchor")
T.eq(city.actors[0].y,-2,"signed actor lane")
T.eq(city.actors[10].y,-1,"second signed actor lane")
T.eq(city.signs[1].rail,2,"sign segment")
T.eq(city.triggers[1].y,-5,"signed trigger lane")
T.eq(city.triggers[1].height,8,"trigger extent")

-- A missing archive blocks the first warp before map or position changes.
local old=Field.new(setmetatable({archive=function(_,name)
  if name=="a/0/7/9" then error("missing archive") end
  return cart:archive(name)
end},{__index=cart}))
T.check(old:isRailMap("zone:249") and old:isRailMap("zone:28") and not old:isRailMap(p.map),
  "map type independent of archive")
local wall,reason=old:tile(p,12,0)
T.eq(wall,"wall","stop before unavailable route")
T.eq(reason,"Missing or damaged rail data. Please re-import Black.","re-import guidance")
T.eq(old:tile(p,12,1),"floor","last valid ground remains available")
position("zone:251",nil,12,1,"up")

walk("up")
position("zone:249",13,1,0,"up")
T.eq(field:tile(p,8,0),"wall","past line length")
T.eq(field:tile(p,1,-5),"wall","lane outside grid")
T.eq(field:tile(p,1,0.5),"wall","fractional lane")
T.eq(field:attribute(p,1,0),0,"rail attributes")
local wx,wy,wz=Rails.world(field,p,0,0)
T.same({wx,wy,wz},{89.3125,2,275.9375},"verified first node in world tiles")
walk("left",2)
position("zone:249",13,1,-2,"left")
walk("up",6)
T.eq(field:step(p,"up"),"wall","wide lane cannot enter narrower span")
walk("right",2)
walk("up")
position("zone:249",0,0,0,"up")
walk("down")
position("zone:249",13,7,0,"down")
walk("up",385)
position("zone:252",nil,9,10,"up")
walk("up",6)
walk("left",8)
position("zone:28",1,3,1,"left")
walk("down",2)
position("zone:28",1,3,-1,"down")
walk("left",2)
position("zone:28",2,0,-1,"left")
walk("right")
position("zone:28",1,4,-1,"right")
walk("right",2)
position("zone:252",nil,2,4,"right")
walk("right",7)
walk("down",7)
position("zone:249",12,3,0,"down")
walk("down",391)
position("zone:251",nil,13,1,"down")

local actor={map="zone:249",rail=19,x=39,y=0,stage=5,flags={},vars={}}
T.eq(field:step(actor,"left"),"actor","neighbor in negative lane blocks movement")
T.eq(field:objectAt(actor,39,-1).id,1,"correct actor")
T.eq(field:objectAt(actor,39,-1,18),nil,"other segments are independent")
local gate={map="zone:28",rail=4,x=24,y=-5,stage=5,flags={},vars={}}
T.eq(field:triggerAt(gate,24,-5),nil,"trigger still requires its script condition")
gate.vars[city.triggers[1].var]=city.triggers[1].value
T.eq(field:triggerAt(gate,24,-5).script,19,"trigger on correct segment")
gate.rail=3
T.eq(field:triggerAt(gate,24,-5),nil,"no trigger on neighboring segment")

-- A real occupant projected onto a landing blocks it, with no cache notice.
local occupied={map=p.map,x=p.x,y=p.y,stage=5,flags={},vars={},
  services={objects={["zone:249"]={}}}}
local occupant=bridge.actors[0]
local original=occupant.rail
occupant.rail=13
occupied.services.objects["zone:249"][0]={x=1,y=0,dir="up"}
local blocked,err=field:tile(occupied,13,0)
occupant.rail=original
T.eq(blocked,"wall","occupied landing rejected")
T.eq(err,nil,"ordinary obstruction has no re-import prompt")
T.finish()
