-- Autumn leaves in front of the dance: two layers of tiles that drift apart
-- as they fall, with six pictures each. Reference: Task_LeavesEffect.
local Art = require("src.core.game4.UiArt")
local Leaves = {}
Leaves.__index = Leaves

local archive, tiles, colors = "a/1/7/4", 53, 54
-- The first picture of each layer, the one behind first, and its way.
local layers = {{first=47, way=-1}, {first=41, way=1}}
local pictures, hold = 6, 6

function Leaves.new(cart)
  return setmetatable({cart=cart, n=0, images={}}, Leaves)
end

function Leaves:tick() self.n = self.n+1 end

-- Over the finished field, in DS pixels.
function Leaves:draw()
  local g, n = love.graphics, self.n
  local picture = math.floor(n/hold)%pictures
  g.push("all")
  g.setColor(1,1,1)
  for _, layer in ipairs(layers) do
    local id = layer.first+picture
    local image = self.images[id]
      or Art.screen(self.cart, archive, tiles, id, colors, {height=256})
    self.images[id] = image
    local x, y = n*layer.way%256, n%256
    for _, dx in ipairs({0,-256}) do
      for _, dy in ipairs({0,-256}) do g.draw(image, x+dx, y+dy) end
    end
  end
  g.pop()
end

function Leaves:release()
  for _, image in pairs(self.images) do image:release() end
  self.images = {}
end

return Leaves
