-- Zone 213, script 426 entry 1 selects scene 13 on IRBO. Overlay 203
-- +0x3f20 points to parameters +0x33d4, cues +0x38a4 and objects +0x28e8.
local Binary = require("src.import.gen5.Binary")
local Model = require("src.core.game4.title.Model")
local Joints = require("src.core.game4.title.Joints")
local Materials = require("src.core.game4.title.Materials")
local Scenes = require("src.core.game5.Scenes")
local Summit = {}
local frames,rate = 552,30
local missing = "Missing or damaged summit data. Please re-import Black."

local function load(cart)
  local function file(id) return cart:member("a/1/6/0",id) end
  local camera = Binary.reader(file(203))
  assert(camera.size==8+24*frames and camera.u32(0)==frames and camera.u32(4)==0x10100)
  for i=8,camera.size-4,4 do assert(math.floor(camera.u32(i)/8388608)%256~=255) end
  local function object(id,motion,count)
    local model,joints = Model.new(file(id)),Joints.new(file(motion))
    assert(joints.count==model.count and joints.frames==count and #model:skin()>0)
    return {model=model,joints=joints,meshes={}}
  end
  local tower = object(198,196,551)
  tower.color = Materials.colorAnimation(file(197))
  tower.uv = Materials.textureAnimation(file(199))
  tower.pattern = Materials.texturePattern(file(200))
  assert(tower.color.frames==551 and tower.uv.frames==551 and tower.pattern.frames==551)
  return {camera=camera,objects={tower,object(202,201,552)}}
end

function Summit.release(g)
  local scene = g.summit
  if not scene then return end
  g.summit,g.mode,g.since,g.duration = nil,scene.previous,scene.since,nil
  g.blackHold,g.reveal = scene.hold,scene.reveal
  for _,obj in ipairs(scene.objects) do
    for _,mesh in pairs(obj.meshes) do mesh:release() end
    for _,image in pairs(obj.model.set.images) do image:release() end
  end
  if scene.shader then scene.shader:release() end
  scene.objects,scene.camera,scene.shader = nil,nil,nil
  if scene.wind then g.audio:stopEffect(2044) end
  if scene.cry and not scene.finished then g.audio:stopEffect(2045) end
end

function Summit.play(g,id,param)
  if id~=13 or param~=0 or g.summit then return nil,"Unexpected summit scene" end
  local ok,scene = pcall(load,g.cart)
  if not ok then return nil,missing end
  scene.started,scene.previous,scene.since = g.time,g.mode,g.since
  scene.hold,scene.reveal = g.blackHold,g.reveal
  g.summit,g.blackHold = scene,nil
  -- The opening fade comes from the descriptor, not the cue list.
  -- +0x1e0 reads bytes 78/79 via +0xf08 and doubles the 30 samples.
  Scenes.reveal(g,60)
  -- The camera, sound cues and fade share one half-speed sample clock.
  -- Use absolute deadlines so late updates never delay later cues.
  local function waitFor(tick)
    local left = scene.started+tick/rate-g.time
    if left>0 then Scenes.timed(g,"summit",left) end
    return not scene.error
  end
  if waitFor(100) then
    scene.wind=true
    g.audio:effect(2044,2^(-1000/768),20/127)
  end
  if not scene.error and waitFor(330) then
    scene.cry=true
    g.audio:effect(2045,2^(-500/768),1)
  end
  if not scene.error and waitFor(549) then
    g.audio:stopEffect(2044)
    scene.wind=false
    scene.finished=waitFor(frames)
  end
  Summit.release(g)
  if scene.error then return nil,scene.error end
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
    float d = -dot(p,backAxis);
    vec2 uv = vec2(dot(p,rightAxis),-dot(p,upAxis));
    vec4 clip = tp*vec4(vec2(128.0,96.0)*d+uv*focal,0.0,d);
    clip.z = d-0.2;
    return clip;
  }
  #endif
  #ifdef PIXEL
  uniform vec4 uvTransform;
  vec4 effect(vec4 tint, Image tex, vec2 uv, vec2 px) {
    vec4 pixel = Texel(tex,uv*uvTransform.xy+uvTransform.zw)*tint;
    if (pixel.a < 0.01) discard;
    return pixel;
  }
  #endif
]]

local function aim(scene,tick)
  -- Same XYZ camera convention as the opening flyover, including roll.
  local x,y,z,ex,ey,ez = love.data.unpack("<ffffff",scene.camera.sub(8+tick*24,24))
  x,y,z = math.rad(x),math.rad(y),math.rad(z)
  local sx,cx,sy,cy,sz,cz = math.sin(x),math.cos(x),math.sin(y),math.cos(y),math.sin(z),math.cos(z)
  scene.shader:send("rightAxis",{cy*cz,cy*sz,-sy})
  scene.shader:send("upAxis",{sx*sy*cz-cx*sz,sx*sy*sz+cx*cz,sx*cy})
  scene.shader:send("backAxis",{cx*sy*cz+sx*sz,cx*sy*sz-sx*cz,cx*cy})
  scene.shader:send("eye",{ex,ey,ez})
end

local function drawPart(scene,part)
  local lg,c = love.graphics,part.color
  if c then lg.setColor(c[1],c[2],c[3],part.alpha)
  else lg.setColor(1,1,1,part.alpha) end
  lg.setMeshCullMode(part.faces==2 and "back" or part.faces==1 and "front" or "none")
  scene.shader:send("uvTransform",part.uv)
  lg.draw(part.mesh)
end

local function render(scene,elapsed)
  local lg = love.graphics
  local tick = math.min(frames-1,math.floor(elapsed+1e-6))
  if not scene.shader then
    scene.image = require("src.core.game5.field.Scene").image
    scene.shader = lg.newShader(shader)
    -- Integer half-angle of 35 degrees, sine table index 193.
    scene.shader:send("focal",96/math.tan(193*math.pi/2048))
  end
  aim(scene,tick)
  lg.setShader(scene.shader)
  lg.setDepthMode("lequal",true)
  local blended = {}
  for _,obj in ipairs(scene.objects) do
    local model,set = obj.model,obj.model.set
    local t = math.min(tick,obj.joints.frames-1)
    for i=0,model.count-1 do model:pose(i,obj.joints:sample(t,i,model.nodes[i].bind)) end
    for i,part in ipairs(model:skin()) do
      local mat = part.material
      local tint = obj.color and obj.color:sample(t,mat) or {}
      local alpha = tint.alpha or part.alpha
      if alpha>0 then
        local pattern = obj.pattern and obj.pattern:sample(t,mat)
        local tex = set.textures[pattern and pattern.texture or part.texture]
        local pal = set.palettes[pattern and pattern.palette or part.palette]
        local mesh = obj.meshes[i]
        if not mesh then
          mesh = lg.newMesh(format,part.vertices,"triangles","stream")
          obj.meshes[i] = mesh
        else
          mesh:setVertices(part.vertices)
        end
        mesh:setTexture(scene.image(set,tex,pal,part.wrap))
        local uv = obj.uv and obj.uv:sample(t,mat) or {}
        local item = {mesh=mesh,color=tint.color,alpha=alpha,faces=part.faces,
          uv={uv.scaleU or 1,uv.scaleV or 1,uv.offsetU or 0,uv.offsetV or 0}}
        if alpha<1 or tex.format==1 or tex.format==6 then blended[#blended+1]=item
        else drawPart(scene,item) end
      end
    end
  end
  lg.setDepthMode("lequal",false)
  for _,item in ipairs(blended) do drawPart(scene,item) end
  if elapsed>430 then
    lg.setShader()
    lg.setDepthMode()
    lg.setMeshCullMode("none")
    lg.setColor(0,0,0,math.min(16,math.floor((elapsed-430)*16/120+1e-6))/16)
    lg.rectangle("fill",0,0,256,192)
  end
end

function Summit.draw(g,index)
  local scene = g.summit
  if index==2 or not scene or scene.error then return end
  love.graphics.push("all")
  local ok = pcall(render,scene,(g.time-scene.started)*rate)
  love.graphics.pop()
  if not ok then
    -- Unwind from the waiting script on the next update, never mid-draw.
    scene.error,g.duration = missing,0
  end
end

return Summit
