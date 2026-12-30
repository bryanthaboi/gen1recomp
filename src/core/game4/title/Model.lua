-- Animated BMD0 models. Nitro's SBC stream selects a joint for a shape, but
-- the display list can also restore a different matrix for each vertex.
local Binary = require("src.import.gen5.Binary")
local Nitro = require("src.core.game4.Nitro")
local Model = {}
Model.__index = Model
local floor, sqrt = math.floor, math.sqrt
local function has(bits, mask) return bits % (2 * mask) >= mask end
local identity = {1,0,0,0, 0,1,0,0, 0,0,1,0}

-- Transpose the DS row-vector transforms into 3x4 column-vector matrices.
local function bindMatrix(r, offset)
  local flags, at = r.u16(offset), offset + 4
  local x,y,z = 0,0,0
  local rot = {1,0,0, 0,1,0, 0,0,1}
  if not has(flags, 1) then
    x,y,z = r.s32(at)/4096, r.s32(at+4)/4096, r.s32(at+8)/4096
    at = at + 12
  end
  if not has(flags, 2) then
    if has(flags, 8) then
      local pivot = floor(flags/16)%16
      assert(pivot < 9, "Invalid BMD0 rotation pivot")
      local a,b = r.s16(at)/4096, r.s16(at+2)/4096
      local values = {a, b, has(flags, 512) and -b or b, has(flags, 1024) and -a or a}
      local k = 1
      for i=0,8 do
        if floor(i/3) ~= floor(pivot/3) and i%3 ~= pivot%3 then
          rot[i+1], k = values[k], k+1
        else rot[i+1] = 0 end
      end
      rot[pivot+1] = has(flags, 256) and -1 or 1
      at = at + 4
    else
      rot[1] = r.s16(offset+2)/4096
      for i=2,9 do rot[i] = r.s16(at + (i-2)*2)/4096 end
      at = at + 16
    end
  end
  local sx,sy,sz = 1,1,1
  if not has(flags, 4) then
    sx,sy,sz = r.s32(at)/4096, r.s32(at+4)/4096, r.s32(at+8)/4096
  end
  return {rot[1]*sx,rot[4]*sy,rot[7]*sz,x,
          rot[2]*sx,rot[5]*sy,rot[8]*sz,y,
          rot[3]*sx,rot[6]*sy,rot[9]*sz,z, scale={sx,sy,sz}}
end

local function envelope(r, at, direction)
  local m = {}
  for i=0,2 do
    for j=0,2 do m[i*4+j+1] = r.s32(at + 4*(3*j+i))/4096 end
    m[i*4+4] = direction and 0 or r.s32(at+36+4*i)/4096
  end
  return m
end

local function compose(out, a, b, compensate)
  for i=0,8,4 do
    local x,y,z = a[i+1],a[i+2],a[i+3]
    out[i+4] = x*b[4]+y*b[8]+z*b[12]+a[i+4]
    if compensate then
      x,y,z = x/compensate[1],y/compensate[2],z/compensate[3]
    end
    out[i+1] = x*b[1]+y*b[5]+z*b[9]
    out[i+2] = x*b[2]+y*b[6]+z*b[10]
    out[i+3] = x*b[3]+y*b[7]+z*b[11]
  end
  return out
end

-- Maya segment scale compensation cancels the parent's local scale after
-- translation and before rotation. Both title files order parents first.
function Model:pose(i, matrix, sx, sy, sz)
  local node = self.nodes[i]
  matrix = matrix or node.bind
  local scale = matrix.scale or node.bind.scale
  node.scale[1],node.scale[2],node.scale[3] = sx or scale[1],sy or scale[2],sz or scale[3]
  local parent = self.nodes[node.parent]
  return compose(self.world[i], self.world[node.parent] or identity, matrix,
    node.compensate and parent.scale)
end

local function rgb(value)
  return {value%32/31, floor(value/32)%32/31, floor(value/1024)%32/31}
end

local function copy(t)
  local out = {}
  for k,v in pairs(t) do out[k] = v end
  return out
end

-- A field bank can lack a picture. Leave out the same shapes as Nitro.model,
-- because the field matches the posed parts to its meshes by number.
local function shape(self, r, at, material, state)
  local dressed, tex = Nitro.dressed(self.set, material, self.shared)
  if not dressed and self.shared then return end
  assert(tex or self.shared or not material.texture, "Missing title texture")
  local part = copy(material)
  part.node = state.slot.id
  part.vertices = Nitro.triangles(r, at+r.u32(at+8), r.u32(at+12), self.posScale/4096, tex, state)
  if self.shared and #part.vertices == 0 then return end
  local posed = copy(part)
  posed.vertices = {}
  -- Quads and strips share vertices. Transform each only once per frame.
  for i,v in ipairs(part.vertices) do
    if not v.output then
      v.output = {0,0,0,v[4],v[5],v[6],v[7],v[8],v[9]}
      self.points[#self.points+1] = v
    end
    posed.vertices[i] = v.output
  end
  self.parts[#self.parts+1] = part
  self.skinned[#self.skinned+1] = posed
end

function Model.shade(t, _, p, r)
  t.diffuse,t.ambient = rgb(r.u16(p+4)),rgb(r.u16(p+6))
  t.specular,t.emission = rgb(r.u16(p+8)),rgb(r.u16(p+10))
end

local function scene(self, r, m)
  local pc, mat, shp, evp = m+r.u32(m+4), m+r.u32(m+8), m+r.u32(m+12), m+r.u32(m+16)
  local materials = Nitro.materials(r, mat, function(t, name, p)
    t.material = name
    Model.shade(t, name, p, r)
    t.faces = floor(r.u8(p+12)/64)
  end)
  local shapes, active = {}
  Nitro.dictionary(r, shp, function(_, at, i) shapes[i] = shp+r.u32(at) end)
  local state = {stack={}}
  local function byte()
    assert(pc<mat, "Truncated model scene command")
    pc = pc + 1
    return r.u8(pc-1)
  end
  while pc < mat do
    local code = byte()
    local op = code%32
    if op == 1 then return
    elseif op == 2 then pc = pc+2 -- NODE visibility
    elseif op == 3 then state.slot = assert(state.stack[byte()], "Missing title matrix")
    elseif op == 4 then active = assert(materials[byte()], "Missing title material")
    elseif op == 5 then shape(self, r, shapes[byte()], active, state)
    elseif op == 6 or op == 7 or op == 8 then
      local i = byte()
      local node = assert(self.nodes[i],"Missing scene joint")
      if op == 6 then
        local parent, flags = byte(), byte()
        if parent ~= i then
          assert(parent < i, "Unexpected title joint order")
          node.parent = parent
        end
        node.compensate = self.scalingRule == 1 and has(flags, 1)
      elseif op == 7 then node.billboard = true
      else node.billboardY = true end
      state.slot = node
      if has(code, 32) then state.stack[byte()] = node end
      if has(code, 64) then byte() end -- parent already recorded in NODEDESC
    elseif op == 9 then
      -- Snapshot references, since later nodes reuse matrix stack slots.
      local dst, count = byte(), byte()
      local mix = {matrix={}, normal={}}
      for j=1,count do
        local src, index, weight = byte(), byte(), byte()/256
        local at = evp + index*84
        mix[j] = {node=state.stack[src], weight=weight, inv=envelope(r,at),
          invN=envelope(r,at+48,true)}
      end
      self.mixes[#self.mixes+1] = mix
      state.stack[dst],state.slot = mix,mix
    elseif op == 12 then
      -- ENVMAP supplies the active material number and a reserved byte.
      -- Only this binding uses camera-space normals for its coordinates.
      local index,reserved=byte(),byte()
      assert(active and materials[index]==active and reserved==0,"Invalid environment map command")
      active = copy(active)
      active.environment = true
    elseif op == 13 then
      active.projected = true
      pc = pc+2
    elseif op ~= 0 and op ~= 11 then error("Unsupported title scene command "..code) end
  end
  error("Unterminated title scene")
end

-- Normal texture generation adds a camera-dependent displacement to
-- each vertex's original UV. Convert the effect matrix's upward V axis
-- to the image's downward axis. rightX/rightZ describe the camera yaw.
function Model.environmentUV(effect,v,s,c,rightX,rightZ)
  local x,y,z=v[10],v[11],v[12]
  x,z=x*rightX+z*rightZ,z*rightX-x*rightZ
  y,z=y*c-z*s,y*s+z*c
  local u,t=x,y
  if effect then
    u=x*effect[1]+y*effect[5]+z*effect[9]+effect[13]
    t=x*effect[2]+y*effect[6]+z*effect[10]+effect[14]
  end
  return v[4]+u/2,v[5]-t/2
end

-- The title bundles its textures. Field props share an area texture bank.
function Model.new(bytes, externalSet)
  local r = Binary.reader(bytes)
  assert(r.sub(0,4) == "BMD0" and r.u32(8) <= r.size, "Invalid title model")
  local block, m = r.u32(16)
  assert(r.sub(block,4) == "MDL0", "Missing title model block")
  Nitro.dictionary(r, block+8, function(_, at, i)
    if i == 0 then m = block+r.u32(at) end
  end)
  local self = setmetatable({nodes={}, parts={}, skinned={}, points={}, world={}, mixes={},
    set=externalSet or Nitro.textures(bytes), shared=externalSet ~= nil, count=r.u8(m+65), scalingRule=r.u8(m+21),
    posScale=r.s32(m+28)/4096, scratch={}}, Model)
  Nitro.dictionary(r, m+64, function(name, at, i)
    self.nodes[i] = {name=name, id=i, bind=bindMatrix(r,m+64+r.u32(at)),
      scale={}, normal={}, billboard=false}
    self.world[i] = {}
  end)
  scene(self, r, m)
  for i=0,self.count-1 do self:pose(i) end
  return self
end

local function blend(out, mix, key, inv, scratch)
  for i=1,12 do out[i] = 0 end
  for _,link in ipairs(mix) do
    compose(scratch, link.node[key], link[inv])
    for i=1,12 do out[i] = out[i] + scratch[i]*link.weight end
  end
end

-- A billboard keeps its place and size and turns to the camera, which looks
-- down by the angle with this sine and cosine. The title draws its own.
-- size scales the whole model, for a light that is going out.
function Model:face(sin, cos, size)
  size = size or 1
  self.facing, self.size = {size,0,0, 0,size*cos,size*sin, 0,-size*sin,size*cos}, size
end

local function turned(self, m)
  local out, face = {}, self.facing
  for j=1,3 do
    local size = sqrt(m[j]*m[j]+m[j+4]*m[j+4]+m[j+8]*m[j+8])
    for i=0,2 do out[4*i+j] = face[3*i+j]*size end
  end
  out[4],out[8],out[12] = m[4]*self.size,m[8]*self.size,m[12]*self.size
  return out
end

-- SBC BBY keeps the upright axis and rotates only in azimuth. The field
-- camera looks along Z with no yaw. Keep translation and per-axis scale
-- even when the ordinary billboard matrix includes the camera pitch.
local function upright(m,size)
  local function length(j)
    return sqrt(m[j]^2 + m[j+4]^2 + m[j+8]^2)*size
  end
  return {length(1),0,0,m[4]*size, 0,length(2),0,m[8]*size, 0,0,length(3),m[12]*size}
end

function Model:skin(world)
  world = world or self.world
  for i=0,self.count-1 do
    local node, m = self.nodes[i], world[i]
    if node.billboardY then m = upright(m,self.size or 1)
    elseif node.billboard and self.facing then m = turned(self, m) end
    node.matrix = m
    -- In the title rig scaling is uniform. Strip it from the direction
    -- matrix as the DS does for MTX_SCALE, retaining rotation only.
    local n = node.normal
    for j=1,3 do
      local x,y,z = m[j],m[j+4],m[j+8]
      local len = sqrt(x*x+y*y+z*z)
      if len == 0 then len = 1 end
      n[j],n[j+4],n[j+8] = x/len,y/len,z/len
    end
    n[4],n[8],n[12] = 0,0,0
  end
  for _,mix in ipairs(self.mixes) do
    blend(mix.matrix,mix,"matrix","inv",self.scratch)
    blend(mix.normal,mix,"normal","invN",self.scratch)
  end
  for _,v in ipairs(self.points) do
    local out, m = v.output, v.binding.matrix
    local x,y,z = v[1],v[2],v[3]
    out[1] = m[1]*x + m[2]*y + m[3]*z + m[4]
    out[2] = m[5]*x + m[6]*y + m[7]*z + m[8]
    out[3] = m[9]*x + m[10]*y + m[11]*z + m[12]
    if v[10] then
      m = v.binding.normal
      x,y,z = v[10],v[11],v[12]
      out[10] = m[1]*x + m[2]*y + m[3]*z
      out[11] = m[5]*x + m[6]*y + m[7]*z
      out[12] = m[9]*x + m[10]*y + m[11]*z
    end
  end
  return self.skinned
end

return Model
