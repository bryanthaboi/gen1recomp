-- The partner turns white and back (Task_FollowMonFlash), for Teleport and for
-- command 728. The same picture in white lies over the one that the scene has
-- drawn, but not over the player in front of it.
local Maps = require("src.core.game4.Maps")
local Glow = {}
local white
local shader = [[
extern Image hero;
extern vec2 grow, shift;
extern float front;
vec4 effect(vec4 c, Image i, vec2 t, vec2 s) {
  vec2 h = t * grow + shift;
  float inside = step(0.0, h.x) * step(h.x, 1.0) * step(0.0, h.y) * step(h.y, 1.0);
  return vec4(c.rgb, c.a * Texel(i, t).a * (1.0 - front * inside * step(0.5, Texel(hero, h).a)));
}]]

-- How white it is after so many updates. The first one only loads. From the
-- second on every period + 1 take it step sixteenths further, up to white and
-- then back again.
function Glow.at(age, step, period)
  local up, n = math.ceil(16 / step), math.floor((age + period - 1) / (period + 1))
  return n <= up and math.min(1, n * step / 16) or math.max(0, 1 - (n - up) * step / 16)
end

function Glow.length(step, period) return (2 * math.ceil(16 / step) - 1) * (period + 1) + 3 end

-- The picture of someone on the field, its left upper corner and its size.
local function place(game, a)
  local scene, map = game.scene, game.player.map
  local pose = a and scene.actors:image(a.sprite, a.dir, 0)
  if not pose then return end
  local x, y, size = scene:project(a.x*16+8, game.world:height(map, a.x, a.z, game.player.y), a.z*16+14.5)
  if not x then return end
  local camera = Maps.cameras[game.world:camera(map)]
  size = size / (camera.fov and 96*camera.inv/math.tan(camera.fov*math.pi/32768) or 1) / 2
  local w, h = pose.width * size, pose.height * size
  return pose.image, x/2 - w/2, y/2 - h, w, h, size
end

-- One of the pictures of a show.
function Glow.new(step, period)
  local light = {age=0}
  function light:draw(show)
    local g, cast = love.graphics, show.game:cast()
    local image, x, y, w, h, size = place(show.game, cast[2])
    local hero, hx, hy, hw, hh = place(show.game, cast[1])
    if not image or not hero then return end
    white = white or g.newShader(shader)
    white:send("hero", hero)
    white:send("grow", {w/hw, h/hh})
    white:send("shift", {(x-hx)/hw, (y-hy)/hh})
    white:send("front", cast[1].z > cast[2].z and 1 or 0)
    g.setShader(white)
    g.setColor(1, 1, 1, Glow.at(self.age, step, period))
    g.draw(image, x, y, 0, size, size)
    g.setShader()
  end
  return light
end

function Glow.play(show, step, period)
  show.pictures = {Glow.new(step, period)}
  show:wait(Glow.length(step, period))
  show.pictures = {}
end

return Glow
