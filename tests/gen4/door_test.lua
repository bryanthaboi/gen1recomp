-- Set HEARTGOLD_ROM or SOULSILVER_ROM before running.
local Johto=require("tests.gen4.support.johto")
local T=require("tests.harness").suite(Johto.label.." door transitions")
local Door=require("src.core.game4.field.Door")
local Threshold=require("src.core.game4.field.Threshold")
local Game=require("src.core.Game4")
local World=require("src.core.game4.World")
local Nitro=require("src.core.game4.Nitro")
local Binary=require("src.import.gen5.Binary")

local g=Game.new(Johto.version)
local p={map=35,x=519,z=269,dir="left",sprite=0,playtime=0,settings={}}
g.player=p
g.input:init(true)
local sounds={}
g.audio={effect=function(_,id) sounds[#sounds+1]=id end}
g.world={tile=function() return 0 end,objects=function() return {} end}
function g:place() self.motion=nil end
local function ticks(n) g:updateMotion(n/30) end
local function hero() return g:cast()[1] end
local gate={map=97,fromX=518,fromZ=269,toX=10,toZ=4,dir="left",x=9,z=4,warp=true}
g:keypressed("left")
g.input:step()
g.motion=Threshold.new(g,gate,1,8)
ticks(4)
T.check(hero().x==518.5 and p.x==519 and hero().frame==1,"walk over gate threshold")
ticks(7)
T.check(p.map==35 and g.motion.opacity==0.5,"fade out after moving")
g:action("z")
g:action("right")
T.check(not g.buffer,"input during transition is not replayed")
ticks(3)
T.check(p.map==97 and g.motion.opacity==1 and hero().x==10,"load destination at black")
ticks(4)
T.check(hero().x==9.5 and g.motion.opacity<0.5,"walk out during fade in")
ticks(4)
T.check(not g.motion and p.x==9 and not g.blockedDir,"gate leaves forward movement available")
T.same(sounds,{1538},"no door sound for unanimated gate")

-- A held key survives the warp and any script at the destination. A
-- released key must not be replayed as a second step.
local function noop() end
g.scene={lifting=noop,update=noop}
g.events={checkFrame=true,update=noop,step=noop}
function g.world:step(map,x,z,dir)
  assert(dir=="left")
  return {map=map,x=x-1,z=z,dir=dir}
end
g:step(1/60)
T.check(not g.motion,"let map entry scripts run first")
g.events.checkFrame=nil
g:step(1/60)
T.check(g.motion and g.motion.dest.x==8,"held direction continues without a second press")
g:keyreleased("left")
for _=1,20 do g:step(1/60) end
T.check(p.x==8 and not g.motion,"release finishes only the current tile")

local Passage=require("src.core.game4.field.Passage")
local Trail=require("src.core.game4.field.Trail")
local Maps=require("src.core.game4.Maps")
local field={inv=1/666.922119,near=150,angle=0xDD62,fov=0x5C1}
-- Goldenrod's gates lead outside without a door.
local out={map=35,fromX=10,fromZ=4,toX=518,toZ=269,dir="right",x=518,z=269,warp=true}
p.map,p.x,p.z,p.dir=97,10,4,"right"
g.motion=Threshold.new(g,out,1,8)
ticks(9)
T.check(g.motion:camera(field)==field and not g.motion.wipe,"a gate goes dark without the camera")
ticks(1)
T.check(p.map==35 and g.motion:camera(field).fov==0x5C1-80,"outside the camera starts close")
T.check(g.motion.wipe=="right" and g.motion.wiped==0,"the picture opens against the way of the player")
ticks(3)
T.eq(g.motion:camera(field).fov,0x5C1-80,"the camera waits for the wipe")
ticks(5)
T.check(g.motion:camera(field).fov==0x5C1-48,"then draws back")
ticks(4)
T.check(not g.motion and p.x==518,"and lets the player go from the gate's mouth")
g.motion=nil
local function area(kind,k)
  local n=0
  Passage.wipe(kind,k,function(_,_,w,h) n=n+w*h end)
  return n
end
T.same({area("up",0),area("up",3),area("down",5),area("left",3),area("right",3),area("left",6)},
  {256*192,256*96,256*32,(256-127)*192,127*192,0},"straight wipes")
T.check(area("circle",0)==192 and area("circle",3)>256*192-math.pi*128*128 and area("circle",6)==256*192,"round wipe")
local cave,road
for id,row in pairs(Maps) do
  if type(id)=="number" and row.kind==3 then cave=id elseif type(id)=="number" and row.kind==2 then road=id end
end
T.same({Passage.leaving(cave,road),Passage.leaving(road,cave),Passage.arriving(cave,road,"down")},{"light","circle","light"},"cave mouths")
T.check(not Passage.leaving(cave,cave) and not Passage.arriving(road,cave,"up"),"no wipe between caves")
T.same({Passage.closer(0),Passage.closer(8),Passage.closer(20),Passage.wider(-1),Passage.wider(0),Passage.wider(5),Passage.wider(6,6),Passage.wider(11,6)},{12,108,108,96,80,0,80,0},"steps of the lens")
local trail,high=Trail.new(),{}
for i=0,30 do high[i]=trail:height(i/30,0,math.min(8,i),i/8) end
T.check(high[6]==0 and math.abs(high[10]-4)<1e-6 and math.abs(high[14]-8)<1e-6,"the camera climbs six ticks late")
T.eq(trail:height(31/30,40,50,0),50,"another place starts level")
T.eq(trail:height(32/30,40,60,0,true),60,"a ladder takes the camera along")

local cart=Johto.open()
if not cart then T.finish();return end
g.cart,g.world=cart,World.new(cart)
local w=g.world
local sets={}
local function pose(door)
  local area=door.cell.area
  if not sets[area] then
    local header=Binary.reader(cart:member("a/0/4/2",area))
    sets[area]=Nitro.textures(cart:member("a/0/7/0",header.u16(0)))
  end
  local out={}
  for _,part in ipairs(door:sample(sets[area])) do
    for _,v in ipairs(part.vertices) do
      assert(#v==12)
      for i=1,5 do out[#out+1]=v[i] end
    end
  end
  return out
end
local function matches(a,b)
  for i,v in ipairs(a) do if math.abs(v-b[i])>0.001 then return false end end
  return #a==#b
end

-- Each exterior placement in this milestone, including multiple copies
-- of a model within one cell and the gym's prop across a cell boundary.
local outside={inv=1/666.922119,near=150,angle=0xDD62,fov=0x5C1}
local placements={{60,695,396,24},{60,684,393,26},{60,690,407,25},{60,679,405,25},
{67,547,399,50},{67,558,401,50},{67,567,405,50},{67,555,391,15},{67,564,391,15},
{34,568,294,50},{34,555,355,50},{73,459,254,57},{73,484,277,57},
{73,469,257,15},{73,497,271,15},{73,479,257,16},{73,495,257,60},{73,487,228,61}}
for _,item in ipairs(placements) do
  local map,x,z,id=unpack(item)
  local label=map.."/"..x.."/"..z
  p.map,p.x,p.z=map,x,z+1
  sounds={}
  g:walk("up")
  local motion=assert(g.motion)
  local door=assert(motion.door)
  T.eq(door.id,id,"ROM prop "..label)
  T.check(not door:matches(door.cell,door.offset+48),"exclude adjacent placements")
  if id==61 then
    ticks(12)
    local camera=motion:camera(outside)
    T.check(not door.clip and camera.angle==0xDD62+1424 and camera.fov==0x5C1 and camera.far==1110
      and math.abs(camera.y-93.2976/2)<0.001 and math.abs(camera.z+35.9836/2)<0.001 and not motion:rest(),
      "tower pan before opening")
    ticks(12)
  else
    ticks(9.5)
  end
  local closed=pose(door)
  local rx,rz=motion:rest()
  T.check(rx==x and rz==z+1,"the camera stays outside "..label)
  if id==61 then T.eq(motion:camera(outside).angle,0xE882,"the tower camera stays up")
  else T.eq(motion:camera(outside).fov,0x5C1-12,"closer from the first tick "..label) end
  ticks(door.open.frames)
  local open=pose(door)
  T.check(not matches(closed,open),"geometry or texture changed "..label)
  T.eq(hero().z,z+1,"step starts only after opening")
  ticks(4)
  T.check(hero().z==z+0.5 and hero().frame>0 and not hero().hidden,"step in "..label)
  ticks(9)
  T.check(hero().hidden and p.map==map and g.motion.opacity==0.5,"hide before switching maps")
  if id~=61 then T.eq(motion:camera(outside).fov,0x5C1-108,"nine steps closer "..label) end
  ticks(3)
  T.check(g.motion.opacity==1 and p.map~=map and hero().z==p.z and p.z==motion.dest.toZ,"transfer at black")
  if g.motion.card then ticks(109) -- the picture of Sprout Tower comes first
  else
    local blackFrames=p.map==61 and 94 or 87
    ticks((blackFrames-1)/2)
    T.check(g.motion.opacity==1 and hero().z==p.z,blackFrames.." display frames fully black")
    ticks(0.5)
    T.check(g.motion.opacity<1 and hero().z==p.z,"reveal on mat, no extra step")
    ticks(5)
  end
  T.check(not g.motion and p.dir=="up" and w:canStand(p.map,p.x,p.z),"interior landing")
  local mat=w:step(p.map,p.x-1,p.z,"right")
  T.check(mat and not mat.warp and w:canStand(mat.map,mat.x,mat.z),"lateral mat crossing")
  T.check(w:step(mat.map,mat.x,mat.z,"down").warp,"leave mat facing south")
  g:walk("down")
  ticks(9)
  local poseOnMat=hero()
  T.check(g.motion:position(poseOnMat)==0 and poseOnMat.z==p.z,
    "keep both player and partner still while fading out")
  ticks(4)
  door=assert(g.motion.door)
  T.check(hero().hidden and p.map==map and g.motion.opacity==1,"hidden until exterior opens")
  ticks(49)
  -- src/field_transition_effects.c:123: the tower counts as a cave.
  T.check(g.motion.opacity==1 and g.motion.shutter==(id~=61 and 96 or nil) and g.motion.pale==(id==61 or nil),
    "99 display frames fully covered")
  ticks(2.5)
  if id==61 then T.eq(g.motion.opacity,0.5,"white fade at half time")
  else T.eq(g.motion.shutter,48,"center-out shutter at half time") end
  T.eq(g.motion:camera(outside).fov,0x5C1-(id==61 and 32 or 80),"the camera waits for the shutter "..label)
  ticks(door.open.frames+2)
  T.check(not hero().hidden and hero().z==z+0.5 and hero().dir=="down","step out "..label)
  ticks(4)
  T.check(door.clip==door.close and matches(open,pose(door)),"closing starts open "..label)
  ticks(door.close.frames-1)
  T.check(matches(closed,pose(door)),"last pose matches closed mesh "..label)
  ticks(1)
  T.check(not g.motion and p.x==x and p.z==z+1 and not g.blockedDir,"return to street")
  local automatic=id==15 or id==16
  T.same(sounds,automatic and {1543,1538,1543} or {1540,1538,1540,1542},"one sound per phase")
end

-- src/field/field_control.c:532: whoever leaves a gate sideways stands in its
-- mouth, and only a step against the wall there leads back in.
for _,gate in ipairs({{97,10,"right",35,518},{97,1,"left",73,511},{98,10,"right",36,454},{149,1,"left",40,447}}) do
  local inside,x,dir,map,mouth=unpack(gate)
  local back=dir=="right" and "left" or "right"
  local out=w:step(inside,x,7,dir)
  local label=" "..inside.." to "..map
  T.same({out.map,out.x,out.toX,out.dir},{map,mouth,mouth,dir},"stop in the mouth of the gate"..label)
  local on=w:step(map,mouth,out.z,dir)
  T.check(on and not on.warp and math.abs(on.x-mouth)==1,"walk on from it"..label)
  local home=w:step(map,on.x,out.z,back)
  T.check(home and not home.warp and home.x==mouth,"stand in it again"..label)
  home=w:step(map,mouth,out.z,back)
  T.check(home and home.warp and home.map==inside and home.x==x and home.dir==back,"and go back in"..label)
end
local side=w:step(62,12,6,"right")
T.same({side.map,side.x,side.z,side.dir},{60,688,392,"right"},"Elm's side door")

-- NPC scripts load a tagged door independently of the player's path.
p.map=60
local s={p=p,game=g,get=function(_,n) return n end}
local script=coroutine.wrap(function()
  Door.command(s,307,21,12,12,9,77)
  Door.command(s,310,77)
  Door.command(s,308,77)
  coroutine.yield("move")
  Door.command(s,311,77)
  Door.command(s,308,77)
  Door.command(s,309,77)
end)
local wait,length=script()
T.check(wait=="wait" and length==8/30 and g.scriptDoor.id==26,"Elm opens the lab door")
T.check(script()=="move" and g.scriptDoor.frame==7,"hold open while walking")
T.eq(script(),"wait","wait for closing")
script()
T.check(not g.scriptDoor,"release the script door")
T.finish()
