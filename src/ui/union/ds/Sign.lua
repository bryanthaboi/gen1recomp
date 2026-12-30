local Sign = {}

Sign.ART = {
  "..####################..",
  ".#oooooooooooooooooooo#.",
  "#oddddddddddddddddddddo#",
  "#odwwwwwwddwwwwwddwwwdo#",
  "#odwrrwwwddwbbwwddwwwdo#",
  "#odwrrwllddwbbwwddwgwdo#",
  "#odwwwwwwddwwwwwddwgwdo#",
  "#odwllllwddwlllwddwwwdo#",
  "#odwwwwwwddwwwwwddddddo#",
  "#odddddddddddddddwwwwdo#",
  "#odwwwwwwwwwwwdddwllwdo#",
  "#odwllllllllwwdddwwwwdo#",
  "#oddddddddddddddddddddo#",
  ".#oooooooooooooooooooo#.",
  "..####################..",
  "....#oo#........#oo#....",
  "....#oo#........#oo#....",
  "....#oo#........#oo#....",
  "....####........####....",
}

local INK = { ["#"] = { 64, 40, 24 }, o = { 184, 120, 64 }, d = { 136, 80, 40 }, w = { 248, 248, 240 },
  r = { 224, 72, 56 }, b = { 72, 112, 208 }, g = { 64, 168, 80 }, l = { 160, 160, 168 } }

local pose

function Sign.pose()
  if pose then return pose end
  local w, h = #Sign.ART[1], #Sign.ART
  local id = love.image.newImageData(w, h)
  for y, row in ipairs(Sign.ART) do
    for x = 1, w do
      local c = INK[row:sub(x, x)]
      if c then id:setPixel(x - 1, y - 1, c[1] / 255, c[2] / 255, c[3] / 255, 1) end
    end
  end
  local image = love.graphics.newImage(id)
  image:setFilter("nearest", "nearest")
  pose = { image = image, width = w, height = h }
  return pose
end

return Sign
