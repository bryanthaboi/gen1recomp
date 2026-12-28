-- luajit tests/gen4/ecruteak_gym_test.lua
-- HEARTGOLD_ROM=/path/to/your.nds luajit tests/gen4/ecruteak_gym_test.lua
local T = require("tests.harness").suite("HeartGold Ecruteak Gym")
local Gym = require("src.core.game4.EcruteakGym")

-- Damaged saves and new visits start with all four lights on.
for _, bad in ipairs({false,3,{},{out=4},{out={true,true,true}},{out={true,1,false,false}}}) do
  local p = {ecruteakGym=bad or nil}
  T.same(Gym.state(p),{out={false,false,false,false}},"a damaged state is replaced")
end
local p = {ecruteakGym={out={false,true,false,false}}}
T.check(Gym.isOut(p,3) and not Gym.isOut(p,2) and not Gym.isOut(p,1) and not Gym.isOut(p,6),
  "lights belong to objects 2-5")

local log, world = {}, {player=p}
local game = {player=p,world=world,effect=function(_,id) log[#log+1]=id end}
T.eq(Gym.light(world,3),nil,"a light that is out is not drawn")
T.check(not pcall(Gym.snuff,game,1),"Morty has no light of his own")
-- Task_ExtinguishCandle: 31 updates of delay, then a half, a third, a quarter.
local task, sizes, ticks = Gym.snuff(game,4), {}, 0
repeat
  local done = task:update(1/30+1e-9)
  ticks = ticks+1
  if ticks==30 then T.eq(#log,0,"silent before it goes out") end
  if not done then sizes[ticks] = Gym.light(world,4) end
until done or ticks>60
T.eq(ticks,35,"length of the effect")
T.same(log,{2308},"one sound")
T.eq(table.concat({sizes[31],sizes[32]*2,sizes[33]*3,sizes[34]*4}," "),"1 1 1 1","sizes on the way out")
T.check(Gym.isOut(p,4) and not world.snuff and Gym.light(world,4)==nil,"it stays out")
T.eq(Gym.light(world,2),1,"the others burn on")
Gym.reset(p)
T.eq(Gym.light(world,4),1,"coming back relights it")

local rom = os.getenv("HEARTGOLD_ROM")
if rom and rom ~= "" then
  local f = assert(io.open(rom,"rb"))
  local cart = require("src.import.gen4.Cart").open(f:read("*a"))
  f:close()
  local original = love
  local function noop() end
  local sent, canvases, drawn = {}, nil, {}
  local function resource()
    return {setPixel=noop,setFilter=noop,setWrap=noop,release=noop,
      send=function(_,name,v) sent[name]=v end,
      setTexture=function(self,t) self.texture=t end,getTexture=function(self) return self.texture end,
      setVertices=function(self,v) self.vertices=v end}
  end
  love = {
    graphics={newImage=resource,newQuad=resource,newShader=resource,
      newCanvas=function() local c=resource(); c.canvas=true; return c end,
      newMesh=function(_,v) local m=resource(); m.first=v; return m end,
      getSystemLimits=function() return {multicanvas=4} end,
      getSupported=function() return {multicanvasformats=true} end,
      getCanvasFormats=function() return {rgba16f=true} end,
      setCanvas=function(c) canvases=c end,clear=noop,push=noop,pop=noop,scale=noop,translate=noop,
      setShader=noop,setDepthMode=noop,setMeshCullMode=noop,setColor=noop,setBlendMode=noop,
      getColor=function() return 1,1,1,1 end,rectangle=noop,ellipse=noop,line=noop,
      setLineStyle=noop,setLineWidth=noop,
      draw=function(v)
        if v.first then drawn[#drawn+1]={mesh=v,fog=sent.fog,offset=sent.offset} end
      end},
    image={newImageData=resource},
  }
  local Scene = require("src.core.game4.Scene")
  local w = require("src.core.game4.World").new(cart)
  p = {map=80,sprite=97,flags={},vars={},trainers={},fieldVersion=2}
  w:setPlayer(p)
  local scene = Scene.new(cart,w)
  local function look(map,x,z,time)
    p.map, p.x, p.z, drawn = map, x, z, {}
    scene:update(0)
    scene:draw(map,x,z,{{x=x,z=z,dir="up",sprite=97,frame=0}},time)
    return scene:area(w:renderCell(map,x,z).area)
  end
  local area = look(80,17,41,0)
  T.eq(#canvases,3,"the dark room keeps a fog mask")
  T.eq(sent.dark,true,"and turns foggy pixels black")
  local kinds = {}
  for _, d in ipairs(drawn) do kinds[d.fog]=(kinds[d.fog] or 0)+1 end
  T.check((kinds[1] or 0)>10 and (kinds[-1] or 0)>=8,"rooms take the fog, lights part it")
  local function lights(id)
    local n, at = 0, {}
    for _, d in ipairs(drawn) do
      for _, q in ipairs(area.models[id] or {}) do
        if q.mesh==d.mesh then n=n+1; at[#at+1]=d.offset[1] end
      end
    end
    return n, at
  end
  -- Each light is one mesh, drawn once for its solid and once for its soft texels.
  T.eq(lights(128),8,"four trainers carry a light")
  local before = select(2,lights(128))[1]
  w:object(80,2).x = w:object(80,2).x+0.5
  area = look(80,17,41,0)
  T.eq(select(2,lights(128))[1],before+8,"a light follows its trainer")
  w:resetObjects(80)

  Gym.snuff({player=p,world=w,effect=noop},2):update(33/30)
  area = look(80,17,41,0)
  T.check(lights(128)==6 and lights("128/small")==2,"only one light shrinks")
  local function reach(parts)
    local far = 0
    for _, v in ipairs(parts[1].mesh.vertices) do far=math.max(far,math.abs(v[1])) end
    return far
  end
  T.check(math.abs(reach(area.models["128/small"])*3-reach(area.models[128]))<1e-6,"to a third of its size")
  w.snuff = nil

  local asked, image = {}, scene.actors.image
  scene.actors.image = function(self,sprite,...) asked[sprite]=(asked[sprite] or 0)+1; return image(self,sprite,...) end
  Gym.state(p).out[1] = true
  area = look(80,17,38,0)
  T.eq(lights(128),6,"a beaten trainer's light is gone")
  T.check(asked[250]==1 and asked[219],"and only that trainer holds a dead candle")

  -- The mist drifts, turns and fades with three clips at once.
  local faded, drifted, seen = 0, 0, {}
  for i = 0, 19 do
    look(80,17,36,i/2)
    for _, q in ipairs(area.models[146]) do
      local name, uv = q.material.name, q.material.fieldUV
      local now = name=="r07_bt02" and q.alpha or name=="r07_bt01" and uv[4]
      if now and seen[name..now]==nil then
        seen[name..now] = true
        if name=="r07_bt02" then faded=faded+1 else drifted=drifted+1 end
      end
    end
  end
  T.check(faded>3,"the mist fades in and out ("..faded..")")
  T.check(drifted==20,"the mist drifts ("..drifted..")")

  -- A scene in the Dance Theater points the camera at the stage.
  look(86,7,15,0)
  local door = drawn[1].offset
  w.focus = {x=7.5,z=8}
  look(86,7,15,0)
  local stage = drawn[1].offset
  local floor = w:height(86,7.5,8)-w:height(86,7,15)
  T.check(stage[1]==door[1]-8 and stage[2]==door[2]-floor and stage[3]==door[3]+112,"the camera follows the scene")
  w.focus = nil
  look(86,7,15,0)
  T.same(drawn[1].offset,door,"and comes back to the player")

  look(137,17,20,0)
  T.check(#canvases==2 and sent.dark==false,"other rooms have no fog")
  love = original
end
T.finish()
