local T=require("tests.harness")
local path=os.getenv("BLACK_ROM")
if not path then print("Set BLACK_ROM to check Victory Road views") return end
local file=assert(io.open(path,"rb"))
local cart=require("src.import.gen5.Cart").open(file:read("*a"))
file:close()
local field=require("src.core.game5.Field").new(cart)
local Camera=require("src.core.game5.field.RailCamera")
local Route=require("src.core.game5.field.Route")
local Effects=require("src.core.game5.field.Effects")
local Road=require("src.core.game5.field.VictoryRoad")
local p={stage=5,flags={},vars={},dir="up"}
local g={player=p,field=field,mode="field",time=0}
function g:walk(dir) self.dir=dir end
local function tap(map,rail,x,y,u,v,dir)
  p.map,p.x,p.y,p.rail,g.dir="zone:"..map,x,y,rail,nil
  Route.tap(g,u,v)
  local r=assert(g.route)
  if map==214 and dir=="down" then
    local lip=assert(r.goal.lip)
    local sx,sy=Camera.lip(Camera.frame(field,p),lip)
    T.check(math.abs(sx-u)<0.5 and math.abs(sy-v)<0.5,"the visible lip is the first step down")
  end
  T.check(not r.short and #r.nodes==2 and r.nodes[2].dir==dir,"one action in "..map)
  Route.update(g,1/60)
  T.eq(g.dir,dir,"dispatched direction")
  if rail then
    local _,_,_,_,_,_,m=field:step(p,dir)
    m.elapsed=m.duration/2
    local cam=assert(Camera.frame(field,p,m))
    local tx,h,tz=Road.position(field,m)
    T.check(cam.x==tx and cam.y==h+3 and cam.z==tz,"interpolated camera above "..m.victory)
    T.same({cam.heroX,cam.heroY,cam.heroZ},{0,-48,0},"interpolated player on "..m.victory)
  end
end
tap(214,21,5,2,128,134,"down")
tap(214,1,0,0,103,123,"left")
tap(136,nil,32,55,128,161,"down")
tap(223,nil,5,8,128,130,"down")
for i=0,7 do
  local r=require("src.import.gen5.Binary").reader(cart:member("a/2/2/9",37+i))
  local id=i==0 and 162 or 167+i
  local clip
  for j=0,r.u16(2)/2-1 do
    local at=r.u32(4+j*4)
    if r.u16(at)==id then clip=Effects.clips(r,at+16,id,false) end
  end
  T.check(clip and clip.motion.frames==54 and clip.scripted==id,"gate clip "..i)
  p.map,p.flags="zone:"..(356+i),{}
  local prop={map=p.map,id=id,started=10}
  T.eq(Effects.propFrame(p,nil,id,54,11),0,"gate closed")
  p.flags[136+i]=true
  T.eq(Effects.propFrame(p,prop,id,54,11),30,"gate clip overrides saved flag")
  T.eq(Effects.propFrame(p,nil,id,54,11),53,"gate remains open")
end
T.finish("Black Victory Road views")
