-- Nitro title animations, sampled at the same integer tick as the model.
-- Match by material name within each model. Some tail tracks in the main
-- animation have no matching material there and do not belong to the sparkles.
local Binary = require("src.import.gen5.Binary")
local Nitro = require("src.core.game4.Nitro")
local Materials = {}
Materials.__index = Materials
local floor = math.floor

local function nameAt(r, pos)
  return (r.sub(pos, 16):gsub("%z.*", ""))
end

local function dictionary(r, pos, stride)
  local count, size = r.u8(pos + 1), r.u16(pos + 2)
  local entries = pos + r.u16(pos + 6)
  local names = entries + r.u16(entries + 2)
  r.bounds(pos, size)
  assert(count > 0 and r.u16(entries) == stride and names >= entries + 4 + count * stride
    and names + 16 * count <= pos + size, "Invalid title animation dictionary")
  return entries + 4, names, count
end

-- Each G3D file starts with a section offset table. The first dictionary
-- indexes animations relative to the section, then all offsets are local
-- to the animation itself.
local function animation(bytes, file, block, tag)
  local r = Binary.reader(bytes)
  local section = r.u32(16)
  assert(r.sub(0, 4) == file and r.sub(section, 4) == block, "Invalid title animation")
  local size = r.u32(section + 4)
  r.bounds(section, size)
  local entry = dictionary(r, section + 8, 4)
  local offset = r.u32(entry)
  r = Binary.reader(r.sub(section + offset, size - offset))
  assert(r.sub(0, 4) == "M\0" .. tag and r.u16(4) > 0, "Invalid title material track")
  return r
end

-- The title uses constants and full-rate tracks. Texture vectors store the
-- constant or offset in the next word. Color and alpha pack it into bits 0..15.
local function channel(r, pos, frames, kind)
  local info = r.u32(pos)
  local vector = kind == "uv"
  local value = vector and r.s32(pos + 4) or r.u16(pos)
  if floor(info / 0x20000000) % 2 == 1 then
    return function() return value end
  end
  assert(info < 0x40000000, "Unsupported title material sample step")
  local read, width = r.u16, 2
  if vector then
    if floor(info / 0x10000000) % 2 == 1 then read = r.s16
    else read, width = r.s32, 4 end
  elseif kind == "alpha" then
    read, width = r.u8, 1
  end
  r.bounds(value, frames * width)
  return function(frame) return read(value + frame * width) end
end

-- A turn is a pair of fixed-point numbers, sine then cosine.
local function turn(r, pos, frames)
  local info, value = r.u32(pos), r.u32(pos + 4)
  if floor(info / 0x20000000) % 2 == 1 then
    local sin, cos = r.s16(pos + 4) / 4096, r.s16(pos + 6) / 4096
    return function() return sin, cos end
  end
  assert(info < 0x40000000, "Unsupported title material sample step")
  r.bounds(value, frames * 4)
  return function(frame)
    return r.s16(value + frame * 4) / 4096, r.s16(value + frame * 4 + 2) / 4096
  end
end

local function textureMatrix(r, pos, frames)
  local scaleS, scaleT = channel(r, pos, frames, "uv"), channel(r, pos + 8, frames, "uv")
  local transS, transT = channel(r, pos + 24, frames, "uv"), channel(r, pos + 32, frames, "uv")
  local rotate = turn(r, pos + 16, frames)
  return function(out, frame)
    local sin, cos = rotate(frame)
    Nitro.textureMatrix(out, scaleS(frame) / 4096, scaleT(frame) / 4096, sin, cos,
      transS(frame) / 4096, transT(frame) / 4096)
  end
end

local function materialColor(r, pos, frames)
  -- The three intervening channels (ambient, specular, emission) stay fixed.
  local diffuse = channel(r, pos, frames, "rgb")
  local alpha = channel(r, pos + 16, frames, "alpha")
  return function(out, frame)
    local c = diffuse(frame)
    out.color = {c % 32 / 31, floor(c / 32) % 32 / 31, floor(c / 1024) % 32 / 31}
    out.alpha = alpha(frame) / 31
  end
end

local function pattern(r, pos, frames)
  local count, offset = r.u16(pos), r.u16(pos + 6)
  local keys = {}
  assert(count > 0 and count <= frames, "Invalid title pattern key count")
  for i = 1, count do
    local at = offset + 4 * (i - 1)
    local tick, texture, palette = r.u16(at), r.u8(at + 2), r.u8(at + 3)
    assert((i == 1 and tick == 0 or i > 1 and tick > keys[i - 1].tick)
      and tick < frames, "Invalid title pattern key time")
    assert(texture < r.u8(6) and (palette == 255 or palette < r.u8(7)), "Invalid title pattern index")
    keys[i] = {tick = tick, texture = nameAt(r, r.u16(8) + 16 * texture)}
    if palette ~= 255 then keys[i].palette = nameAt(r, r.u16(10) + 16 * palette) end
  end
  -- The keys are unevenly spaced. Hold the last change through this tick.
  return function(out, frame)
    local lo, hi = 1, count
    while lo < hi do
      local mid = floor((lo + hi + 1) / 2)
      if keys[mid].tick <= frame then lo = mid else hi = mid - 1 end
    end
    out.texture, out.palette = keys[lo].texture, keys[lo].palette
  end
end

local function add(self, bytes, file, block, tag, base, stride, decode)
  local r = animation(bytes, file, block, tag)
  local entries, names, count = dictionary(r, base, stride)
  self.frames = self.frames or r.u16(4)
  assert(self.frames == r.u16(4), "Mismatched title material duration")
  for i = 0, count - 1 do
    local name = nameAt(r, names + 16 * i)
    if file == "BTA0" then self.textureNames[i] = name end
    local layers = self.tracks[name] or {}
    layers[#layers + 1] = decode(r, entries + stride * i, self.frames)
    self.tracks[name] = layers
  end
end

-- Field props such as Violet Gym use the same texture matrix tracks.
-- Area animations bind by material index and need the dictionary order.
function Materials.textureAnimation(bytes)
  local self = setmetatable({tracks = {}, textureNames = {}}, Materials)
  add(self, bytes, "BTA0", "SRT0", "AT", 8, 40, textureMatrix)
  return self
end

-- Props can also swap whole pictures, like the light in Ilex Forest.
function Materials.texturePattern(bytes)
  local self = setmetatable({tracks = {}}, Materials)
  add(self, bytes, "BTP0", "PAT0", "PT", 12, 8, pattern)
  return self
end

-- The mist in Ecruteak Gym fades in and out.
function Materials.colorAnimation(bytes)
  local self = setmetatable({tracks = {}}, Materials)
  add(self, bytes, "BMA0", "MAT0", "AM", 8, 20, materialColor)
  return self
end

function Materials.new(cart, model)
  local self = setmetatable({tracks = {}}, Materials)
  if model == 25 then
    self = Materials.textureAnimation(cart:member("a/0/4/6", 27))
    add(self, cart:member("a/0/4/6", 28), "BMA0", "MAT0", "AM", 8, 20, materialColor)
    add(self, cart:member("a/0/4/6", 29), "BTP0", "PAT0", "PT", 12, 8, pattern)
  elseif model == 38 then
    add(self, cart:member("a/0/4/6", 40), "BTP0", "PAT0", "PT", 12, 8, pattern)
  elseif model == 20 then
    -- SoulSilver Lugia title model: BTP0 (23) has 0 tracks (empty), and
    -- BMA0 (24) follows it instead of preceding it like Ho-Oh (28/29).
    self = Materials.textureAnimation(cart:member("a/0/4/6", 22))
    add(self, cart:member("a/0/4/6", 24), "BMA0", "MAT0", "AM", 8, 20, materialColor)
  else
    error("Unknown title model")
  end
  return self
end

function Materials:sample(tick, matName)
  local out, layers = {}, self.tracks[matName]
  if layers then
    local frame = floor(tick) % self.frames
    for i = 1, #layers do layers[i](out, frame) end
  end
  return out
end

return Materials
