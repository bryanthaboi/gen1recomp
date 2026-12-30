-- The field runs two independent clocks. AreaMapAnimation translates
-- material UVs, while FieldTextureManager swaps indexed images in VRAM.
-- Sea surfaces and breaking waves use both on the same triangles.
local Binary = require("src.import.gen5.Binary")
local Nitro = require("src.core.game4.Nitro")
local Materials = require("src.core.game4.title.Materials")
local Movement = require("src.core.game4.field.Movement")
local FieldTextures = {}
FieldTextures.__index = FieldTextures

function FieldTextures.new(cart)
  return setmetatable({cart=cart, clips={}}, FieldTextures)
end

-- Each entry has a 16-byte texture name and up to 18 (image, hold)
-- pairs. The hold times include the field tick that performed the swap.
function FieldTextures.parse(bytes)
  local r, tracks = Binary.reader(bytes), {}
  local count = r.u32(0)
  r.bounds(4, count * 52)
  for i=0,count-1 do
    local p = 4 + 52*i
    local name = r.sub(p,16):gsub("%z.*","")
    local track = {member=i+1, initial=r.u8(p+17)}
    for at=p+16,p+50,2 do
      local index, hold = r.u8(at), r.u8(at+1)
      if index == 255 then break end
      assert(hold > 0, "Invalid field texture hold")
      for _=1,hold do track[#track+1] = index end
    end
    assert(#track > 0, "Empty field texture sequence")
    tracks[name] = track
  end
  return tracks
end

function FieldTextures.frame(track, tick)
  -- The initial hold uses the image already loaded with the terrain.
  -- For sea_on that image differs from frame zero of the repeating clip.
  if tick < track.initial then return -1 end
  return track[tick % #track + 1]
end

function FieldTextures:images(set, material, key, createImage)
  if not self.tracks then
    self.tracks = FieldTextures.parse(self.cart:member("a/1/3/9",0))
  end
  local track = self.tracks[material.texture]
  if not track then return end
  set.frames = set.frames or {}
  if set.frames[key] then return set.frames[key] end
  if not track.source then
    track.source = Nitro.textures(self.cart:member("a/1/3/9",track.member))
  end
  -- The DS copies only the image indices. Keep each destination's palette,
  -- transparency and wrap mode, even when several maps share a sequence.
  local tex, palette = set.textures[material.texture], set.palettes[material.palette]
  local size = tex.width * tex.height / 2
  local base = set.r.sub(tex.offset, size)
  local frames = {track=track, [-1]=set.images[key]}
  for _,index in ipairs(track) do
    if not frames[index] then
      local src = assert(track.source.textureByIndex[index], "Missing field animation image")
      assert(tex.format == 3 and src.format == 3 and tex.width == src.width and tex.height == src.height,
        "Mismatched field animation image")
      local data = track.source.r.sub(src.offset, size)
      frames[index] = data == base and frames[-1]
        or createImage(tex, material.wrap, Nitro.pixels(set, tex, palette, data))
    end
  end
  set.frames[key] = frames
  return frames
end

-- All visible terrain uses the active area's clip, including neighboring
-- open-sea cells whose own area header has no animation. One sample per
-- field tick keeps the shoreline and both moving layers in phase.
function FieldTextures:sample(time, id)
  local tick = math.floor(time * Movement.rate + 1e-6)
  if not id or id == 0xffff then return tick end
  local clip = self.clips[id]
  if not clip then
    clip = Materials.textureAnimation(self.cart:member("a/1/4/0",id))
    self.clips[id] = clip
  end
  local frame = tick % clip.frames
  if clip.frame ~= frame then
    local uv = {}
    for index,name in pairs(clip.textureNames) do
      local s = clip:sample(frame,name)
      uv[index] = Nitro.uv(s)
    end
    clip.frame, clip.uv = frame, uv
  end
  return tick, clip.uv
end

-- MapModelNo_HasNoAreaMapAnimation excludes three filler models. 0xd1
-- is deliberately included, as its sea continues across the map edge.
local static = {[0xd0]=true,[0xd2]=true,[0xd3]=true}
function FieldTextures.apply(parts, model, tick, uv)
  if static[model] then uv = nil end
  for _,part in ipairs(parts) do
    local mat = part.material
    if mat then mat.fieldUV = uv and uv[mat.index] end
    local frames = part.frames
    if frames then
      local image = frames[FieldTextures.frame(frames.track,tick)]
      if part.image ~= image then
        part.mesh:setTexture(image)
        part.image = image
      end
    end
  end
end

return FieldTextures
