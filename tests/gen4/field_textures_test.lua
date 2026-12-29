-- HEARTGOLD_ROM=/path/to/your.nds luajit tests/gen4/field_textures_test.lua
local T = require("tests.harness").suite("HeartGold field textures")
local FieldTextures = require("src.core.game4.field.FieldTextures")
local Shading = require("src.core.game4.field.Shading")

local function sequence(hold)
  return string.char(1,0,0,0) .. "wave" .. string.rep("\0",12)
    .. string.char(0,hold,1,1,2,2,1,1,255,0) .. string.rep("\0",26)
end
local track = FieldTextures.parse(sequence(3)).wave
local function frame(t) return FieldTextures.frame(track,t) end
T.same({frame(0),frame(2),frame(3),frame(4),frame(5),frame(6),frame(7),frame(10)},
  {-1,-1,1,2,2,1,0,1}, "initial map image, unequal holds and loop")
T.raises(function() FieldTextures.parse(sequence(0)) end, "hold", "invalid delay")
T.raises(function() FieldTextures.parse(sequence(1):sub(1,-2)) end, "binary range", "truncated sequence")

local swaps = 0
local part = {material={index=1}, image="base", mesh={setTexture=function() swaps=swaps+1 end},
  frames={track=track, [-1]="base", [0]="zero", "one", "two"}}
local uv = {[1]={1,1,0.25,0}}
FieldTextures.apply({part},0xd1,3,uv)
T.eq(part.image,"one","first VRAM swap")
T.eq(part.material.fieldUV,uv[1],"neighbor sea shares the active clip")
FieldTextures.apply({part},0xd0,3,uv)
T.eq(part.material.fieldUV,nil,"filler model excluded")
T.eq(swaps,1,"do not rebind unchanged textures")
FieldTextures.apply({part},0,7,uv)
T.eq(part.image,"zero","loop uses the animation image")
FieldTextures.apply({part},0,1,uv)
T.eq(part.image,"base","rewinding restores the initial map image")
local current
local bind = Shading.bind({send=function(_,key,val) if key=="fieldUV" then current=val end end})
bind(part.material,true)
T.same(current,uv[1],"translucent pass applies its own motion")
bind()
T.same(current,{1,1,0,0},"characters and props do not inherit scrolling UVs")
local wall = {mesh={}, alpha=0.5}
FieldTextures.apply({wall},nil,0,nil)
T.eq(wall.material,nil,"untextured depth-test geometry remains untouched")

local path = os.getenv("HEARTGOLD_ROM")
if path and path ~= "" then
  local f = assert(io.open(path,"rb"))
  local cart = require("src.import.gen4.Cart").open(f:read("*a"))
  f:close()
  local textures = FieldTextures.new(cart)
  local tick, offsets = textures:sample(1,0)
  T.eq(tick,30,"field updates run at half display rate")
  T.same(offsets[0],{1,1,806/4096,-705/4096},"nonlinear pond ripple")
  T.same(offsets[2],{1,1,705/4096,0},"horizontal edge")
  T.same(offsets[4],{1,1,-705/4096,705/4096},"sea floor")
  T.same(offsets[5],{1,1,1058/4096,-1058/4096},"opposite sea surface")
  T.eq(select(2,textures:sample(1+1/60,0)),offsets,"intermediate display frame reuses UVs")
  T.same(select(2,textures:sample(13,0)),offsets,"12-second area loop")
  T.eq(select(2,textures:sample(1,0xffff)),nil,"interior has no water motion")
  local _, alternate = textures:sample(1,1)
  T.same(alternate[4],offsets[5],"second area clip has a different material order")

  -- Follow the real map models through Scene:draw, recording shader
  -- uniforms and the actual RGBA texture bound for each draw call.
  local function noop() end
  local imageCount, drawUV = 0, {}
  local function mesh()
    return {setVertices=noop, setTexture=function(self,img) self.texture=img end}
  end
  local function image(data)
    imageCount = imageCount + 1
    return {rgba=data.rgba,setFilter=noop,setWrap=function(self,u,v) self.wrap={u,v} end}
  end
  local old = rawget(_G,"love")
  rawset(_G,"love",{
    graphics={newImage=image,newMesh=mesh,newShader=function()
        return {send=function(_,key,val) if key=="fieldUV" then current=val end end}
      end,
      draw=function(m) drawUV[m]=current end,
      push=noop,pop=noop,scale=noop,translate=noop,setShader=noop,setDepthMode=noop,setMeshCullMode=noop,setColor=noop,ellipse=noop},
    image={newImageData=function(w,h,_,bytes)
      if bytes then assert(#bytes==w*h*4) end
      return {rgba=bytes,release=noop,setPixel=noop}
    end},
  })
  local world = require("src.core.game4.World").new(cart)
  world.objects = function() return {} end
  local scene = require("src.core.game4.Scene").new(cart,world)
  local function draw(map,x,z,t)
    drawUV = {}
    scene:draw(map,x,z,{},t/30)
    local parts = scene:land(world:renderCell(map,x,z)).parts
    local byName = {}
    for _,p in ipairs(parts) do
      if p.material.texture then byName[p.material.texture] = p end
    end
    return byName
  end
  local bark = draw(60,688,400,0)
  local original = bark.sea_on.mesh.texture
  T.same(original.wrap,{"repeat","repeat"},"seamless open water")
  draw(60,688,400,30)
  T.same(drawUV[bark.sea_on.mesh],offsets[5],"New Bark surface")
  T.same(drawUV[bark.sea_un.mesh],offsets[4],"New Bark sea floor")
  T.same(drawUV[bark.sea_line02.mesh],offsets[3],"shoreline alpha pass")
  T.neq(bark.sea_on.mesh.texture.rgba,original.rgba,"sea pattern changes after the initial hold")
  T.eq(original,bark.sea_on.frames[5],"initial sea texture corresponds to image five")
  local count = imageCount
  for i=0,108 do draw(60,688,400,i) end
  T.eq(imageCount,count,"frames use cached images throughout a loop")
  T.eq(bark.sea_on.mesh.texture,bark.sea_on.frames[0],"sea loop starts at image zero")
  local shore = draw(67,528,400,30)
  T.eq(shore.sea_on.frames,bark.sea_on.frames,"adjacent lands share the same texture set")
  T.same(drawUV[shore.swave_p.mesh],offsets[1],"Cherrygrove surf has both motion and frame changes")
  T.eq(shore.swave_p.mesh.texture,shore.swave_p.frames[5],"long breaking wave hold")
  T.eq(shore.sea_rock.mesh.texture,shore.sea_rock.frames[3],"rock splashes")
  T.eq(shore.sea_rock_m.mesh.texture,shore.sea_rock_m.frames[3],"small rock splashes")
  draw(67,528,400,40)
  T.eq(shore.swave_un.mesh.texture,shore.swave_un.frames[3],"reverse wave sequence under the foam")
  draw(67,513,385,30)
  local nextCell = world:renderCell(67,511,383)
  T.eq(nextCell.model,0xd1,"open sea northwest of Cherrygrove")
  for _,p in ipairs(scene:land(nextCell).parts) do
    if p.material.texture=="sea_on" then
      T.same(drawUV[p.mesh],drawUV[shore.sea_on.mesh],"same sea phase across terrain cells")
      T.eq(p.mesh.texture.rgba,shore.sea_on.mesh.texture.rgba,"sea pattern also matches across cells")
    end
  end
  draw(67,528,400,62)
  T.eq(shore.swave_p.mesh.texture,shore.swave_p.frames[4],"foam recedes after the long hold")
  for _,pos in ipairs({{34,560,336},{35,528,272},{73,464,240},{67,560,400}}) do
    local pond = draw(pos[1],pos[2],pos[3],30)
    T.same(drawUV[pond.pond_on.mesh],offsets[0],"translucent pond on map "..pos[1])
    T.same(drawUV[pond.pond_edge.mesh],offsets[2],"moving edge on map "..pos[1])
    T.same(drawUV[pond.pond_un.mesh],{1,1,0,0},"unmoving bed on map "..pos[1])
  end
  rawset(_G,"love",old)
end
T.finish()
