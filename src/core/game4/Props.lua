-- Moving parts of map props: shop signs, flags, fountains, forest light and
-- the webs in Azalea Gym. Reference: pokeheartgold's map_prop_animation.c.
-- Copies of a prop share their model and stay in step, as on the cartridge.
local Binary = require("src.import.gen5.Binary")
local Nitro = require("src.core.game4.Nitro")
local Model = require("src.core.game4.title.Model")
local Joints = require("src.core.game4.title.Joints")
local Materials = require("src.core.game4.title.Materials")
local Props = {}
Props.__index = Props

-- One record per prop: a flag byte, then up to four clips in a/1/0/6.
-- Flags 0 loop on their own and flags 8 pick a clip by the time of day.
-- Doors, escalators and puzzles use the rest and are played by the game.
function Props.clips(cart, outdoor, id)
  local r = Binary.reader(cart:member(outdoor and "a/1/0/7" or "a/1/0/8", id))
  local ids = {flags=r.u8(1)}
  if r.u8(0) == 0 then return ids end
  for i = 0, 3 do
    local member = r.u32(8 + 4*i)
    if member ~= 0xffffffff then ids[#ids+1] = member end
  end
  return ids
end

-- GF_RTC_GetTimeOfDayByHour and sTimeOfDayVisualState.
function Props.phase(hour)
  if hour < 4 or hour >= 20 then return 4 end
  return hour < 10 and 1 or hour < 17 and 2 or 3
end

-- A model with several joints needs their positions even at rest. Without
-- them the shop sign sits inside the shop instead of on its pole. So does a
-- single joint that moves, turns or scales the model: half a tile of floor
-- was missing in Slowpoke Well.
function Props.jointed(bytes)
  local r = Binary.reader(bytes)
  local block, model, root = r.u32(16)
  Nitro.dictionary(r, block + 8, function(_, at, i)
    if i == 0 then model = block + r.u32(at) end
  end)
  Nitro.dictionary(r, model + 64, function(_, at, i)
    if i == 0 then root = model + 64 + r.u32(at) end
  end)
  -- Bits 0-2: no translation, no rotation, no scale.
  return r.u8(model + 65) > 1 or r.u16(root) % 8 ~= 7
end

-- archive is where the clips are, unless they belong to a map prop.
function Props.new(cart, set, bytes, archive)
  return setmetatable({cart=cart, set=set, bytes=bytes, archive=archive, tracks={}}, Props)
end

function Props:pose()
  if not self.model then self.model = Model.new(self.bytes, self.set) end
  return self.model
end

-- One clip of a/1/0/6 or another archive. The file says itself what it moves.
function Props.load(cart, member, archive)
  local raw = cart:member(archive or "a/1/0/6", member)
  local kind = raw:sub(1, 4)
  local clip
  if kind == "BCA0" then
    -- Some clips have fewer tracks than the model has joints, or more. They
    -- pair up in order and a joint without a track keeps its place.
    clip = Joints.new(raw)
    clip.joints = true
  elseif kind == "BTA0" then clip = Materials.textureAnimation(raw)
  elseif kind == "BMA0" then clip = Materials.colorAnimation(raw)
  else clip = Materials.texturePattern(raw) end
  clip.kind = kind
  return clip
end

function Props:clip(member)
  local clip = self.tracks[member] or Props.load(self.cart, member, self.archive)
  self.tracks[member] = clip
  return clip
end

-- Set the parts to one field tick of a clip. Clips of different kinds can
-- play together, like the drifting mist in Ecruteak Gym. image(material, texture,
-- palette) supplies the picture for clips that swap textures.
function Props:apply(parts, member, tick, image, only)
  local clip = self:clip(member)
  local frame = math.floor(tick) % clip.frames
  local shown = parts.shown or {}
  parts.shown = shown
  local key = member * 65536 + frame
  if shown[clip.kind] == key then return end
  shown[clip.kind], parts.clip, parts.clipFrame = key, member, frame
  if clip.joints then
    local model = self:pose()
    for i = only or 0, only or model.count - 1 do
      model:pose(i, clip:sample(frame, i, model.nodes[i].bind))
    end
    parts.box = nil -- see Bounds.lua
    for i, pose in ipairs(model:skin()) do parts[i].mesh:setVertices(pose.vertices) end
    return
  end
  for _, part in ipairs(parts) do
    local mat = part.material
    if clip.tracks[mat.name] then
      local s = clip:sample(frame, mat.name)
      if s.scaleU then mat.fieldUV = Nitro.uv(s) end
      if s.alpha then part.alpha = s.alpha end
      if s.texture then part.mesh:setTexture(image(mat, s.texture, s.palette or mat.palette)) end
    end
  end
end

return Props
