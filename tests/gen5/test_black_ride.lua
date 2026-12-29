-- The Bicycle, and the player on water: overlay 21 0x021d890c and 0x02188bf8.
local path=os.getenv("BLACK_ROM")
if not path then print("Black riding skipped (set BLACK_ROM)") return end
love=require("tests.love_stub")
local T=require("tests.harness")
local file=assert(io.open(path,"rb"))
local cart=require("src.import.gen5.Cart").open(file:read("*a"))
file:close()
local Ride=require("src.core.game5.field.Ride")
local Profile=require("src.core.game5.Profile")
local Inventory=require("src.core.game5.Inventory")
local Story=require("src.core.game5.Story")
local field=require("src.core.game5.Field").new(cart)
local battle=require("src.core.game5.Battle").new(cart)

local p=Profile.new()
p.name,p.stage,p.starter="Metro",5,498
p.party={battle:mon(498,20)}
p.map,p.x,p.y,p.dir="town",782,750,"down"
local g={player=p,field=field,battle=battle,time=0,effects={}}
g.audio={effect=function(_,id) g.effects[#g.effects+1]=id end}
function g:music(id) self.song=id end

T.check(Inventory.usable(cart,450),"the Bicycle can be used from the Bag")
local quiet=Story.fieldMusic(g)
T.check(Ride.toggle(g) and p.cycling==true,"get on in town")
T.eq(g.effects[1],0x55f,"bell")
T.eq(g.song,1012,"cycling song")
T.eq(p.services.postgame.records[3],1,"times ridden")
T.check(Profile.valid(p,field,battle),"a riding player can be saved")
p.cycling=1
T.check(not Profile.valid(p,field,battle),"malformed riding state refused")
p.cycling=true
T.same({Ride.sprite(field,p,"left",1,true,1)},{7,7,0,0},"boy pedals left")
T.same({Ride.sprite(field,p,"left",1,false,0)},{7,14,0,0},"boy stands left")
p.gender="girl"
T.eq(Ride.sprite(field,p,"up",1,true,0),10,"girl's sheet")
p.gender="boy"
Ride.arrive(g)
T.eq(p.cycling,true,"keep riding outdoors")
T.check(Ride.toggle(g) and p.cycling==nil,"get off")
T.eq(g.song,quiet,"town song returns")
T.eq(#g.effects,1,"no bell when getting off")
T.eq(p.services.postgame.records[3],1,"getting off isn't counted")

p.cycling,p.map=true,"lab"
Ride.arrive(g)
T.eq(p.cycling,nil,"no riding indoors")
T.check(not Ride.toggle(g) and p.cycling==nil,"can't get on indoors")

p.map,p.x,p.y="zone:240",794,290
p.services.surf=p.map
T.check(not Ride.toggle(g),"can't get on in the water")
T.eq(Story.fieldMusic(g),field:zone(p.map).rideMusic and 1013,"surfing song")
T.eq(Ride.sprite(field,p,"right",1,false,0),8,"boy on water")
Ride.update(g,1/30)
local low,high=9,0
for _=1,60 do
  Ride.update(g,1/30)
  low,high=math.min(low,field.float.bob),math.max(high,field.float.bob)
end
T.same({low,high},{1,4},"height of the waves")
T.eq(field.float.lag,0,"no wake when still")
for _=1,8 do
  p.x=p.x+1
  for i=1,8 do
    g.motion={x=-1,y=0,elapsed=i/30,duration=8/30}
    Ride.update(g,1/30)
  end
end
g.motion=nil
T.eq(field.float.lag,64,"longest wake")
for _=1,8 do Ride.update(g,1/30) end
T.eq(field.float.lag,32,"the wake catches up")
local drawn={}
Ride.draw({field=field,cart=cart},p,1,function(bytes) return {size=#bytes} end,function() end,
  function(parts,dx,dy,dz,angle,size) drawn[#drawn+1]={dx,dz,angle,size} assert(parts.size>0 and dy) end)
T.same(drawn,{{0,0,0,1},{0,-14,math.pi,0.5}},"Pokémon and wake")
p.services.surf=nil
Ride.update(g,1/30)
T.eq(field.float,nil,"back on foot")
T.eq(Ride.sprite(field,p,"right",1,false,0),nil,"walking sprite")
p.services.dive={x=794,y=290}
T.eq(Ride.sprite(field,p,"up",1,false,0),8,"boy at the sea floor")
T.finish("Black riding")
