-- English Black, ov179 CDEMO_SCENE. Every member is a full 256² BGR555
-- bitmap. The DS uploads only a strip of it to the active 256x192 screen.
local Lz = require("src.import.gen5.Lz")
local Movie = {}
Movie.__index = Movie
local floor = math.floor

-- Timing in 60 Hz ticks, with the DS's own loading time before each clip.
local clips = {
  {path="a/2/2/5", music=1173, count=151, height=192, load=19, before=0, after=42, sound=513},
  {path="a/1/3/4", music=1003, count=670, height=170, load=26, before=80, after=20, sound=2681},
  {path="a/2/2/6", music=1004, count=174, height=192, load=25, before=0, after=0, sound=681},
}
Movie.clips = clips
local titleLoad = 53
local duration = 0
for _,clip in ipairs(clips) do
  clip.start = duration + clip.load
  duration = clip.start + clip.before + clip.count*4 + clip.after
  clip.stop = duration
end
Movie.duration = (duration + titleLoad) / 60

function Movie.at(seconds)
  local tick = floor(seconds * 60 + 1e-6)
  for _,clip in ipairs(clips) do
    if tick >= clip.start and tick < clip.stop then
      local index = floor((tick - clip.start - clip.before) / 4)
      if index >= 0 and index < clip.count then return clip, index end
      return clip
    end
  end
end

function Movie.new(cart)
  return setmetatable({cart=cart, colors={}, pixels={}}, Movie)
end

local function channel(v)
  -- The 2D engine expands BGR555 into its six-bit compositor with a
  -- zero low bit. Expand those six bits to eight for display.
  return v*8 + floor(v/8)
end

function Movie:decode(clip, index)
  local bytes = Lz.decode(self.cart:member(clip.path,index), 131072)
  assert(#bytes == 131072, "Invalid opening movie frame")
  local pixels, colors = self.pixels, self.colors
  local n = 256 * clip.height
  for i = 1,n do
    local lo, hi = bytes:byte(2*i-1, 2*i)
    local v = lo + 256*(hi%128)
    local pixel = colors[v]
    if not pixel then
      pixel = string.char(channel(v%32),channel(floor(v/32)%32),channel(floor(v/1024)),255)
      colors[v] = pixel
    end
    pixels[i] = pixel
  end
  return table.concat(pixels,"",1,n)
end

-- Keep one texture throughout each clip, even on a 120 Hz display.
function Movie:draw(seconds)
  local clip, index = Movie.at(seconds)
  if not index then return end
  if self.clip ~= clip or self.index ~= index then
    local data = love.image.newImageData(256,clip.height,"rgba8",self:decode(clip,index))
    if self.clip ~= clip then
      if self.image then self.image:release() end
      self.image = love.graphics.newImage(data)
      self.image:setFilter("nearest","nearest")
    else
      self.image:replacePixels(data)
    end
    data:release()
    self.clip, self.index = clip, index
  end
  love.graphics.draw(self.image,0,(192-clip.height)/2)
end

return Movie
