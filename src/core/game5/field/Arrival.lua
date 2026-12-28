-- ov203 DEMO3D, demo 5. The flyover has its own town, moving actors
-- and seasonal terrain, all independent of the playable outdoor blocks.
local Model = require("src.core.game4.title.Model")
local Joints = require("src.core.game4.title.Joints")
local Materials = require("src.core.game4.title.Materials")
local Arrival = {}
Arrival.__index = Arrival
local sin,cos = math.sin,math.cos
local format = {
  {"VertexPosition","float",3}, {"VertexTexCoord","float",2}, {"VertexColor","byte",4},
}

local shader = [[
  #ifdef VERTEX
  uniform vec3 eye;
  uniform vec3 rightAxis;
  uniform vec3 upAxis;
  uniform vec3 backAxis;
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

function Arrival.frame(seconds)
  return math.max(0,math.min(509,math.floor(seconds*30)))
end

-- ICA_ANIME_SetCameraStatus applies X, then Y, then Z. The opening
-- shot has a slight roll which eases away as the camera turns north.
local function aim(self,tick)
  local x,y,z,ex,ey,ez = love.data.unpack("<ffffff",self.camera,9+tick*24)
  x,y,z = math.rad(x),math.rad(y),math.rad(z)
  local sx,cx,sy,cy,sz,cz = sin(x),cos(x),sin(y),cos(y),sin(z),cos(z)
  local right = {cy*cz,cy*sz,-sy}
  local up = {sx*sy*cz-cx*sz,sx*sy*sz+cx*cz,sx*cy}
  local back = {cx*sy*cz+sx*sz,cx*sy*sz-sx*cz,cx*cy}
  self.shader:send("rightAxis",right)
  self.shader:send("upAxis",up)
  self.shader:send("backAxis",back)
  self.shader:send("eye",{ex,ey,ez})
  local m = self.actors.model
  m.facing = {right[1],up[1],back[1],right[2],up[2],back[2],right[3],up[3],back[3]}
  m.size = 1
end

function Arrival.new(cart,season)
  local function file(id) return cart:member("a/1/6/0",id) end
  local function object(id,moving)
    return {model=Model.new(file(id)),joints=moving and Joints.new(file(id-1)),meshes={}}
  end
  local self = setmetatable({camera=file(131),
    buildings=object(111,true),actors=object(113,true)},Arrival)
  self.actors.pattern = Materials.texturePattern(file(114))
  local terrain = ({120,124,116,128})[season]
  -- The static mesh already has the two reciprocal root scales baked in.
  self.land = object(terrain)
  self.land.scroll = Materials.textureAnimation(file(terrain+1))
  self.land.pattern = Materials.texturePattern(file(terrain+2))
  return self
end

local function drawPart(g,self,object,tick,i,part)
  local mesh = object.meshes[i]
  if not mesh then
    mesh = g.newMesh(format,part.vertices,"triangles",object.joints and "stream" or "static")
    object.meshes[i] = mesh
  elseif object.joints then
    mesh:setVertices(part.vertices)
  end
  local anim = object.pattern and object.pattern:sample(tick,part.material)
  local set = object.model.set
  local tex = set.textures[anim and anim.texture or part.texture]
  local pal = set.palettes[anim and anim.palette or part.palette]
  mesh:setTexture(self.scene.image(set,tex,pal,part.wrap))
  local uv = object.scroll and object.scroll:sample(tick,part.material) or {}
  self.shader:send("uvTransform",{uv.scaleU or 1,uv.scaleV or 1,uv.offsetU or 0,uv.offsetV or 0})
  self.scene.tint(part.texture=="h_mado",part.alpha)
  g.setMeshCullMode(part.faces==2 and "back" or "none")
  g.draw(mesh)
end

function Arrival:draw(seconds)
  local g,tick = love.graphics,Arrival.frame(seconds)
  if not self.shader then
    self.scene = require("src.core.game5.field.Scene")
    self.shader = g.newShader(shader)
    self.shader:send("focal",96/math.tan(227*math.pi/2048))
  end
  g.push("all")
  g.setDepthMode("lequal",true)
  g.setShader(self.shader)
  aim(self,tick)
  local translucent = {}
  for _,object in ipairs({self.land,self.buildings,self.actors}) do
    local model = object.model
    if object.joints then
      for i=0,model.count-1 do
        model:pose(i,object.joints:sample(tick,i,model.nodes[i].bind))
      end
    end
    for i,part in ipairs(model:skin()) do
      if part.texture=="cloud01" then
        self.cloud,self.cloudIndex = part,i
      elseif part.alpha<1 or model.set.textures[part.texture].format==1
          or model.set.textures[part.texture].format==6 then
        -- Shadow polygons precede the opaque ground in this model.
        -- Defer alpha blending so they darken the grass under the trees.
        translucent[#translucent+1]={object,i,part}
      else
        drawPart(g,self,object,tick,i,part)
      end
    end
  end
  g.setDepthMode("lequal",false)
  for _,item in ipairs(translucent) do drawPart(g,self,item[1],tick,item[2],item[3]) end
  drawPart(g,self,self.buildings,tick,self.cloudIndex,self.cloud)
  g.pop()
end

return Arrival
