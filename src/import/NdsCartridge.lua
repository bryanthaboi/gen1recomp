-- Pcwer's Nintendo DS Cartridge. See assets/models/nds.txt for credits.
-- The mesh is a triangle list of little-endian floats, centred at the
-- origin, one unit tall. Part indices are label, shell, bezel, pins, PCB.
local Cart = {}
local format = {
  { "VertexPosition", "float", 3 }, { "VertexTexCoord", "float", 2 },
  { "SurfaceNormal", "float", 3 }, { "Part", "float", 1 },
}

local source = [[
varying vec4 surface;
#ifdef VERTEX
#if __VERSION__ >= 300
layout(location = 4)
#endif
attribute vec3 SurfaceNormal;
#if __VERSION__ >= 300
layout(location = 5)
#endif
attribute float Part;
uniform vec4 turn;
uniform vec3 shell;

vec3 rotateCart(vec3 p) {
  vec2 xz = vec2(p.x*turn.x + p.z*turn.y, p.z*turn.x - p.x*turn.y);
  return vec3(xz.x, p.y*turn.z - xz.y*turn.w, p.y*turn.w + xz.y*turn.z);
}

vec4 position(mat4 transform_projection, vec4 vertex) {
  vec3 p = rotateCart(vertex.xyz);
  vec3 n = rotateCart(SurfaceNormal);
  float light = max(0., dot(n, vec3(-.41, -.50, .76)));
  vec3 base = Part < 1.5 ? shell : Part < 2.5 ? shell * .61
            : Part < 3.5 ? vec3(1., .78, .35) : vec3(.08, .27, .16);
  surface = vec4(base * (.55 + .56 * light), Part);
  float q = 1. - .31 * p.z;
  vec4 clip = transform_projection * vec4(320. * p.xy, 0., q);
  clip.z = -p.z;
  return clip;
}
#endif

#ifdef PIXEL
uniform bool outline;
uniform vec3 plate;
vec4 effect(vec4 color, Image label, vec2 uv, vec2 screen) {
  if (outline) return color;
  if (surface.a < .5) return Texel(label, uv) * vec4(plate, 1.);
  return vec4(surface.rgb, 1.);
}
#endif
]]

local function blankLabel(cart, color)
  if not cart.blank then
    local pixel = love.image.newImageData(1, 1)
    pixel:setPixel(0, 0, 1, 1, 1, 1)
    cart.blank = { image = love.graphics.newImage(pixel) }
  end
  cart.shader:send("plate", { color[1] / 425, color[2] / 425, color[3] / 425 })
  return cart.blank
end

local function setup()
  local g = love.graphics
  local data = love.filesystem.newFileData("assets/models/nds.mesh")
  local mesh = g.newMesh(format, data, "triangles", "static")
  local canvas = g.newCanvas(512, 512, { dpiscale = 1 })
  canvas:setFilter("linear", "linear")
  return { mesh = mesh, shader = g.newShader(source), canvas = canvas }
end

-- Isolate depth writes from the launcher's scissored 2D layers. A single
-- render target is shared between the two games, even during tab changes.
function Cart.draw(imp, skin, label, size, yaw, pitch, focused, ink)
  local g = love.graphics
  if imp._ndsCart == nil and g.newMesh and g.setDepthMode then
    local ok, cart = pcall(setup)
    imp._ndsCart = ok and cart or false
    if not ok then require("src.core.Logger").error("DS cartridge: %s", tostring(cart)) end
  end
  local cart = imp._ndsCart
  local c = skin.color
  if not cart then
    g.setColor(c[1] / 255, c[2] / 255, c[3] / 255)
    g.rectangle("fill", -size * .47, -size * .5, size * .94, size)
    if label then
      g.setColor(1, 1, 1)
      g.draw(label.image, -size * .4, -size * .42, 0, size * .8 / label.width, size * .84 / label.height)
    end
    return
  end
  local mesh, shader = cart.mesh, cart.shader
  shader:send("plate", { 1, 1, 1 })
  label = label or blankLabel(cart, c)
  mesh:setTexture(label.image)
  shader:send("turn", { math.cos(yaw), math.sin(yaw), math.cos(pitch), math.sin(pitch) })
  shader:send("shell", { c[1] / 255, c[2] / 255, c[3] / 255 })
  local previous = g.getCanvas()
  g.push("all")
  g.origin()
  g.setScissor()
  g.setCanvas({cart.canvas, depth = true})
  g.clear(0, 0, 0, 0, 0, 1)
  g.setShader(shader)
  g.setMeshCullMode("none")
  g.translate(256, 256)
  if focused then
    shader:send("outline", true)
    g.setDepthMode()
    g.setColor(ink[1] / 255, ink[2] / 255, ink[3] / 255)
    for i = 0, 7 do
      local angle = math.pi * i / 4
      g.draw(mesh, 4 * math.cos(angle), 4 * math.sin(angle))
    end
  end
  shader:send("outline", false)
  g.setDepthMode("lequal", true)
  g.setColor(1, 1, 1)
  g.draw(mesh)
  -- Restore the target before pop so the scroll clip uses its coordinates.
  g.setCanvas(previous)
  g.pop()
  g.setColor(1, 1, 1)
  g.setBlendMode("alpha", "premultiplied")
  g.draw(cart.canvas, 0, 0, 0, size / 320, size / 320, 256, 256)
end

return Cart
