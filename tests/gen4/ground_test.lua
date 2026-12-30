-- What steps stir up and what mirrors people, on the real maps.
local T=require("tests.harness").suite("HeartGold ground effects")
local rom=os.getenv("HEARTGOLD_ROM")
if not rom then T.finish();return end
local file=assert(io.open(rom,"rb"))
local cart=require("src.import.gen4.Cart").open(file:read("*a"))
file:close()
local Ground=require("src.core.game4.field.Ground")
local Grass=require("src.core.game4.field.Grass")
local Maps=require("src.core.game4.Maps")
local Movement=require("src.core.game4.field.Movement")
local Reflections=require("src.core.game4.Reflections")
local World=require("src.core.game4.World")
for id,row in pairs(Maps.all) do Maps[id]=row end
local w=World.new(cart)
w:setPlayer({flags={},taken={}})
local ground=Ground.new(cart,w)
local tick=1/30
local function kinds(map,time)
  local list={}
  ground:each(map,time,function(what,at) list[#list+1]=(what.sheet or what.model==0x1d and "rings" or "?")..at end)
  table.sort(list)
  return table.concat(list," ")
end

-- A puddle and plain ground near it.
T.eq(w:tile(29,1344,53)%256,22,"the puddle is there")
local dry
for x=1330,1350 do for z=45,60 do if (w:tile(29,x,z) or 1)==0 then dry=dry or {x=x,z=z} end end end
ground:step({map=29,x=1344,z=53},{x=1345,z=53},0,8)
T.eq(kinds(29,0),"rings0","leaving a puddle makes rings")
T.eq(kinds(29,5*tick),"rings5","which spread")
ground.list={}
ground:step({map=29,x=dry.x,z=dry.z},{map=29,x=1344,z=53},0,8)
T.eq(kinds(29,7*tick),"","stepping into one makes none on the way")
T.eq(kinds(29,8*tick),"rings0","but at its end")
T.check(ground.list[1].y==8 and ground.list[1].z==53*16+9,"below the surface")
T.eq(kinds(29,3),"","they go out")
T.eq(#ground.list,0,"and are forgotten")
ground:step({map=29,x=dry.x,z=dry.z},{x=dry.x+1,z=dry.z},0,8)
T.eq(#ground.list,0,"plain ground stays still")

-- Jumps.
ground:land(29,dry.x,dry.z,16,1)
T.eq(kinds(29,1).." "..kinds(29,1+8*tick),"dust0 dust8","dust where a jump ends")
T.eq(kinds(29,1+9*tick),"","for nine ticks")
ground:land(454,5,9,16,0)
T.eq(kinds(454,0),"","none on ice")
local p={x=dry.x,z=dry.z,dir="down",sprite=0}
local tracks={Movement.start(p,{{49,2}})}
local time,puffs=0,0
repeat
  ground:script(29,tracks,time)
  time=time+tick
  local done=Movement.update(tracks,tick)
  if kinds(29,time):find("dust0") then puffs=puffs+1 end
until done
T.eq(puffs,2,"dust after each hop of a script")
ground.list={}
p.hidden=true
tracks={Movement.start(p,{{49,1}})}
ground:script(29,tracks,0)
T.eq(#ground.list,0,"nobody sees who jumps, no dust")

-- Shallow water by the sea.
T.check(ground:foam(75,{x=177,z=340}),"foam around the feet")
T.check(ground:foam(75,{x=176.5,z=340,target={x=177,z=340}}),"from the start of the step into it")
T.check(not ground:foam(75,{x=177,z=340,jump=4}),"not in the air")
T.check(not ground:foam(29,dry),"not on land")
local grass=Grass.new(cart,w)
for _,row in ipairs({{"foam",32,32,11},{"dust",16,16,8},{"bud",16,32,9}}) do
  local pose=grass:frame(row[1],0)
  T.check(pose.width==row[2] and pose.height==row[3] and grass:frame(row[1],row[4]),"the pictures of "..row[1])
end

-- Shadows.
T.check(ground:dark(29,{x=1344,z=53}) and not ground:dark(29,dry),"no shadow on a puddle")
T.check(ground:dark(29,{x=dry.x,z=dry.z,target=dry,from={x=1344,z=53}}),"nor on the step out of it")
T.check(Ground.shade(0) and Ground.shade(428) and not Ground.shade(270) and not Ground.shade(251),"things cast none")
T.check(Ground.mirrored(0) and Ground.mirrored(270) and not Ground.mirrored(251),"but some are mirrored")

-- Mirrors: the floor of the Hall of Fame, a puddle, a river and ice.
local function seen(map,x,z,more)
  local a={x=x,z=z}
  for k,v in pairs(more or {}) do a[k]=v end
  return Reflections.seen(w,map,a)
end
local function find(map,kind,x1,x2,z1,z2)
  for z=z1,z2 do for x=x1,x2 do
    if (w:tile(map,x,z) or 0)%256==kind and (w:tile(map,x,z-1) or 0)%256~=kind then return x,z end
  end end
end
local hall=seen(306,1,3)
T.check(hall and hall.depth==14 and Reflections.width(hall,5)==1,"a polished floor holds still")
local pool=seen(29,1344,52)
T.check(pool and pool.depth==20,"a puddle shows who stands behind it")
T.eq(table.concat({Reflections.width(pool,0),Reflections.width(pool,8),Reflections.width(pool,24),Reflections.width(pool,32)}," "),
  "1 1.125 0.875 1","and sways")
local x,z=find(34,16,550,575,340,360)
T.check(seen(34,x,z-1) and seen(34,x,z-1).depth==14,"a river too")
T.check(seen(34,x,z,{surf=true,y=20}),"with somebody on it")
T.check(not seen(34,x,z,{y=20}),"but nobody in the air above")
T.check(seen(454,5,9),"ice too")
T.check(not seen(29,dry.x,dry.z),"plain ground doesn't")
-- 1344,53 is a puddle with ground north of it: from its side only a large one.
local side
for zz=45,60 do for xx=1330,1350 do
  local function wet(ax,az) return seen(29,ax,az-1)~=nil end
  if not side and not wet(xx,zz) and not wet(xx,zz+1) and wet(xx+1,zz) then side={xx,zz} end
end end
T.check(side and not seen(29,side[1],side[2]) and seen(29,side[1],side[2],{large=true}),"a very large Pokémon beside it as well")

-- An Apricorn grows back in sight.
local tree={x=dry.x,z=dry.z}
ground.list={}
ground:tree(29,tree,true,0)
T.eq(#ground.list,0,"a bare tree does nothing")
ground:tree(29,tree,false,1)
T.eq(kinds(29,1).." "..kinds(29,1+8*tick).." "..kinds(29,1+9*tick).." "..kinds(29,1+19*tick),"bud1 bud9 bud1 bud4",
  "the new Apricorn sparkles, faster in the middle")
T.eq(kinds(29,1+37*tick),"","for 37 ticks")
ground:tree(29,{x=1,z=1},false,1)
T.eq(#ground.list,0,"one that was there all along doesn't")
T.finish()
