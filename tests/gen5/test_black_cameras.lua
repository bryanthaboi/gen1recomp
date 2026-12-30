-- Every zone picks its own field camera and the area it stays in.
local T=require("tests.harness")
local path=os.getenv("BLACK_ROM")
if not path then
  print("Black cameras skipped (set BLACK_ROM)")
  return
end
local f=assert(io.open(path,"rb"))
local cart=require("src.import.gen5.Cart").open(f:read("*a"))
f:close()
local field=require("src.core.game5.Field").new(cart)
local function view(map,x,y)
  local cx,cy,scale,s,c,inv=field:camera({map=map,x=x,y=y,flags={},vars={}},x,y)
  return cx,cy,scale,math.deg(math.atan2(s,c)),inv
end
local _,_,_,street=view("town",780,750)
local _,_,_,center=view("zone:1",8,10)
local _,_,_,hall=view("zone:136",31,46)
T.check(math.abs(street-52.6)<0.3,"streets keep the usual angle")
T.check(math.abs(center-31.8)<0.3,"Pokémon Centers are seen from lower down")
T.check(math.abs(hall-27)<0.3,"the League hall has its own angle")
local x0=view("zone:1",0,10)
T.eq(x0,(48-8)/16,"the view stops at the left edge of the Center")
local x1=view("zone:1",30,10)
T.eq(x1,(192-8)/16,"and at the right edge")
local x2=view("bedroom",0,5)
T.eq(x2,(72-8)/16,"the bedroom keeps its limits")
-- Castelia's street turns around the middle of the city, and the
-- bridge looks along its deck.
local Camera=require("src.core.game5.field.RailCamera")
local function rail(zone,line,x)
  return assert(Camera.frame(field,{map="zone:"..zone,rail=line,x=x,y=0,flags={},vars={}}))
end
local a,b=rail(28,2,0),rail(28,3,20)
T.check(math.abs(a.x-b.x)<1e-6 and math.abs(a.z-b.z)<1e-6,"the street keeps looking at one point")
T.check(math.abs(a.rx-b.rx)>0.5,"from the player's side")
local deck=rail(249,3,10)
T.check(math.deg(math.atan2(deck.s,deck.c))<35,"the bridge is seen from low behind the player")
local u,v=Camera.project(b,3,20,0)
T.check(u>100 and u<156 and v>80 and v<180,"the player stays in view")
T.finish("Black cameras")
