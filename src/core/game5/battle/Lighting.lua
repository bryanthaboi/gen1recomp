-- ov094/btlv_field.c and btlv_stage.c share a camera and light. The sky
-- washes are translucent planes with their own joints in the field model.
local Model = require("src.core.game4.title.Model")
local Joints = require("src.core.game4.title.Joints")
local Arena = require("src.core.game5.battle.Arena")
local Nitro = require("src.core.game4.Nitro")
local Camera = require("src.core.game5.battle.Camera")
local Timing = require("src.core.game5.battle.Timing")
local Lighting = {}
Lighting.__index = Lighting
local floor = math.floor

-- Leer (a/0/6/6 #43) sends CmdSetStageFieldTint twice, with a one-tick
-- wait between each palette step. Leave actors and move particles alone.
function Lighting.fade(battle)
  local e=battle and battle.effect
  if not e or e.kind~="move" or e.move.id~=43 or battle.p.noScene then return 0 end
  local tick=floor(battle.elapsed*60+1e-6)
  local finish=floor(Timing.impact(e)*60+0.5)
  return math.max(0,math.min(12,floor(tick/2),math.ceil((finish-tick)/2)))
end

-- Unlit bedroom materials use their diffuse color directly. Outdoors
-- BTLV_EFFECT_Init points light 0 straight down. The floor and the top
-- of a stage receive full sunlight, the vertical walls only ambient.
local function rgb6(n)
  return n>0 and (2*n+1)/63 or 0
end
function Lighting.shade(part,v,light)
  local dot=math.max(0,v[11] or 0)
  for i=1,3 do
    local diffuse=floor(part.diffuse[i]*31+0.5)
    local c=diffuse
    if part.lights~=0 and light then
      local ambient=floor(part.ambient[i]*31+0.5)
      c=math.min(31,floor(ambient*light[i]/32)+floor(diffuse*light[i]*dot/32))
    end
    v[5+i]=rgb6(c)
  end
end

local format={{"VertexPosition","float",3},{"VertexTexCoord","float",2},{"VertexColor","byte",4}}
local shader=[[
  #ifdef VERTEX
  uniform vec3 rightAxis, upAxis, backAxis;
  uniform vec2 lens;
  uniform vec3 offset, anchor;
  uniform bool stage;
  vec4 position(mat4 tp,vec4 v) {
    vec3 p=v.xyz+offset;
    float d=anchor.z-dot(p,backAxis);
    vec2 xy=vec2(dot(p,rightAxis),-dot(p,upAxis))*lens + anchor.xy*anchor.z;
    // Keep both rims on the native pixel grid, including when zoomed.
    if (stage && d>=1.0) xy=floor(xy/d)*d;
    vec4 clip=tp*vec4(vec2(128.0,96.0)*d+xy,0.0,d);
    clip.z=d-2.0;
    return clip;
  }
  #endif
  #ifdef PIXEL
  uniform float paletteScale;
  vec4 effect(vec4 tint,Image tex,vec2 uv,vec2 px) {
    vec4 pixel=Texel(tex,uv);
    // GX expands nonzero RGB5 texels to odd RGB6 channels, then
    // modulates them with the interpolated six-bit vertex color.
    vec3 c=floor(floor(pixel.rgb*31.0+0.5)*paletteScale);
    c=2.0*c+min(c,vec3(1.0));
    vec3 light=floor(tint.rgb*63.0+0.5);
    c=floor(((c+1.0)*(light+1.0)-1.0)/64.0);
    float alpha=floor(pixel.a*31.0+0.5);
    if (alpha>0.0) alpha=(alpha+1.0)/32.0;
    return vec4((4.0*c+floor(c/16.0))/255.0,alpha*tint.a);
  }
  #endif
]]

local function texture(set,part)
  local name=part.texture
  if not set.images[name] then
    local tex=set.textures[name]
    local bytes=Nitro.pixels(set,tex,set.palettes[part.palette])
    local data=love.image.newImageData(tex.width,tex.height,"rgba8",bytes)
    local image=love.graphics.newImage(data)
    data:release()
    image:setFilter("nearest","nearest")
    image:setWrap("repeat","repeat")
    set.images[name]=image
  end
  return set.images[name]
end

local function mesh(set,part,light,moving)
  for _,v in ipairs(part.vertices) do Lighting.shade(part,v,light) end
  local result=love.graphics.newMesh(format,part.vertices,"triangles",moving and "stream" or "static")
  result:setTexture(texture(set,part))
  return result
end

function Lighting.models(cart,place,season)
  local ids=Arena.ids(cart,place,season)
  local function member(i) return cart:member(Arena.models,i) end
  local field,joints=Model.new(member(ids.field)),Joints.new(member(ids.joints))
  local stage=Model.new(member(ids.stage))
  assert(field.count==joints.count,"Battle field joints do not match model")
  return field,joints,stage,ids.lit
end

-- The first plane is the ground in some models and the sky in others.
function Lighting.ground(parts)
  for i,part in ipairs(parts) do
    if part.texture:find("^batt_field") then return i end
  end
  return 1
end

function Lighting.new(cart,place,season,date,weather)
  local field,joints,stage,lit=Lighting.models(cart,place,season)
  local light=lit and place.light and Arena.color(cart,place,season,date,weather) or {31,31,31}
  local self=setmetatable({field=field,joints=joints,meshes={},shader=love.graphics.newShader(shader)},Lighting)
  self.stage=mesh(stage.set,stage:skin()[1],light)
  local parts=field:skin()
  self.ground=Lighting.ground(parts)
  for i,part in ipairs(parts) do self.meshes[i]=mesh(field.set,part,light,i>2) end
  return self
end

function Lighting:release()
  for _,m in ipairs(self.meshes) do m:release() end
  self.stage:release()
end

local function sendAxis(shader,name,v)
  shader:send(name,{v.x,v.y,v.z})
end

function Lighting:draw(time,camera,battle)
  local g,s=love.graphics,self.shader
  -- The field runs under the incoming transition. The first green
  -- brush in the bedroom is already 12 ticks into its clip at reveal.
  do
    local tick=(floor(time*60+1e-6)+12)%self.joints.frames
    if self.tick~=tick then
      self.tick=tick
      local field=self.field
      for i=0,field.count-1 do
        field:pose(i,self.joints:sample(tick,i,field.nodes[i].bind))
      end
      -- Only the brushes move. Their normals stay horizontal throughout
      -- the orbit, so their vertex colors remain the ambient light.
      local parts=field:skin()
      for i=3,#parts do
        if self.meshes[i] then self.meshes[i]:setVertices(parts[i].vertices) end
      end
    end
  end
  self.camera=camera
  local eye=camera.eye
  g.push("all")
  g.setColor(1,1,1)
  g.setShader(s)
  sendAxis(s,"rightAxis",camera.right)
  sendAxis(s,"upAxis",camera.up)
  sendAxis(s,"backAxis",camera.back)
  s:send("lens",{Camera.fx,Camera.fy})
  s:send("paletteScale",1-Lighting.fade(battle)/16)
  s:send("stage",false)
  s:send("anchor",{0,0,0})
  s:send("offset",{-eye.x,-eye.y,-eye.z})
  -- The field floor covers the lower edge of the sky on canvases
  -- without a depth buffer.
  for i,m in ipairs(self.meshes) do if i~=self.ground then g.draw(m) end end
  g.draw(self.meshes[self.ground])
  s:send("stage",true)
  local multi=battle and ((battle.format and battle.format~=0)
    or (battle.allies and #battle.allies>1) or (battle.enemies and #battle.enemies>1))
  if multi then
    local fmt=battle.format or 0
    local eCount=fmt==2 and 3 or math.max(1,battle.enemies and #battle.enemies or 1)
    local aCount=fmt==2 and 3 or math.max(1,battle.allies and #battle.allies or 1)
    for i=1,eCount do
      local w=Camera.slotWorld(false,i,eCount,fmt)
      s:send("offset",{-eye.x+w.x,-eye.y,-eye.z+w.z-2.7})
      g.draw(self.stage)
    end
    for i=1,aCount do
      local w=Camera.slotWorld(true,i,aCount,fmt)
      s:send("offset",{-eye.x+w.x,-eye.y,-eye.z+w.z-1.5})
      g.draw(self.stage)
    end
  else
    s:send("offset",{-eye.x,-eye.y,-eye.z-0xcb7d/4096})
    g.draw(self.stage)
    s:send("offset",{-eye.x,-eye.y,-eye.z+0x572f/4096})
    g.draw(self.stage)
  end
  s:send("stage",false)
  g.pop()
  g.setColor(1,1,1)
end

-- arm9/mcss.c MCSS_Draw places the same animated cells on a tilted
-- plane, including during jumps. Anchor that plane at the projected
-- feet so the shadow follows the camera and any scripted movement.
local tilt=0xc400*math.pi/32768
local cosX,sinX=math.cos(tilt),math.sin(tilt)
function Lighting:shadow(atlas,quad,frame,trainer,back,x,y,scale,sx,sy,slotSize)
  local camera=self.camera
  local size=slotSize or (trainer and camera.trainerScale*16/1.1875 or back and camera.heroW or camera.foeW)
  if size<=0 then return end
  local depth,unit=Camera.fy/size,scale/size
  local angle=((trainer and 0 or 0x800)-frame.rotation)*math.pi/32768
  local cosZ,sinZ=math.cos(angle),math.sin(angle)
  local u,v,w,h=quad:getViewport()
  local iw,ih=atlas.image:getDimensions()
  local function corner(dx,dy)
    local a=(dx-atlas.origin)*frame.scale_x*(sx or 1)/4096
    local b=(atlas.baseline-dy)*frame.scale_y*(sy or 1)/4096
    local px=(a*cosZ-b*sinZ+frame.translate_x)*unit
    local py=(a*sinZ+b*cosZ-frame.translate_y)*unit
    return {px,py*cosX,py*sinX,(u+dx)/iw,(v+dy)/ih,0,0,0,1}
  end
  local g,s=love.graphics,self.shader
  self.silhouette=self.silhouette or g.newMesh(format,4,"strip","stream")
  self.silhouette:setTexture(atlas.image)
  self.silhouette:setVertices({corner(0,0),corner(w,0),corner(0,h),corner(w,h)})
  local previous=g.getShader()
  g.setShader(s)
  s:send("anchor",{x-128,y-96,depth})
  s:send("offset",trainer and {0,0,-1} or {-0.25,0,-0.375})
  g.draw(self.silhouette)
  g.setShader(previous)
end

return Lighting
