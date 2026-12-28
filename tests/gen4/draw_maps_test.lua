-- Draws all 518 maps with every region open, and checks what only the closed
-- ones need. props_test.lua covers the open maps.
-- HEARTGOLD_ROM=/path/to/your.nds luajit tests/gen4/draw_maps_test.lua
local T = require("tests.harness").suite("HeartGold every map drawn")
local Nitro = require("src.core.game4.Nitro")
local Weather = require("src.core.game4.field.Weather")

-- A texture turns about its middle.
local function through(m, u, v)
  return u*m.scaleU + v*(m.skewU or 0) + m.offsetU, v*m.scaleV + u*(m.skewV or 0) + m.offsetV
end
local function near(a, b) return math.abs(a-b) < 1e-9 end
local quarter = Nitro.textureMatrix({},1,1,1,0,0,0)
local u, v = through(quarter,0.5,0.5)
T.check(near(u,0.5) and near(v,0.5),"the middle of a turned texture stays")
u, v = through(quarter,1,0.5)
T.check(near(u,0.5) and near(v,0),"a quarter turn")
T.same(Nitro.uv(Nitro.textureMatrix({},2,0.5,0,1,0.25,0.5)),{2,0.5,-0.5,0.75},"no skew without a turn")

local function flakes(tick, away)
  local list = {}
  Weather.snow(tick,function() return away or 0, 0 end,function(x,y,size) list[#list+1] = {x,y,size} end)
  return list
end
local least, most, low, size = 999, 0, 0, {}
for tick = 1000, 1300 do
  local list = flakes(tick)
  least, most = math.min(least,#list), math.max(most,#list)
  for _, f in ipairs(list) do low, size[f[3]] = math.max(low,f[2]), true end
end
T.check(least>20 and most<100,"snow keeps falling ("..least.." to "..most.." flakes)")
T.check(low>150 and #size==3,"it reaches the ground in three sizes")
local still, moved = flakes(1000), flakes(1000,10)
T.check(#still==#moved and near(still[1][1]-10,moved[1][1]),"flakes stay behind when the camera moves")
T.check(Weather.dark(11) and Weather.dark(12) and not Weather.dark(1) and not Weather.dark(0),"caves that need Flash")

local rom = os.getenv("HEARTGOLD_ROM")
if not rom or rom == "" then T.finish(); return end
local f = assert(io.open(rom,"rb"))
local cart = require("src.import.gen4.Cart").open(f:read("*a"))
f:close()

local original, date = love, os.date
local function noop() end
local made, live, stale, draws = 0, 0, 0, 0
local function resource()
  made, live = made+1, live+1
  return {setPixel=noop,setFilter=noop,setWrap=noop,
    release=function(self) if not self.gone then self.gone, live = true, live-1 end end,
    send=function(self,name,a) self[name] = a end,
    setTexture=function(self,t) if t.gone then stale = stale+1 end; self.texture = t end,
    getTexture=function(self) return self.texture end,
    setVertices=function(self,list) self.vertices = list end}
end
local function draw(mesh)
  draws = draws+1
  if mesh.gone or mesh.texture and mesh.texture.gone then stale = stale+1 end
end
love = {
  graphics={newImage=resource,newQuad=resource,newShader=resource,
    newMesh=function(_,list) local m = resource(); m.first = list; return m end,
    push=noop,pop=noop,scale=noop,translate=noop,setShader=noop,setDepthMode=noop,
    setMeshCullMode=noop,draw=draw,setColor=noop,getColor=function() return 1,1,1,1 end,
    rectangle=noop,ellipse=noop,line=noop,setLineStyle=noop,setLineWidth=noop,setBlendMode=noop},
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
package.loaded["src.core.game4.field.Weather"] = nil -- loaded above without love
local Maps = require("src.core.game4.Maps")
for id, row in pairs(Maps.all) do Maps[id] = row end
local World = require("src.core.game4.World")
local Scene = require("src.core.game4.Scene")
local Door = require("src.core.game4.field.Door")
local Lighting = require("src.core.game4.field.Lighting")
local w = World.new(cart)
local p = {map=74,sprite=97,flags={},vars={},fieldVersion=2}
w:setPlayer(p)
local scene = Scene.new(cart,w)
if not pcall(scene.lighting.at,scene.lighting,2) then
  scene.lighting.tables[2] = Lighting.parse(cart.read("data/dun20_01light.txt"))
end
local function look(map,x,z,time,door)
  p.map, p.x, p.z = map, x, z
  scene:update(0)
  scene:draw(map,x,z,{{x=x,z=z,dir="down",sprite=97,frame=0}},time or 0,nil,door)
end

local ids, views, wrong, lands = {}, 0, {}, 0
for id in pairs(Maps.all) do ids[#ids+1] = id end
table.sort(ids)
for _, id in ipairs(ids) do
  w:allObjects(id)
  for i, h in ipairs({5,12,18,23}) do
    hour = h
    for _, warp in ipairs(w.events[id].warps) do
      local before = draws
      local ok, why = pcall(look,id,warp.x,warp.z,views/7+i)
      if not ok or draws==before then wrong[#wrong+1] = id..": "..tostring(ok and "nothing drawn" or why) end
      views = views+1
    end
  end
  local n = 0
  for _ in pairs(scene.lands) do n = n+1 end
  lands = math.max(lands,n)
end
T.eq(table.concat(wrong,"\n"),"","every map from every door at four times of day")
T.check(#ids==518 and views>5000,"drew them all ("..views.." views)")
T.eq(stale,0,"nothing is drawn or dressed after it was released")
T.check(lands<=32,"land seen long ago is forgotten ("..lands.." kept)")
hour = 12

-- Walk up and down across the borders of the open world. Nothing is loaded
-- a second time.
local function walk(from,to)
  for x = from, to, from<to and 4 or -4 do look(35,x,269) end
end
walk(440,640); walk(640,440)
local before = made
walk(440,640); walk(640,440)
T.eq(made,before,"walking back and forth loads nothing again")
local seen = live
for _ = 1, 3 do
  for _, id in ipairs({73,34,60,67,74,76,221,340,402}) do
    local warp = w.events[id].warps[1]
    look(id,warp.x,warp.z)
  end
  walk(440,640)
end
T.check(live<seen*2,"a long walk doesn't pile up models")

-- A map callback replaces a piece of land by changing its cell.
local cell = w:renderCell(35,519,269)
local model, area = cell.model, cell.area
look(35,519,269)
local first = scene.lands[model.."/"..area]
cell.model = model==60 and 61 or 60
look(35,519,269)
T.check(scene.lands[cell.model.."/"..area].used==scene.frame and first.used<scene.frame,"the replaced land shows at once")
cell.model = model
look(35,519,269)
T.eq(scene.lands[model.."/"..area],first,"and the old one comes back without loading")

-- Every sliding, swinging or changing door on the cartridge can open.
local doors, pictures, broken = 0, 0, {}
local sets = {}
for _, id in ipairs(ids) do
  for _, warp in ipairs(w.events[id].warps) do
    local tile = w:tile(id,warp.x,warp.z)
    local ok, door = pcall(function()
      local d = tile and tile%256==105 and Door.load({cart=cart,world=w},id,warp.x,warp.z)
      if not d then return end
      local a = d.cell.area
      sets[a] = sets[a] or scene:area(a).props
      for _, name in ipairs({"open","close"}) do
        d.clip = d[name]
        for _, tick in ipairs({0,d.clip.frames/2,d.clip.frames}) do
          d:seek(tick)
          for _, pose in ipairs(d:sample(sets[a])) do
            if pose.shows then
              pictures = pictures+1
              assert(sets[a].textures[pose.shows],"missing door picture")
            end
          end
        end
      end
      return d
    end)
    if not ok then broken[#broken+1] = id..": "..door elseif door then doors = doors+1 end
  end
end
T.eq(table.concat(broken,"\n"),"","every door moves")
T.check(doors>140 and pictures>0,"doors that swap their picture too")
local door = Door.load({cart=cart,world=w},225,8,4)
door.clip = door.open
local shown = {}
for _, tick in ipairs({0,11}) do
  door:seek(tick)
  look(225,8,5,0,door)
  local parts
  for _, land in pairs(scene.lands) do
    for _, q in ipairs(land.props) do if q.parts.moving and q.parts.moving.clip==door.clip then parts = q.parts.moving end end
  end
  for _, q in ipairs(parts) do shown[#shown+1] = q.mesh.texture end
end
T.check(#shown>=2 and shown[1]~=shown[#shown/2+1],"the lift door of map 225 opens on screen")

-- Joints without a track stay where the model puts them.
local Props = require("src.core.game4.Props")
local props = {}
for id, outdoor in pairs({[329]=true,[220]=false}) do
  local bytes = cart:member(outdoor and "a/0/4/0" or "a/1/4/8",id)
  for _, member in ipairs(Props.clips(cart,outdoor,id)) do
    local clip = Props.load(cart,member)
    if clip.joints then props[#props+1] = clip.count<Props.new(cart,{textures={},palettes={}},bytes):pose().count end
  end
end
T.check(#props==5 and props[1] and props[5],"two props have fewer tracks than joints")

-- The statue in Silph Co. reflects the room.
local statue
local where = w.events[402].warps[1]
look(402,where.x,where.z)
for key, parts in pairs(scene.areas[w:renderCell(402,where.x,where.z).area].models) do
  if key=="177/mirror" then statue = parts end
end
local low, high = 9, -9
for _, q in ipairs(statue or {}) do
  if q.material.projected then
    for _, vertex in ipairs(q.mesh.vertices) do low, high = math.min(low,vertex[4]), math.max(high,vertex[4]) end
  end
end
T.check(statue and high-low>0.5,"its texture follows its shape")

-- Shop floors have an escalator each way. Only the one in use moves.
for _, q in ipairs({{69,13,17,14},{144,13,10,12},{191,13,7,12},{193,13,7,12},{193,18,7,13},{281,16,4,11},
    {283,4,18,14},{371,11,8,13},{371,6,8,12}}) do
  local prop = scene:escalator(q[1],q[2],q[3])
  T.eq(prop and prop.id,q[4],"escalator in map "..q[1].." at "..q[2])
end
T.check(not scene:escalator(60,695,397),"none in New Bark Town")
scene:draw(371,11,8,{},0,3)
local shop = scene.areas[39].models
T.check(shop["13/3"] and not shop["12/3"],"the other escalator stands still")

-- Fog that hides everything but a hole around the player.
local fogs = {}
scene.edges = {send=noop}
scene.targets, scene.foggy = {resource()}, {resource()}
love.graphics.setCanvas, love.graphics.clear, love.graphics.origin = noop, noop, noop
scene.shader.send = function(_,name,a) if name=="fog" then fogs[a] = true end end
where = w.events[108].warps[1]
look(108,where.x,where.z)
T.check(fogs[1] and fogs[-1] and not fogs[0],"the cave and the people in it are in the dark")
local hole = scene.objects.spot
T.eq(hole and hole.size,1,"the hole is small at first")
p.flags["2419"] = true
look(108,where.x,where.z)
T.eq(hole.size,4,"and wide after Flash")
w.flashing = -27/30
look(108,where.x,where.z)
T.eq(hole.size,2.5,"it grows on the way")
w.flashing = nil
love, os.date = original, date
T.finish()
