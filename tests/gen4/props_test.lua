-- luajit tests/gen4/props_test.lua
-- HEARTGOLD_ROM=/path/to/your.nds luajit tests/gen4/props_test.lua
local T = require("tests.harness").suite("HeartGold map props")
local Props = require("src.core.game4.Props")

T.eq(table.concat({Props.phase(3),Props.phase(4),Props.phase(9),Props.phase(10),Props.phase(16),
  Props.phase(17),Props.phase(19),Props.phase(20)},","),"4,1,1,2,2,3,3,4","times of day")
local none = "\255\255\255\255"
local function clips(bytes)
  return Props.clips({member=function(_,path,id)
    T.eq(path..id,"a/1/0/77","outdoor list")
    return bytes
  end},true,7)
end
local list = clips("\1\8\0\0\0\0\0\0\5\1\0\0\6\1\0\0"..none..none)
T.check(list.flags==8 and #list==2 and list[1]==261 and list[2]==262,"clip record")
T.eq(#clips("\0\0\0\0\0\0\0\0\5\1\0\0"..none..none..none),0,"a prop without animation")

local rom = os.getenv("HEARTGOLD_ROM")
if rom and rom ~= "" then
  local f = assert(io.open(rom,"rb"))
  local cart = require("src.import.gen4.Cart").open(f:read("*a"))
  f:close()
  local original, date = love, os.date
  local function noop() end
  local function resource()
    return {setPixel=noop,setFilter=noop,setWrap=noop,release=noop,send=noop,
      setTexture=function(self,t) self.texture=t end,getTexture=function(self) return self.texture end,
      setVertices=function(self,v) self.vertices=v end}
  end
  local draws, cull, wrong, culled = 0, "none", 0, 0
  love = {
    graphics={newImage=resource,newQuad=resource,newShader=resource,
      newMesh=function(_,v) local m=resource(); m.first=v; return m end,
      push=noop,pop=noop,scale=noop,translate=noop,setShader=noop,setDepthMode=noop,
      setMeshCullMode=function(mode) cull=mode end,
      draw=function(v)
        assert(v); draws=draws+1
        if v.first and cull=="back" then culled=culled+1
        elseif not v.first and cull~="none" then wrong=wrong+1 end
      end,setColor=noop,
      getColor=function() return 1,1,1,1 end,rectangle=noop,ellipse=noop,line=noop,
      setLineStyle=noop,setLineWidth=noop,setBlendMode=noop},
    image={newImageData=function(w,h,_,bytes)
      if bytes then assert(#bytes==w*h*4) end
      return resource()
    end},
  }
  local hour = 12
  os.date = function(format,...)
    local d = date(format,...)
    if format=="*t" then d.hour = hour end
    return d
  end
  local World = require("src.core.game4.World")
  local Scene = require("src.core.game4.Scene")
  local Gym = require("src.core.game4.AzaleaGym")
  local Actors = require("src.core.game4.Actors")
  local w = World.new(cart)
  local p = {map=74,sprite=97,flags={},vars={},fieldVersion=2}
  w:setPlayer(p)
  local scene, actors = Scene.new(cart,w), Actors.new(cart)
  local function look(map,x,z,time)
    p.map, p.x, p.z = map, x, z
    scene:update(0)
    scene:draw(map,x,z,{{x=x,z=z,dir="down",sprite=97,frame=0}},time)
  end
  local function part(area,id) return assert(scene.areas[area].models[id],"prop "..id.." was not drawn") end
  local function areaOf(map,x,z) return w:renderCell(map,x,z).area end

  -- Every map is drawn from beside each of its doors, by day and by night.
  local views, unknown = 0, {}
  for map in pairs(World.names) do
    for _, o in ipairs(w:allObjects(map)) do
      if (o.sprite<101 or o.sprite>116) and o.sprite~=8192 and not Actors.models[o.sprite] and not actors:frame(o.sprite,"down",0) then
        unknown[#unknown+1] = map..":"..o.sprite
      end
    end
    for i, warp in ipairs(w.events[map].warps) do
      hour = i%2==0 and 22 or 12
      look(map,warp.x,warp.z,views/7)
      views = views+1
    end
  end
  T.check(views>140 and draws>views,"drew every open map from each door ("..views..")")
  T.eq(table.concat(unknown," "),"","every person and object has a picture")
  T.check(culled>views and wrong==0,"one-sided map models hide their backs, sprites never do")

  -- Slowpoke Well's lower floor is two models. The west one sits eight
  -- units to the side in its own file, and must still meet the east one.
  -- Look there again: the scene forgets land it saw long ago.
  look(177,27,20,0)
  local west, across = {}, 0
  for _, land in pairs(scene.lands) do
    for _, q in ipairs(land.parts) do
      if q.mesh.vertices then
        west[land], across = true, across+1
        for _, v in ipairs(q.mesh.vertices) do west.right=math.max(west.right or -999,v[1]) end
      end
    end
  end
  local moved = 0
  for land in pairs(west) do if land~="right" then moved=moved+1 end end
  T.check(moved==1 and across>1 and west.right==256,"the well's west half reaches its east half")

  -- The Mart's sign has its own joint, on top of the pole beside the shop.
  look(74,419,459,0)
  local function top(field)
    local high = 0
    for _, q in ipairs(part(areaOf(74,419,458),39)) do
      for _, v in ipairs(field=="first" and q.mesh.first or q.mesh.vertices) do high=math.max(high,v[2]) end
    end
    return high
  end
  T.check(top("first")<54 and top("vertices")>75,"the shop sign stands on its pole")

  -- Smoke loops on the field clock. Street lights change with the hour.
  look(74,419,470,0)
  local smoke = part(areaOf(74,419,470),100)
  local first = smoke.clipFrame
  look(74,419,470,0.5)
  T.check(first and smoke.clipFrame~=first,"kiln smoke moves")
  local seen = {}
  for i, h in ipairs({5,12,18,23}) do
    hour = h
    look(76,352,370,1)
    seen[i] = part(areaOf(76,352,369),95).clip
  end
  T.eq(table.concat(seen,","),"52,53,54,55","Goldenrod's lights follow the hour")

  -- Violet Gym belongs to the land cell that starts at x=480, but its west
  -- side is on screen from x=466. It used to pop in at x=470.
  local function gymDrawn(x)
    local found = false
    local draw = love.graphics.draw
    love.graphics.draw = function(v,...)
      for _, q in ipairs(scene.areas[areaOf(73,480,260)].models[44] or {}) do found = found or q.mesh==v end
      return draw(v,...)
    end
    scene:area(areaOf(73,480,260))
    look(73,x,260,0)
    love.graphics.draw = draw
    return found
  end
  T.check(gymDrawn(470) and gymDrawn(469) and gymDrawn(466),"Violet Gym is drawn before it reaches the screen")

  -- A tree hit with Headbutt shakes the whole view.
  local function placed(quake)
    local at
    scene.shader.send = function(_,name,v) if name=="offset" then at = at or v end end
    w.quake = quake
    look(117,37,42,0)
    scene.shader.send, w.quake = noop, nil
    return at
  end
  local still, moved = placed(), placed({x=3,y=-2})
  T.check(moved[1]==still[1]-3 and moved[2]==still[2]+2 and moved[3]==still[3],"a quake moves the camera")

  -- The Pokémon under a surfing player turns with them, rises and sinks, and
  -- waits on its tile while they get on or off.
  local function afloat(dir, time, mount)
    local list, offset = {}, nil
    scene.shader.send = function(_,name,v) if name=="offset" then offset=v end end
    local draw = love.graphics.draw
    love.graphics.draw = function(v,...)
      for _, q in ipairs(scene.objects["mount/"..(mount and mount.dir or dir)] or {}) do
        if q.mesh==v then list[#list+1]={offset[1],offset[2],offset[3]} end
      end
      return draw(v,...)
    end
    w.mount = mount
    p.map, p.x, p.z = 78, 398, 156
    scene:draw(78,398,156,{{x=398,z=156,dir=dir,sprite=97,surf=not mount}},time)
    scene.shader.send, love.graphics.draw, w.mount = noop, draw, nil
    return list
  end
  local low, high = afloat("down",0), afloat("down",12/30)
  -- Everything of it is a little nearer than the water (projZOffset).
  local pitch = math.rad(48.68)
  local up = 8*math.cos(pitch)*math.sin(pitch)
  local function near(a,b) return math.abs(a-b)<0.02 end
  T.check(#low==2 and near(low[1][1],0) and near(low[1][2],up) and near(high[1][2],up+3),"it bobs by three units under the player")
  local waiting = afloat("up",12/30,{x=399,z=156,dir="right"})
  T.check(#waiting==2 and near(waiting[1][1],16) and near(waiting[1][2],up),"it waits still beside the bank")
  local function ends(dir)
    afloat(dir,0)
    local far = {0,0,0,0}
    for _, q in ipairs(scene.objects["mount/"..dir]) do
      for _, v in ipairs(q.mesh.first) do
        far = {math.min(far[1],v[1]),math.max(far[2],v[1]),math.min(far[3],v[3]),math.max(far[4],v[3])}
      end
    end
    return far
  end
  -- The tail is farther from the middle than the head.
  local s, n, e, o = ends("down"), ends("up"), ends("right"), ends("left")
  T.check(-s[3]>s[4] and n[4]>-n[3] and -e[1]>e[2] and o[2]>-o[1],"head first, whichever way they go")

  -- The Gym's webs, plates and carriers.
  p.map = 180
  Gym.reset(p)
  look(180,9,20,0)
  local area = areaOf(180,9,20)
  local web, plate = part(area,115), part(area,116)
  local low, high = plate.clip, web.clip
  Gym.flip(p,0)
  look(180,9,20,0)
  T.check(plate.clip~=low and web.clip==high,"the first lever moves only its own web")
  Gym.flip(p,1)
  look(180,9,20,0)
  T.check(web.clip~=high,"the second lever moves the other")
  T.check(web.clipFrame==0 and plate.clipFrame==0,"webs hold still between moves")
  Gym.reset(p)
  local stop = cart:azaleaRoutes().stations[1]
  p.x, p.z = stop.x, stop.z+1
  local ride = Gym.ride({player=p,cart=cart,world=w,effect=noop,audio={stopEffect=noop}},1)
  ride:update(20/30)
  scene:draw(180,p.x,p.z,{{x=p.x,z=p.z,dir="up",sprite=97}},0)
  local moving = part(area,"118/ride")
  local frame = moving.clipFrame
  ride:update(3/30)
  scene:draw(180,p.x,p.z,{{x=p.x,z=p.z,dir="up",sprite=97}},0)
  T.check(moving.clipFrame~=frame and not part(area,118).clip,"only the carrier in use moves its legs")
  love, os.date = original, date
end
T.finish()
