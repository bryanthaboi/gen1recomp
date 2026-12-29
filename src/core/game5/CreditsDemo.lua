-- First clear, overlay 203 scene 7 (Black) or scene 8 (White).
local Credits = require("src.core.game5.Credits")
local Demo = {}
local floor = math.floor

function Demo.start(g,data)
  if not (data and data.frames and data.camera and data.camera.size==8+24*data.frames
      and data.objects and #data.objects==3) then return nil,Credits.missing end
  local state = {data=data,audio=g.audio,tick=0,elapsed=0,nextCue=1,batches={}}
  for i,obj in ipairs(data.objects) do
    -- Keep GPU ownership separate from the decoded model and texture set.
    state.batches[i] = {meshes={},cache={r=obj.textures.r,images={}}}
  end
  g.audio:play(data.music,true)
  return state
end

function Demo.update(g,dt)
  local state = g.credits
  if not state or not state.data then return nil,Credits.missing end
  -- +0x3428 flags 0x208f advance half a camera sample per display tick.
  state.elapsed = state.elapsed + dt*30
  local sample = floor(state.elapsed+1e-6)
  local data=state.data
  local cue = data.effects[state.nextCue]
  while cue and sample>=cue[1] do
    state.audio:effect(cue[2],2^((cue[4] or 0)/768),cue[3]/127)
    state.nextCue = state.nextCue+1
    cue = data.effects[state.nextCue]
  end
  if state.tick<data.fadeEnd and sample>=data.fadeEnd then state.audio:fadeMusic(0,data.fadeMusic) end
  state.tick = math.min(sample,data.frames-1)
  return sample>=data.frames
end

local format = {
  {"VertexPosition","float",3}, {"VertexTexCoord","float",2}, {"VertexColor","byte",4},
}
local shader = [[
  #ifdef VERTEX
  uniform vec3 eye;
  uniform vec2 projection;
  vec4 position(mat4 tp, vec4 v) {
    vec3 p = v.xyz-eye;
    float d = -p.z;
    vec2 screen = vec2(128.0,projection.y)*d + vec2(p.x,-p.y)*projection.x;
    vec4 clip = tp*vec4(screen,0.0,d);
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

local function prepare(state)
  local lg,tick = love.graphics,state.tick
  local image = require("src.core.game5.field.Scene").image
  if not state.shader then state.shader = lg.newShader(shader) end
  -- Members 45 and 58 have zero rotation throughout. The final three floats of
  -- each six-float camera row give the eye in the models' world space.
  local x,y,z = love.data.unpack("<fff",state.data.camera.sub(20+24*tick,12))
  state.shader:send("eye",{x,y,z})
  state.opaque,state.blended = {},{}
  for i,obj in ipairs(state.data.objects) do
    local model,set,batch = obj.model,obj.textures,state.batches[i]
    for j=0,model.count-1 do
      model:pose(j,obj.joints:sample(tick,j,model.nodes[j].bind))
    end
    for j,part in ipairs(model:skin()) do
      local mat = part.material
      local tint = obj.color:sample(tick,mat)
      local alpha = tint.alpha or part.alpha
      if alpha>0 then
        local pattern = obj.pattern and obj.pattern:sample(tick,mat)
        local tex = set.textures[pattern and pattern.texture or part.texture]
        local pal = set.palettes[pattern and pattern.palette or part.palette]
        local mesh = batch.meshes[j]
        if not mesh then
          mesh = lg.newMesh(format,part.vertices,"triangles","stream")
          batch.meshes[j] = mesh
        else
          mesh:setVertices(part.vertices)
        end
        mesh:setTexture(image(batch.cache,tex,pal,part.wrap))
        local uv = obj.uv and obj.uv:sample(tick,mat) or {}
        local translucent = alpha<1 or tex.format==1 or tex.format==6
        local list = translucent and state.blended or state.opaque
        list[#list+1] = {mesh=mesh,faces=part.faces,color=tint.color,alpha=alpha,
          uv={uv.scaleU or 1,uv.scaleV or 1,uv.offsetU or 0,uv.offsetV or 0}}
      end
    end
  end
  state.prepared = tick
end

local function drawList(state,list,write)
  local lg = love.graphics
  lg.setDepthMode("lequal",write)
  for _,part in ipairs(list) do
    local c = part.color
    if c then lg.setColor(c[1],c[2],c[3],part.alpha)
    else lg.setColor(1,1,1,part.alpha) end
    lg.setMeshCullMode(part.faces==2 and "back" or part.faces==1 and "front" or "none")
    state.shader:send("uvTransform",part.uv)
    lg.draw(part.mesh)
  end
end

local function draw(state,index)
  local lg = love.graphics
  if state.prepared~=state.tick then prepare(state) end
  -- +0x0796 halves the integer 13-degree field of view before the
  -- sine lookup (index 68). Near=410 gives a fixed-point half-height
  -- of 43. +0x0ac8 shifts both frustum bounds by +58 or -57.
  local shift = index==2 and -57 or 58
  state.shader:send("projection",{96*410/43,96+96*shift/43})
  lg.setShader(state.shader)
  drawList(state,state.opaque,true)
  drawList(state,state.blended,false)
  local fade = math.max(0,1-state.elapsed/30,(state.elapsed-state.data.fadeEnd)/30)
  if fade>0 then
    local c = state.data.fadeWhite and 1 or 0
    lg.setShader()
    lg.setDepthMode()
    lg.setMeshCullMode("none")
    lg.setColor(c,c,c,math.min(1,floor(fade*16+1e-6)/16))
    lg.rectangle("fill",0,0,256,192)
  end
end

function Demo.draw(g,index)
  love.graphics.push("all")
  local ok,err = pcall(draw,g.credits,index)
  love.graphics.pop()
  if not ok then error(err,0) end
end

function Demo.release(state)
  if not state or not state.batches then return end
  for _,batch in ipairs(state.batches) do
    for _,mesh in pairs(batch.meshes) do mesh:release() end
    for _,image in pairs(batch.cache.images) do image:release() end
  end
  if state.shader then state.shader:release() end
  state.audio:stopMusic()
  state.data,state.audio,state.shader,state.batches,state.opaque,state.blended = nil,nil,nil,nil,nil,nil
end

return Demo
