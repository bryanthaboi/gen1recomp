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
T.finish("Black cameras")
