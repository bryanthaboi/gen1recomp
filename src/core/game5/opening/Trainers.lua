-- ov204/intro_g3d.c uses one object for both the entrance and the
-- boy/girl selector. The choice animation is scrubbed in both directions.
local Nitro = require("src.core.game4.Nitro")
local Model = require("src.core.game4.title.Model")
local Joints = require("src.core.game4.title.Joints")
local Materials = require("src.core.game4.title.Materials")
local Trainers = {}
Trainers.__index = Trainers

function Trainers.new(read)
  return setmetatable({
    model=Model.new(read(25)),
    reveal={rig=Joints.new(read(27)), colors=Materials.colorAnimation(read(28))},
    choice={rig=Joints.new(read(23)), colors=Materials.colorAnimation(read(24)),
      pattern=Materials.texturePattern(read(26))},
    meshes={},images={},
  },Trainers)
end

local function image(self,part,pattern)
  local name = pattern.texture or part.texture
  if not self.images[name] then
    local set = self.model.set
    local tex,pal = set.textures[name],set.palettes[pattern.palette or part.palette]
    local data = love.image.newImageData(tex.width,tex.height,"rgba8",Nitro.pixels(set,tex,pal))
    local picture = love.graphics.newImage(data)
    data:release()
    picture:setFilter("nearest","nearest")
    if part.wrap%4==3 then picture:setWrap("repeat","repeat") end
    self.images[name] = picture
  end
  return self.images[name]
end

function Trainers:update(anim,frame)
  local model = self.model
  for i=0,model.count-1 do
    model:pose(i,anim.rig:sample(frame,i,model.nodes[i].bind))
  end
  for _,part in ipairs(model:skin()) do
    local key = part.material
    local color = anim.colors:sample(frame,key)
    local pattern = anim.pattern and anim.pattern:sample(frame,key) or {}
    local vertices = {}
    for i,v in ipairs(part.vertices) do
      -- Orthographic camera with +/-8 and +/-6 world-unit extents.
      vertices[i] = {128+16*v[1],96-16*v[2],v[4],v[5],1,1,1,color.alpha or part.alpha}
    end
    local mesh = self.meshes[key]
    if not mesh then
      mesh = love.graphics.newMesh(#vertices,"triangles","dynamic")
      self.meshes[key] = mesh
    end
    mesh:setTexture(image(self,part,pattern))
    mesh:setVertices(vertices)
  end
end

function Trainers:draw(tick,boy,stage)
  local endReveal = self.reveal.rig.frames-1
  local anim,frame
  if stage~="gender" then self.returnFrom=nil end
  if stage=="selector" and tick<endReveal then
    anim,frame = self.reveal,tick
  elseif stage=="selector" then
    anim,frame = self.choice,60
  elseif stage=="name" then
    -- INTRO_G3D_SetAnimMode 3/4 starts from the selected side even
    -- when the player chose it with a single tap.
    anim=self.choice
    local distance=math.min(50,tick)
    if self.stage=="name" and self.frame==(boy and 0 or 120) then distance=50 end
    frame=boy and 50-distance or 70+distance
  else
    anim = self.choice
    local goal = boy and 50 or 70
    local start = self.anim==anim and self.frame or 60
    local step = tick-(self.tick or 0)
    if self.stage~=stage or step<0 then step = tick end
    -- Declining the confirmation rewinds the full selection track to
    -- frame 60 before the highlight moves back onto a trainer.
    if self.stage=="name" then self.returnFrom=start end
    if self.returnFrom then
      local duration=math.abs(60-self.returnFrom)
      if tick<duration then
        start,step,goal = self.returnFrom,tick,60
      else
        start,step,self.returnFrom = 60,tick-duration,nil
      end
    end
    frame = math.max(start-step,math.min(goal,start+step))
  end
  if self.anim~=anim or self.frame~=frame then self:update(anim,frame) end
  self.tick,self.anim,self.frame = tick,anim,frame
  self.stage = stage
  -- The four banner materials sit at Z=-2, both trainers at Z=0.
  for i=1,6 do love.graphics.draw(self.meshes["m"..i]) end
end

return Trainers
