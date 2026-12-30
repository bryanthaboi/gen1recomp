-- DEMO3D scene 15. The object list, camera parameters and cue sheet
-- come from ov203 (0x2994, 0x308c, 0x3674). The story owns the crossing.
local Binary = require("src.import.gen5.Binary")
local Model = require("src.core.game4.title.Model")
local Joints = require("src.core.game4.title.Joints")
local Materials = require("src.core.game4.title.Materials")
local Clock = require("src.core.game5.Clock")
local Scenes = require("src.core.game5.Scenes")
local Drawbridge = {}
local floor, sin, cos = math.floor, math.sin, math.cos
local frames, rate = 451, 30
local hours = {{5,17,20},{4,19,21},{6,17,20},{7,17,19}}

local function number(r,at)
  local bits = r.u32(at)
  local exp = floor(bits/8388608)%256
  if exp==0 then return 0 end
  assert(exp<255,"Invalid camera transform")
  return (bits>=2147483648 and -1 or 1)*(1+bits%8388608/8388608)*2^(exp-127)
end

local function camera(bytes)
  local r = Binary.reader(bytes)
  assert(r.size==8+24*frames and r.u32(0)==frames and r.u32(4)==0x10100,"Invalid camera track")
  local track = {}
  for i=0,frames-1 do
    local p = 8+24*i
    local x,y,z = math.rad(number(r,p)),math.rad(number(r,p+4)),math.rad(number(r,p+8))
    local sx,cx,sy,cy,sz,cz = sin(x),cos(x),sin(y),cos(y),sin(z),cos(z)
    track[i] = {
      rightAxis={cy*cz,cy*sz,-sy},
      upAxis={sx*sy*cz-cx*sz,sx*sy*sz+cx*cz,sx*cy},
      backAxis={cx*sy*cz+sx*sz,cx*sy*sz-sx*cz,cx*cy},
      eye={number(r,p+12),number(r,p+16),number(r,p+20)},
    }
  end
  return track
end

local function visibility(bytes,count)
  local r = Binary.reader(bytes)
  local block = r.u32(16)
  assert(r.sub(0,4)=="BVA0" and r.sub(block,4)=="VIS0")
  local dict = block+8
  local anim = block+r.u32(dict+r.u16(dict+6)+4)
  assert(r.u16(anim+4)==frames and r.u16(anim+6)==count,"Invalid visibility track")
  return r.sub(anim+12,math.ceil(frames*count/8))
end

function Drawbridge.load(cart,season,hour)
  local function file(id)
    local bytes = cart:member("a/1/6/0",id)
    assert(bytes,"Missing scene member "..id)
    return bytes
  end
  local function object(id,motion,scroll)
    local model = Model.new(file(id))
    local joints = Joints.new(file(motion))
    local uv = Materials.textureAnimation(file(scroll))
    assert(joints.frames==frames and uv.frames==frames,"Mismatched bridge tracks")
    return {model=model,joints=joints,uv=uv,meshes={}}
  end
  local h = hours[season]
  local variant = (hour<h[1] or hour>=h[3]) and 219 or (hour>=h[2] and 220 or 218)
  local objects = {object(213,212,214),object(215,217,216),object(222,221,223)}
  objects[2].visibility = visibility(file(variant),objects[2].model.count)
  return {objects=objects,camera=camera(file(224))}
end

function Drawbridge.play(g,id,param)
  assert(id==15 and param==0,"Unexpected drawbridge scene")
  local date = Clock.date(g.player)
  local season = g.season or g.player.season or (date.month-1)%4+1
  local ok,scene = pcall(Drawbridge.load,g.cart,season,date.hour)
  if not ok then error("Missing or damaged drawbridge data. Please re-import Black. "..tostring(scene)) end
  local previous = g.mode
  g.drawbridge,scene.started = scene,g.time
  -- Keep one clock across both cues, even when an update overshoots a cue.
  local function untilFrame(frame)
    local left = scene.started+frame/rate-g.time
    if left>0 then Scenes.timed(g,"drawbridge",left) end
  end
  untilFrame(39)
  g.audio:effect(2026)
  untilFrame(340)
  g.audio:effect(2020)
  untilFrame(frames)
  g.drawbridge,g.mode = nil,previous
  return true
end

local format = {
  {"VertexPosition","float",3}, {"VertexTexCoord","float",2}, {"VertexColor","byte",4},
}
local shader = [[
  #ifdef VERTEX
  uniform vec3 eye, rightAxis, upAxis, backAxis;
  uniform float focal;
  vec4 position(mat4 tp, vec4 v) {
    vec3 p = v.xyz-eye;
    vec2 screen = vec2(dot(p,rightAxis), -dot(p,upAxis));
    float d = -dot(p,backAxis);
    vec4 clip = tp*vec4(vec2(128.0,96.0)*d+screen*focal, 0.0,d);
    clip.z = d-0.2;
    return clip;
  }
  #endif
  #ifdef PIXEL
  uniform vec4 uvTransform;
  vec4 effect(vec4 tint, Image tex, vec2 uv, vec2 px) {
    vec4 c = Texel(tex,uv*uvTransform.xy+uvTransform.zw)*tint;
    if (c.a < 0.01) discard;
    return c;
  }
  #endif
]]

local function drawPart(scene,obj,tick,index,part)
  local lg = love.graphics
  local mesh = obj.meshes[index]
  if not mesh then
    mesh = lg.newMesh(format,part.vertices,"triangles","stream")
    obj.meshes[index] = mesh
    local set = obj.model.set
    mesh:setTexture(scene.image(set,set.textures[part.texture],set.palettes[part.palette],part.wrap))
  else
    mesh:setVertices(part.vertices)
  end
  local uv = obj.uv:sample(tick,part.material)
  scene.shader:send("uvTransform",{uv.scaleU or 1,uv.scaleV or 1,uv.offsetU or 0,uv.offsetV or 0})
  lg.setMeshCullMode(part.faces==2 and "back" or "none")
  lg.setColor(1,1,1,part.alpha)
  lg.draw(mesh)
end

function Drawbridge.sample(scene,seconds)
  local tick = math.max(0,math.min(frames-1,floor(seconds*rate+1e-6)))
  for _,obj in ipairs(scene.objects) do
    local m = obj.model
    for i=0,m.count-1 do m:pose(i,obj.joints:sample(tick,i,m.nodes[i].bind)) end
  end
  return tick
end

function Drawbridge.draw(g,index)
  if index==2 then return end
  local lg,scene = love.graphics,g.drawbridge
  local tick = Drawbridge.sample(scene,g.time-scene.started)
  if not scene.shader then
    scene.image = require("src.core.game5.field.Scene").image
    scene.shader = lg.newShader(shader)
    scene.shader:send("focal",96/math.tan(341*math.pi/2048))
  end
  lg.push("all")
  lg.setDepthMode("lequal",true)
  lg.setShader(scene.shader)
  for name,value in pairs(scene.camera[tick]) do scene.shader:send(name,value) end
  local translucent = {}
  for _,obj in ipairs(scene.objects) do
    local m = obj.model
    for i,p in ipairs(m:skin()) do
      local bit = tick*m.count+p.node
      if not obj.visibility or floor(obj.visibility:byte(floor(bit/8)+1)/2^(bit%8))%2==1 then
        local kind = m.set.textures[p.texture].format
        if p.alpha<1 or kind==1 or kind==6 then
          translucent[#translucent+1] = {obj,i,p}
        else
          drawPart(scene,obj,tick,i,p)
        end
      end
    end
  end
  lg.setDepthMode("lequal",false)
  for _,item in ipairs(translucent) do drawPart(scene,item[1],tick,item[2],item[3]) end
  lg.pop()
  if tick>420 then
    lg.push("all")
    lg.setColor(0,0,0,(tick-420)/30)
    lg.rectangle("fill",0,0,256,192)
    lg.pop()
  end
end

return Drawbridge
