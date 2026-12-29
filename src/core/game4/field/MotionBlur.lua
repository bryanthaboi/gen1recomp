-- field_motion_blur.c: the DS captures the picture together with the capture
-- before it, five bits a color, and shows that. The parts make more than a
-- whole, so whatever holds still gets brighter.
local blur = [[
  uniform Image before;
  uniform vec2 parts;
  vec4 effect(vec4 color, Image picture, vec2 uv, vec2 screen) {
    vec3 a = floor(Texel(picture, uv).rgb * 31.0 + 0.5);
    vec3 b = floor(Texel(before, uv).rgb * 31.0 + 0.5);
    return vec4(min(vec3(31.0), floor((a * parts.x + b * parts.y + 8.0) / 16.0)) / 31.0, 1.0);
  }
]]

local MotionBlur = {}
MotionBlur.__index = MotionBlur

function MotionBlur.new(parts)
  local g = love.graphics
  local function canvas()
    local image = g.newCanvas(512,384,{dpiscale=1})
    image:setFilter("nearest","nearest")
    return image
  end
  return setmetatable({parts=parts, shader=g.newShader(blur), current=canvas(), before=canvas()}, MotionBlur)
end

-- Keep the capture on the GPU and mix each field tick only once.
function MotionBlur:capture(live, tick)
  if self.tick == tick then return end
  local g = love.graphics
  g.push("all")
  g.reset()
  self.before, self.current = self.current, self.before
  g.setCanvas(self.current)
  g.setBlendMode("replace","premultiplied")
  g.setShader(self.shader)
  self.shader:send("before",self.before)
  self.shader:send("parts",self.tick and self.parts or {16,0})
  g.draw(live)
  g.pop()
  self.tick = tick
end

function MotionBlur:release()
  self.shader:release()
  self.before:release()
  self.current:release()
end

return MotionBlur
