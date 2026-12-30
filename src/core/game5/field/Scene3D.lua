-- Overlay 203 scenes share the same model, material and ICA camera format.
-- The caller owns playback, cue timing and the handoff back to the field.
local Scene3D = {}

function Scene3D.release(scene)
  if not scene or not scene.objects then return end
  for _,obj in ipairs(scene.objects) do
    for _,mesh in pairs(obj.meshes) do mesh:release() end
    for _,image in pairs(obj.model.set.images) do image:release() end
  end
  if scene.shader then scene.shader:release() end
  scene.objects,scene.camera,scene.shader = nil,nil,nil
end

local format = {
  {"VertexPosition","float",3}, {"VertexTexCoord","float",2}, {"VertexColor","byte",4},
}
local shader = [[
  #ifdef VERTEX
  uniform vec3 eye, rightAxis, upAxis, backAxis;
  uniform float focal, centerY;
  vec4 position(mat4 tp, vec4 v) {
    vec3 p = v.xyz-eye;
    float d = -dot(p,backAxis);
    vec2 uv = vec2(dot(p,rightAxis),-dot(p,upAxis));
    vec4 clip = tp*vec4(vec2(128.0,centerY)*d+uv*focal,0.0,d);
    clip.z = d-0.2;
    return clip;
  }
  #endif
  #ifdef PIXEL
  uniform vec4 uvTransform;
  uniform vec2 uvSkew;
  vec4 effect(vec4 tint, Image tex, vec2 uv, vec2 px) {
    vec4 pixel = Texel(tex,uv*uvTransform.xy+uv.yx*uvSkew+uvTransform.zw)*tint;
    if (pixel.a < 0.01) discard;
    return pixel;
  }
  #endif
]]

local function aim(scene,tick)
  if scene.eye then
    scene.shader:send("rightAxis",{1,0,0})
    scene.shader:send("upAxis",scene.up or {0,1,0})
    scene.shader:send("backAxis",scene.back or {0,0,1})
    scene.shader:send("eye",scene.eye)
    return
  end
  -- Same XYZ camera convention as the opening flyover, including roll.
  local x,y,z,ex,ey,ez = love.data.unpack("<ffffff",scene.camera.sub(8+tick*24,24))
  x,y,z = math.rad(x),math.rad(y),math.rad(z)
  local sx,cx,sy,cy,sz,cz = math.sin(x),math.cos(x),math.sin(y),math.cos(y),math.sin(z),math.cos(z)
  scene.shader:send("rightAxis",{cy*cz,cy*sz,-sy})
  scene.shader:send("upAxis",{sx*sy*cz-cx*sz,sx*sy*sz+cx*cz,sx*cy})
  scene.shader:send("backAxis",{cx*sy*cz+sx*sz,cx*sy*sz-sx*cz,cx*cy})
  scene.shader:send("eye",{ex,ey,ez})
end

local straight = {0,0}
local function drawPart(scene,part)
  local lg,c = love.graphics,part.color
  if c then lg.setColor(c[1],c[2],c[3],part.alpha)
  else lg.setColor(1,1,1,part.alpha) end
  lg.setMeshCullMode(part.faces==2 and "back" or part.faces==1 and "front" or "none")
  scene.shader:send("uvTransform",part.uv)
  scene.shader:send("uvSkew",part.skew or straight)
  lg.draw(part.mesh)
end

local function render(scene,elapsed,index)
  local lg = love.graphics
  local tick = math.min(scene.frames-1,math.floor(elapsed+1e-6))
  if not scene.shader then
    scene.image = scene.image or require("src.core.game5.field.Scene").image
    scene.shader = lg.newShader(shader)
    scene.shader:send("focal",scene.focal)
  end
  scene.shader:send("centerY",scene.shifts and scene.shifts[index] or 96)
  aim(scene,tick)
  lg.setShader(scene.shader)
  lg.setDepthMode("lequal",true)
  local blended = {}
  for _,obj in ipairs(scene.objects) do
    local model,set = obj.model,obj.model.set
    local t = math.min(tick,(obj.frames or obj.joints.frames)-1)
    if obj.joints then
      for i=0,model.count-1 do model:pose(i,obj.joints:sample(t,i,model.nodes[i].bind)) end
    end
    for i,part in ipairs(model:skin()) do
      local mat = part.material
      local tint = obj.color and obj.color:sample(t,mat) or {}
      local alpha = tint.alpha or part.alpha
      local bit=t*model.count+part.node
      if alpha>0 and (not obj.visibility or math.floor(obj.visibility:byte(math.floor(bit/8)+1)/2^(bit%8))%2==1) then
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
        if tex then mesh:setTexture(scene.image(set,tex,pal,part.wrap)) end
        local uv = obj.uv and obj.uv:sample(t,mat) or {}
        -- A display list with its own colors replaces the unlit material's.
        local own = scene.painted and model.parts[i].vertices.painted
        local item = {mesh=mesh,color=not own and tint.color or nil,alpha=alpha,faces=part.faces,
          skew=uv.skewU and {uv.skewU,uv.skewV},
          uv={uv.scaleU or 1,uv.scaleV or 1,uv.offsetU or 0,uv.offsetV or 0}}
        if alpha<1 or tex and (tex.format==1 or tex.format==6) then blended[#blended+1]=item
        else drawPart(scene,item) end
      end
    end
  end
  lg.setDepthMode("lequal",false)
  for _,item in ipairs(blended) do drawPart(scene,item) end
  -- Type 10 cues hold the previous level until the next ramp. Apply this
  -- inside each viewport, including the stacked views in single-screen mode.
  local level = 0
  if scene.brightness then
    for _,cue in ipairs(scene.brightness) do
      if elapsed<cue[1] then break end
      level=cue[3]+(cue[4]-cue[3])*math.min(1,(elapsed-cue[1])/cue[2])
    end
  end
  local fade = scene.fade
  if fade and elapsed>fade[1] then
    level=-math.min(16,(elapsed-fade[1])*16/fade[2])
  end
  if level~=0 then
    lg.setShader()
    lg.setDepthMode()
    lg.setMeshCullMode("none")
    local c=level>0 and 1 or 0
    lg.setColor(c,c,c,math.floor(math.abs(level)+1e-6)/16)
    lg.rectangle("fill",require("src.core.ds.FieldLayer").bounds(2))
  end
end

local function screens(scene,index,elapsed)
  if index or not scene.shifts then return render(scene,elapsed,index or 1) end
  -- In single-screen mode preserve both views of the continuous shot.
  local lg=love.graphics
  lg.translate(64,0)
  lg.scale(0.5,0.5)
  for i=1,2 do
    local x,y=lg.transformPoint(0,0)
    local right,bottom=lg.transformPoint(256,192)
    lg.setScissor(x,y,right-x,bottom-y)
    render(scene,elapsed,i)
    lg.translate(0,192)
  end
end

-- Elapsed time is in camera samples. Unwind the graphics stack even if
-- a texture cannot be decoded, then let the script handle the error.
function Scene3D.draw(scene,index,elapsed)
  if index==2 and not scene.shifts then return true end
  love.graphics.push("all")
  local ok,err = pcall(screens,scene,index,elapsed)
  love.graphics.pop()
  if not ok then return nil,err end
  return true
end

return Scene3D
