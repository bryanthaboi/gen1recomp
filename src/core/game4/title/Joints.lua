-- Nitro BCA0 joint tracks. The title files each contain one animation.
-- Offsets within a clip are relative to its J\0AC header.
local Binary = require("src.import.gen5.Binary")
local Joints = {}
Joints.__index = Joints
local floor, sqrt = math.floor, math.sqrt
local function has(bits, mask) return bits % (2 * mask) >= mask end
local function fixed(value) return floor(value * 4096) / 4096 end
local zero, one = {0, 0, 0}, {1, 1, 1}
local identity = {1,0,0, 0,1,0, 0,0,1, pivot=true}
local rest = {1,0,0,0, 0,1,0,0, 0,0,1,0, scale=one}

-- Rotations stay in DS row-vector order until the final affine transform.
local function cross(m)
  m[7] = fixed(m[2] * m[6] - m[3] * m[5])
  m[8] = fixed(m[3] * m[4] - m[1] * m[6])
  m[9] = fixed(m[1] * m[5] - m[2] * m[4])
  return m
end

local function rotation(r, id)
  if id >= 0x8000 then
    -- One entry is +/-1. The remaining 2x2 occupies the other rows and columns.
    local p = r.u32(12) + (id - 0x8000) * 6
    local flags, a, b = r.u16(p), r.s16(p+2)/4096, r.s16(p+4)/4096
    local pivot = flags % 16
    assert(pivot < 9, "Invalid BCA0 rotation pivot")
    local values = {a, b, has(flags, 32) and -b or b, has(flags, 64) and -a or a}
    local m, k = {0,0,0, 0,0,0, 0,0,0, pivot=true}, 1
    m[pivot+1] = has(flags, 16) and -1 or 1
    for i = 0, 8 do
      if floor(i/3) ~= floor(pivot/3) and i%3 ~= pivot%3 then
        m[i+1], k = values[k], k+1
      end
    end
    return m
  end
  -- The sixth signed 13-bit value is split across words 4,0,1,2,3 in
  -- descending significance. The third row is reconstructed in fixed point.
  local p = r.u32(16) + id * 10
  local m, tail = {}, r.u16(p+8) % 8
  for i = 0, 4 do
    local v = r.s16(p+2*i)
    m[i+1] = floor(v/8) / 4096
    if i < 4 then tail = tail * 8 + v % 8 end
  end
  m[6] = ((tail + 4096) % 8192 - 4096) / 4096
  return cross(m)
end

local function clip(bytes)
  local r = Binary.reader(bytes)
  assert(r.sub(0,4) == "BCA0" and r.u32(8) <= r.size and r.u16(14) > 0, "Invalid BCA0 header")
  local base = r.u32(r.u16(12))
  assert(r.sub(base,4) == "JNT0" and r.u8(base+9) > 0, "Missing BCA0 joint animation")
  local entry = base + 8 + r.u16(base+14)
  local offset = r.u32(entry+4)
  local data = Binary.reader(r.sub(base+offset, r.u32(base+4)-offset))
  assert(data.sub(0,4) == "J\0AC", "Invalid BCA0 joint data")
  return data
end

function Joints.new(bytes)
  local r = clip(bytes)
  local frames, count, flags = r.u16(4), r.u16(6), r.u32(8)
  assert(frames > 0 and count > 0 and count <= 256, "Invalid BCA0 dimensions")
  local nodes, rotations = {}, {}
  local function lookup(id)
    if not rotations[id] then rotations[id] = rotation(r, id) end
    return rotations[id]
  end
  local p
  local function channel(constant, kind)
    local at = p
    if constant then
      p = at + (kind == "scale" and 8 or 4)
      if kind == "rotation" then return lookup(r.u16(at)) end
      return r.s32(at) / 4096
    end
    p = at + 8
    local bits, offset = r.u32(at), r.u32(at+4)
    local step = 2 ^ floor(bits / 0x40000000)
    local last = step == 1 and 0 or floor(bits/65536)%8192
    assert(step <= 4 and last%step == 0 and last < frames, "Invalid BCA0 key spacing")
    local keys = last/step + frames - last
    local short = kind == "rotation" or has(bits, 0x20000000)
    local read = short and r.s16 or r.s32
    -- Scale keys are interleaved with their reciprocals.
    local stride = (short and 2 or 4) * (kind == "scale" and 2 or 1)
    r.bounds(offset, keys*stride)
    local curve = {step=step, last=last}
    for i = 0, keys-1 do
      local addr = offset + i*stride
      curve[i] = kind == "rotation" and lookup(r.u16(addr)) or read(addr)/4096
    end
    return curve
  end
  local function axes(tag, mask, kind)
    return {channel(has(tag, mask), kind), channel(has(tag, 2*mask), kind),
      channel(has(tag, 4*mask), kind)}
  end
  for i = 0, count-1 do
    p = r.u16(20 + i*2)
    local tag = r.u32(p)
    p = p + 4
    local node = {translation=zero, rotation=identity, scale=one}
    nodes[floor(tag/0x1000000)] = node
    -- A missing component uses the model's bind pose. Explicit identity
    -- takes priority over constant bits, which can remain set on unused axes.
    if not has(tag, 1) then
      if not has(tag, 2) then
        node.translation = not has(tag, 4) and axes(tag, 8, "translation") or nil
      end
      if not has(tag, 0x40) then
        node.rotation = not has(tag, 0x80) and channel(has(tag, 0x100), "rotation") or nil
      end
      if not has(tag, 0x200) then
        node.scale = not has(tag, 0x400) and axes(tag, 0x800, "scale") or nil
      end
    end
  end
  return setmetatable({nodes=nodes, count=count, frames=frames,
    interpolate=has(flags, 1), loop=has(flags, 2)}, Joints)
end

local function blend(a, b, t)
  local m = {}
  for i = 1, (a.pivot and b.pivot) and 9 or 6, 3 do
    local x = a[i] + (b[i] - a[i])*t
    local y = a[i+1] + (b[i+1] - a[i+1])*t
    local z = a[i+2] + (b[i+2] - a[i+2])*t
    local length = sqrt(x*x + y*y + z*z)
    if length == 0 then return a end
    m[i], m[i+1], m[i+2] = x/length, y/length, z/length
  end
  return m[9] and m or cross(m)
end

local function value(curve, frame)
  if type(curve) == "number" or not curve.step then return curve end
  -- Sparse tracks finish with a run of individual keys after the last
  -- complete interval. Both title clips take the dense path.
  local key = frame
  if curve.step > 1 then
    local endKey = math.min(frame, curve.last)
    key = endKey / curve.step + (frame - endKey)
  end
  local i = floor(key)
  local a = curve[i]
  if key == i then return a end
  local b = curve[i+1] or curve[0]
  if type(a) == "table" then return blend(a, b, key-i) end
  return fixed(a + (b-a)*(key-i))
end

local function length(m, i)
  return sqrt(m[i]^2 + m[i+4]^2 + m[i+8]^2)
end

-- Return a fresh column-vector matrix so the caller can apply parent scale
-- compensation. The extra three results are this node's local scales.
function Joints:sample(tick, index, bind)
  local frame = tick % self.frames
  if not self.interpolate or (not self.loop and frame >= self.frames-1) then frame = floor(frame) end
  local node = self.nodes[index]
  bind = bind or rest
  local t, r, s = node and node.translation, node and node.rotation, node and node.scale
  local x, y, z = bind[4], bind[8], bind[12]
  if t then x, y, z = value(t[1], frame), value(t[2], frame), value(t[3], frame) end
  if not s or not r then
    local bs = bind.scale or {length(bind,1), length(bind,2), length(bind,3)}
    s = s or bs
    if not r then
      r = {}
      for i = 1, 3 do
        local k = bs[i] == 0 and 1 or bs[i]
        r[i*3-2], r[i*3-1], r[i*3] = bind[i]/k, bind[i+4]/k, bind[i+8]/k
      end
    end
  end
  local sx, sy, sz = value(s[1], frame), value(s[2], frame), value(s[3], frame)
  local m = value(r, frame)
  return {m[1]*sx, m[4]*sy, m[7]*sz, x,
          m[2]*sx, m[5]*sy, m[8]*sz, y,
          m[3]*sx, m[6]*sy, m[9]*sz, z}, sx, sy, sz
end

return Joints
