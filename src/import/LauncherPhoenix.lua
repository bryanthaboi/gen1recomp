local LauncherPhoenix = {}
LauncherPhoenix.__index = LauncherPhoenix

local SHEET, FRAMES = "assets/launcher/ember/phoenix.png", "assets/launcher/ember/phoenix.cfg"

local SHADER = [[
extern float shade;

vec4 effect(vec4 color, Image image, vec2 uv, vec2 screen) {
  vec4 p = Texel(image, uv);
  float light = dot(p.rgb, vec3(0.40, 0.45, 0.15)) / max(p.a, 0.001);
  vec3 dark = mix(vec3(0.018, 0.004, 0.012), vec3(0.130, 0.022, 0.034), smoothstep(0.62, 0.66, light));
  return vec4(mix(p.rgb, dark * p.a, shade), p.a) * color.a;
}
]]

function LauncherPhoenix.new()
  if not (love.filesystem.getInfo(SHEET) and love.filesystem.getInfo(FRAMES)) then return nil end
  local self = setmetatable({}, LauncherPhoenix)
  local ok, err = pcall(function()
    local g = love.graphics
    local text = assert(love.filesystem.read(FRAMES))
    local unit, side, count = text:match("^unit (%S+) side (%S+) frames (%d+)")
    self.unit, self.sideUnit, self.count = tonumber(unit), tonumber(side), tonumber(count)
    self.image = g.newImage(SHEET, { linear = false })
    self.image:setFilter("linear", "linear")
    local iw, ih = self.image:getDimensions()
    self.layers = { wing = {}, body = {}, tail = {}, side = {} }
    for name, i, x, y, w, h, ox, oy, front in text:gmatch("(%a+) (%d+) (%d+) (%d+) (%d+) (%d+) (%S+) (%S+) ([01])\n") do
      self.layers[name][tonumber(i) + 1] = { quad = g.newQuad(x, y, w, h, iw, ih),
        x = tonumber(ox), y = tonumber(oy), front = front == "1" }
    end
    self.batch = g.newSpriteBatch(self.image, 4, "stream")
    self.shader = g.newShader(SHADER)
  end)
  if not ok then
    self:release()
    print("[launcher phoenix] unavailable: " .. tostring(err))
    return nil
  end
  return self
end

function LauncherPhoenix:draw(x, y, size, opts)
  local g, batch, layers = love.graphics, self.batch, self.layers
  local beat = (opts.beat or 0) % 1
  batch:clear()
  local unit = self.unit
  if opts.side then
    unit = self.sideUnit
    local f = layers.side[math.floor(beat * #layers.side) + 1]
    batch:add(f.quad, f.x, f.y)
  else
    local i = math.floor(beat * self.count) + 1
    local wing, body, tail = layers.wing[i], layers.body[i], layers.tail[i]
    batch:add(tail.quad, tail.x, tail.y)
    if wing.front then batch:add(body.quad, body.x, body.y) end
    batch:add(wing.quad, wing.x, wing.y)
    batch:add(wing.quad, -wing.x, wing.y, 0, -1, 1)
    if not wing.front then batch:add(body.quad, body.x, body.y) end
  end
  g.push("all")
  g.setShader(self.shader)
  self.shader:send("shade", opts.shade or 0)
  g.setBlendMode("alpha", "premultiplied")
  g.setColor(1, 1, 1, opts.alpha or 1)
  g.draw(batch, x, y, opts.lean or 0, size / unit, size / unit)
  g.pop()
end

function LauncherPhoenix:release()
  for _, key in ipairs({ "batch", "image", "shader" }) do
    if self[key] then self[key]:release(); self[key] = nil end
  end
end

return LauncherPhoenix
