-- Small animated models that a Show plays in the field: earth that flies up,
-- a scent, the flash that a Pokémon leaves behind (field_move_effects.c). Few
-- flat pieces, so they are projected here and drawn from back to front over
-- the finished picture. Nothing in the field stands in front of them.
local Model = require("src.core.game4.title.Model")
local Nitro = require("src.core.game4.Nitro")
local Props = require("src.core.game4.Props")
local Effect = {}
Effect.__index = Effect

-- member is the model and clips its animations, all in one archive.
function Effect.new(cart, path, member, clips)
  local bytes = cart:member(path, member)
  local set = Nitro.textures(bytes)
  local self = setmetatable({set=set, model=Model.new(bytes, set), clips={}, images={}, frames=0}, Effect)
  local source = {member=function(_, _, id) return cart:member(path, id) end}
  for i, id in ipairs(clips) do
    self.clips[i] = Props.load(source, id)
    self.frames = math.max(self.frames, self.clips[i].frames)
  end
  return self
end

local function image(self, part, name, palette)
  local key = name .. "/" .. palette
  if not self.images[key] then
    local tex = self.set.textures[name]
    local pixels = love.image.newImageData(tex.width, tex.height, "rgba8",
      Nitro.pixels(self.set, tex, self.set.palettes[palette]))
    local made = love.graphics.newImage(pixels)
    pixels:release()
    made:setFilter("nearest", "nearest")
    local function wrap(bits) return bits % 2 == 0 and "clamp" or math.floor(bits / 4) % 2 == 1 and "mirroredrepeat" or "repeat" end
    made:setWrap(wrap(part.wrap), wrap(math.floor(part.wrap / 2)))
    self.images[key] = made
  end
  return self.images[key]
end

-- One frame of the clips, at a place in model units. drawn in DS pixels.
function Effect:draw(scene, x, y, z, frame)
  local g, model = love.graphics, self.model
  frame = math.min(frame, self.frames - 1)
  local looks = {}
  for _, clip in ipairs(self.clips) do
    local at = math.min(frame, clip.frames - 1)
    if clip.joints then
      for i = 0, model.count - 1 do model:pose(i, clip:sample(at, i, model.nodes[i].bind)) end
    else
      for name in pairs(clip.tracks) do
        looks[name] = looks[name] or {}
        for key, value in pairs(clip:sample(at, name)) do looks[name][key] = value end
      end
    end
  end
  local shapes = {}
  for i, part in ipairs(model:skin()) do
    local look = looks[part.material] or {}
    local alpha = look.alpha or part.alpha or 1
    local list, depth = {}, 0
    for j, v in ipairs(part.vertices) do
      local px, py, size = scene:project(x + v[1], y + v[2], z + v[3])
      if not px then list = nil; break end
      local u, w = v[4], v[5]
      if look.scaleU then
        u, w = u * look.scaleU + w * (look.skewV or 0) + look.offsetU,
          u * (look.skewU or 0) + w * look.scaleV + look.offsetV
      end
      list[j], depth = {px / 2, py / 2, u, w, v[6], v[7], v[8], 1}, depth + size
    end
    if list and list[1] and alpha > 0 then
      local a, b, c = list[1], list[2], list[3]
      -- Material faces: 1 back, 2 front, 3 both. y points down on the screen.
      local front = (b[1]-a[1]) * (c[2]-a[2]) - (b[2]-a[2]) * (c[1]-a[1]) <= 0
      if part.faces == 3 or front == (part.faces == 2) then
        shapes[#shapes+1] = {list=list, depth=depth / #list, alpha=alpha, order=i,
          image=image(self, part, look.texture or part.texture, look.palette or part.palette)}
      end
    end
  end
  table.sort(shapes, function(a, b)
    if a.depth ~= b.depth then return a.depth < b.depth end
    return a.order < b.order
  end)
  for _, s in ipairs(shapes) do
    self.mesh = self.mesh or g.newMesh(384, "triangles", "stream")
    self.mesh:setVertices(s.list)
    self.mesh:setDrawRange(1, #s.list)
    self.mesh:setTexture(s.image)
    g.setColor(1, 1, 1, s.alpha)
    g.draw(self.mesh)
  end
  g.setColor(1, 1, 1)
end

-- Plays it once where an actor stands, as one of the pictures of a Show.
-- each(tick) is told how far it is.
function Effect.play(show, actor, path, member, clips, ticks, each)
  local game = show.game
  local x, z, p = actor.x, actor.z, game.player
  local picture = {age=0}
  function picture:draw()
    self.model = self.model or Effect.new(game.cart, path, member, clips)
    self.model:draw(game.scene, x*16+8, game.world:height(p.map, x, z, p.y), z*16+8, self.age)
  end
  show.pictures = {picture}
  for tick = 1, ticks do
    show:wait(1)
    if each then each(tick) end
  end
  show.pictures = {}
end

return Effect
