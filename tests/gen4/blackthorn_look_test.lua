-- HEARTGOLD_ROM=/path/to/your.nds luajit tests/gen4/blackthorn_look_test.lua
-- What Blackthorn Gym looks and sounds like: where the platforms are drawn and
-- how they turn, the magma, and that a step onto a button counts for nothing.
local T=require("tests.harness").suite("HeartGold Blackthorn look")
local rom=os.getenv("HEARTGOLD_ROM")
if not rom or rom=="" then T.finish();return end
local Maps=require("src.core.game4.Maps")
for id,row in pairs(Maps.all) do if Maps.region[id]=="blackthorn" then Maps[id]=row end end
local f=assert(io.open(rom,"rb"))
local cart=require("src.import.gen4.Cart").open(f:read("*a"))
f:close()
local Gym=require("src.core.game4.BlackthornGym")
local check,eq=T.check,T.eq

local original=love
local function noop() end
local offset,drawn={0,0,0},{}
local function resource()
  return {setPixel=noop,setFilter=noop,setWrap=noop,release=noop,
    send=function(_,name,v) if name=="offset" then offset=v end end,
    setTexture=function(self,t) self.texture=t end,getTexture=function(self) return self.texture end,
    setVertices=function(self,v)
      self.vertices={}
      for i,p in ipairs(v) do self.vertices[i]={unpack(p)} end
    end}
end
love={
  graphics={newImage=resource,newQuad=resource,newShader=resource,
    newCanvas=function() local c=resource(); c.canvas=true; return c end,
    newMesh=function() local m=resource(); m.mesh=true; return m end,
    getSystemLimits=function() return {multicanvas=4} end,
    getSupported=function() return {multicanvasformats=true} end,
    getCanvasFormats=function() return {rgba16f=true} end,
    setCanvas=noop,clear=noop,push=noop,pop=noop,scale=noop,translate=noop,
    setShader=noop,setDepthMode=noop,setMeshCullMode=noop,setColor=noop,setBlendMode=noop,
    getColor=function() return 1,1,1,1 end,rectangle=noop,ellipse=noop,line=noop,
    setLineStyle=noop,setLineWidth=noop,
    draw=function(v) if v.mesh and v.vertices then drawn[#drawn+1]={v=v.vertices,at=offset,mesh=v} end end},
  image={newImageData=resource},
}
local Scene=require("src.core.game4.Scene")
local world=require("src.core.game4.World").new(cart)
local p={map=Gym.map,x=13,z=40,sprite=97,flags={},vars={},trainers={},fieldVersion=2}
world:setPlayer(p)
Gym.reset(p)
local scene=Scene.new(cart,world)
-- The box around each platform in tiles, from the middle of the player's.
local function look()
  drawn={}
  scene:update(0)
  scene:draw(p.map,p.x,p.z,{{x=p.x,z=p.z,dir="up",sprite=97,frame=0}},0)
  local list,by,shade={},{},{}
  for _,part in ipairs(scene.objects.shadow) do shade[part.mesh]=true end
  for _,d in ipairs(drawn) do if not shade[d.mesh] then
    local key=table.concat(d.at,",")
    local b=by[key]
    if not b then
      b={1e9,-1e9,1e9,-1e9}
      by[key]=b
      list[#list+1]=b
    end
    for _,v in ipairs(d.v) do
      local x,z=(v[1]+d.at[1])/16,(v[3]+d.at[3])/16
      b[1],b[2],b[3],b[4]=math.min(b[1],x),math.max(b[2],x),math.min(b[3],z),math.max(b[4],z)
    end
  end end
  return list
end
local function near(b,x1,x2,z1,z2,label)
  check(b and math.abs(b[1]-x1)<0.1 and math.abs(b[2]-x2)<0.1 and math.abs((b[4]-b[3])-(z2-z1))<0.1,
    label..(b and (": %.2f %.2f, %.2f %.2f"):format(b[1],b[2],b[3],b[4]) or ": nothing"))
end
local first=look()
eq(#first,3,"three platforms")
near(first[1],0-43/16,0+43/16,0,118/16,"the first lies as it began")
near(first[2],9-13-91/16,9-13+43/16,0,70/16,"the second has turned once")
near(first[3],14-13-43/16,14-13+43/16,0,118/16,"and the third not")
local south=(first[1][3]+first[1][4])/2
p.blackthornGym[1].turn=1
local once=look()
near(once[1],-75/16,43/16,0,86/16,"after a turn it reaches to the west")
p.blackthornGym[1].turn=2
local twice=look()
near(twice[1],-43/16,43/16,0,118/16,"after two it lies the other way round")
check((twice[1][3]+twice[1][4])/2<south-1.9,"with its long side to the north")
-- In the middle of a push and of a turn.
p.blackthornGym[1].turn=0
p.x,p.z=13,75
local game={player=p,world=world,effect=noop}
local ride=Gym.ride(game,3,"left")
for _=1,3 do ride:update(1/30) end
eq(select(1,Gym.place(world,3)),13,"a tile to the left")
near(look()[3],1-43/16,1+43/16,0,118/16,"and the camera goes along with the player")
world.ride=nil
look()
do
  local own,shadow,buttons={},nil,nil
  for _,part in ipairs(scene.objects.shadow) do own[part.mesh]=true end
  for _,d in ipairs(drawn) do
    local low,high=1e9,-1e9
    for _,v in ipairs(d.v) do low,high=math.min(low,v[2]),math.max(high,v[2]) end
    if own[d.mesh] then shadow=low+d.at[2]
    elseif low==1 and high==1 then buttons=math.max(buttons or -1e9,1+d.at[2]) end
  end
  check(shadow and buttons and shadow>buttons,"the shadow falls on a button too")
end
love=original

-- The step onto a button doesn't count for the partner's friendship.
do
  local Run=require("tests.gen4.support.field_run")
  local Follower=require("src.core.game4.field.Follower")
  local p=require("tests.gen4.support.goldenrod_save")(0,155)
  for _,id in ipairs({110,111,112,117,119}) do p.trainers[tostring(id)]=true end
  p.map,p.x,p.z=Gym.map,13,87
  local r=Run.new(cart,p)
  local step,counted=Follower.step,0
  Follower.step=function(...) counted=counted+1;return step(...) end
  for _=1,11 do r:press("up") end
  check(r:at(Gym.map,13,76) and counted>=9,"steps count on the way")
  local before=counted
  r:press("up")
  check(r:at(Gym.map,13,75) and counted==before,"but not the one onto the button")
  r:press("down")
  eq(counted,before+1,"and the next one does")
  -- The magma is heard, more quietly far away from it.
  local heard
  r.game.audio.ambient=function(_,...) heard=table.concat({...}," ") end
  local kinds={}
  for z=2,87 do for x=4,24 do
    local kind,range=r.w:soundplate(Gym.map,x,z)
    if kind==6 and not kinds[range] then
      kinds[range]=true
      r.p.x,r.p.z=x,z
      require("src.core.game4.field.Sound").ambient(r.game)
      eq(heard,range==1 and "2145 96 64" or "2145 108 32","magma, range "..range)
    end
  end end
  check(kinds[1] and kinds[2],"near and far")
end

T.finish()
