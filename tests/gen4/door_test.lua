-- HEARTGOLD_ROM=/path/to/your.nds luajit tests/gen4/door_test.lua
local T=require("tests.harness").suite("HeartGold door transitions")
local Door=require("src.core.game4.field.Door")
local Threshold=require("src.core.game4.field.Threshold")
local Game=require("src.core.Game4")
local World=require("src.core.game4.World")
local Nitro=require("src.core.game4.Nitro")
local Binary=require("src.import.gen5.Binary")

local g=Game.new()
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

local path=os.getenv("HEARTGOLD_ROM")
if not path or path=="" then T.finish();return end
local file=assert(io.open(path,"rb"))
local cart=require("src.import.gen4.Cart").open(file:read("*a"))
file:close()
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
    local camera=door:camera({inv=1/667,near=150,angle=0xDD62})
    T.check(not door.clip and camera.angle>0xDD62 and camera.y>0,"tower pan before opening")
    ticks(12)
  else
    ticks(9.5)
  end
  local closed=pose(door)
  ticks(door.open.frames)
  local open=pose(door)
  T.check(not matches(closed,open),"geometry or texture changed "..label)
  T.eq(hero().z,z+1,"step starts only after opening")
  ticks(4)
  T.check(hero().z==z+0.5 and hero().frame>0 and not hero().hidden,"step in "..label)
  ticks(9)
  T.check(hero().hidden and p.map==map and g.motion.opacity==0.5,"hide before switching maps")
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
  T.check(g.motion.opacity==1 and g.motion.shutter==96,"99 display frames fully black")
  ticks(2.5)
  T.eq(g.motion.shutter,48,"center-out shutter at half time")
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
