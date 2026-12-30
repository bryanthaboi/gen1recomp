-- The earth that Dig throws up (RockDebris in field_move_effects.c): every
-- fifth field update another clod at each one who digs.
local Effect = require("src.core.game4.field.Effect")
local Debris = {}
Debris.__index = Debris
local gap, length = 5, 45

function Debris.new(game, actors)
  return setmetatable({game=game, actors=actors, age=0, pieces={}}, Debris)
end

function Debris:update()
  if self.age % gap == 0 then
    for _, a in ipairs(self.actors) do
      self.pieces[#self.pieces+1] = {x=a.x, z=a.z, born=self.age}
      self.game:effect(1574)
    end
  end
  while self.pieces[1] and self.age - self.pieces[1].born >= length do table.remove(self.pieces, 1) end
end

function Debris:draw()
  local game = self.game
  local p = game.player
  self.clod = self.clod or Effect.new(game.cart, "a/1/3/4", 8, {4,5,6,7})
  for _, piece in ipairs(self.pieces) do
    local y = game.world:height(p.map, piece.x, piece.z, p.y)
    self.clod:draw(game.scene, piece.x*16+8, y+1, piece.z*16+11, self.age - piece.born)
  end
end

return Debris
