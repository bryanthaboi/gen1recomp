-- ov094/btlv_field.c and btlv_stage.c share a camera and light. The sky
-- washes are translucent planes with their own joints in the field model.
local Binary = require("src.import.gen5.Binary")
local Model = require("src.core.game4.title.Model")
local Joints = require("src.core.game4.title.Joints")
local Nitro = require("src.core.game4.Nitro")
local Camera = require("src.core.game5.battle.Camera")
local Timing = require("src.core.game5.battle.Timing")
local Lighting = {}
Lighting.__index = Lighting
local floor = math.floor

-- ARM9 TIMEZONE_GetLight. The minute offsets in a/0/6/1 can be negative.
local hours = {{5,10,17,20,0},{4,9,19,21,0},{6,10,17,20,0},{7,11,17,19,0}}
function Lighting.color(cart,season,clock)
  -- Zone 317 uses area 2 plus the zero-based season. ZONEDATA_FindLightEntryColors
  -- selects the first entry strictly after the clock, wrapping at midnight.
  local r=Binary.reader(cart:member("a/0/6/1",31+season))
  local now=clock.hour*60+clock.min
  local entry=0
  for i=0,r.size-1,52 do
    local limit=hours[season][1+r.u16(i)]*60+r.s16(i+2)
    if limit>now then entry=i; break end
  end
  local c=r.u16(entry+8)
  return {c%32,floor(c/32)%32,floor(c/1024)%32}
end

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

-- Verified a/0/1/1 field/joint/stage triples from IRBO. Outdoor seasonal
-- backgrounds (batt_bg02a..d and batt_bg04a..d) pair with BCA0 40..43 and
-- 50..53 respectively. Unmatched environments fall back to indoor or grass.
local function seasonOffset(season)
  return math.max(0,math.min(3,(season or 1)-1))
end

local scenes={
  grass=function() return 34,35,32 end,
  plain=function(s) local o=seasonOffset(s) return 36+o,40+o,1+o end,
  road=function(s) local o=seasonOffset(s) return 36+o,40+o,1+o end,
  water=function() return 44,45,5 end,
  surf=function() return 44,45,5 end,
  forest=function(s) local o=seasonOffset(s) return 46+o,50+o,9+o end,
  snow=function(s) local o=seasonOffset(s) return 46+o,50+o,9+o end,
  cave=function() return 54,55,7 end,
  rock=function() return 54,55,7 end,
  sand=function() return 56,57,8 end,
  desert=function() return 56,57,8 end,
  bridge=function() return 58,59,13 end,
  city=function() return 58,59,13 end,
  indoor=function() return 64,65,6 end,
  gym=function() return 66,67,14 end,
  facility=function() return 66,67,14 end,
  ruins=function() return 68,69,15 end,
  tower=function() return 68,69,15 end,
  elite_shauntal=function() return 70,71,16 end,
  elite_grimsley=function() return 72,73,17 end,
  elite_caitlin=function() return 74,75,18 end,
  elite_marshal=function() return 76,77,19 end,
  champion=function() return 78,79,20 end,
  league=function() return 78,79,20 end,
  castle=function() return 80,81,21 end,
  plasma=function() return 80,81,21 end,
  dragon=function() return 82,83,22 end,
}
Lighting.SCENES=scenes

local classScene={
  [78]="elite_shauntal",[79]="elite_grimsley",[80]="elite_caitlin",[81]="elite_marshal",
  [89]="champion",[101]="castle",
}

function Lighting.sceneKey(inside,battle)
  local env=battle and (battle.environment or battle.background)
  if type(env)=="string" and scenes[env] then return env end
  if battle and battle.waterEncounter then return "water" end
  if battle and battle.cave then return "cave" end
  if battle and battle.facility then return "facility" end
  local cls=battle and battle.opponent and battle.opponent.class
  if cls and classScene[cls] then return classScene[cls] end
  return inside and "indoor" or "grass"
end

function Lighting.sceneIds(inside,season,env)
  local key=(type(env)=="string" and scenes[env]) and env or (inside and "indoor" or "grass")
  return scenes[key](season)
end

-- a/1/5/2 groups 9 (bedroom) and 0, index 5 (Route 1 grass).
-- Defaults keep batt_bg01/batt_stage24 outdoors and batt_bg10/batt_stage04
-- indoors while allowing verified IRBO scenes across zones and facilities.
function Lighting.models(cart,inside,season,env)
  local function member(i) return cart:member("a/0/1/1",i) end
  local fieldId,jointId,stageId=Lighting.sceneIds(inside,season,env)
  local field=Model.new(member(fieldId))
  local joints=jointId and Joints.new(member(jointId)) or nil
  local stage=Model.new(member(stageId))
  assert(not joints or field.count==joints.count,"Battle field joints do not match model")
  return field,joints,stage
end

function Lighting.new(cart,inside,season,clock,env)
  local field,joints,stage=Lighting.models(cart,inside,season,env)
  local unlit=inside or env=="indoor" or env=="gym" or env=="facility"
    or env=="elite_shauntal" or env=="elite_grimsley" or env=="elite_caitlin"
    or env=="elite_marshal" or env=="champion" or env=="league" or env=="castle"
    or env=="plasma" or env=="dragon" or env=="cave" or env=="rock"
  local light
  if not unlit then light=Lighting.color(cart,season,clock) end
  local self=setmetatable({field=field,joints=joints,meshes={},shader=love.graphics.newShader(shader),
    scene=env or (inside and "indoor" or "grass")},Lighting)
  self.stage=mesh(stage.set,stage:skin()[1],light)
  for i,part in ipairs(field:skin()) do self.meshes[i]=mesh(field.set,part,light,i>2) end
  return self
end

local function sendAxis(shader,name,v)
  shader:send(name,{v.x,v.y,v.z})
end

function Lighting:draw(time,camera,battle)
  local g,s=love.graphics,self.shader
  -- The field runs under the incoming transition. The first green
  -- brush in the bedroom is already 12 ticks into its clip at reveal.
  if self.joints then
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
  for i=2,#self.meshes do g.draw(self.meshes[i]) end
  g.draw(self.meshes[1])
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
