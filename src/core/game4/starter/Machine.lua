-- Tabletop, turntable and ball models from choose_starter_main_res.
-- Camera and model pivots follow choose_starter_app.c. The projection is
-- shared with touch picking so the controls follow the moving balls.
local Binary = require("src.import.gen5.Binary")
local Nitro = require("src.core.game4.Nitro")
local Machine = {}
Machine.__index = Machine
local path = "a/0/8/2"
local sector = 2 * math.pi / 3
local format = {
  {"VertexPosition", "float", 3}, {"VertexTexCoord", "float", 2},
  {"VertexColor", "byte", 4},
}
local shader = [[
  #ifdef VERTEX
  uniform vec4 camera; // sin pitch, cos pitch, distance, target Z
  uniform vec3 viewport; // center and focal length in DS pixels
  uniform vec2 yaw;
  uniform vec2 rock;
  uniform vec2 tilt;
  uniform bool ball;
  uniform bool highlight;
  vec2 rotatePair(vec2 p, vec2 cs) {
    return vec2(p.x*cs.x - p.y*cs.y, p.x*cs.y + p.y*cs.x);
  }
  vec4 position(mat4 tp, vec4 vertex) {
    vec3 p = vertex.xyz;
    if (ball) {
      if (highlight) p = vec3(0.0,13.453,0.0);
      p.xy = rotatePair(p.xy, rock);
      p.y -= 13.453;
      p.yz = rotatePair(p.yz, tilt);
      p += vec3(0.0,27.453,32.0);
    }
    p.zx = rotatePair(p.zx, yaw);
    if (highlight) {
      p.x += vertex.x;
      p.yz += rotatePair(vertex.yz, vec2(camera.y,-camera.x));
    }
    p.y -= 15.0;
    p.z -= camera.w;
    float d = camera.z - p.z*camera.y - p.y*camera.x;
    vec2 screen = vec2(p.x, p.z*camera.x - p.y*camera.y);
    vec4 clip = tp * vec4(viewport.xy*d + screen*viewport.z, 0.0, d);
    clip.z = d - 8.0;
    return clip;
  }
  #endif
  #ifdef PIXEL
  uniform vec2 lightUV;
  vec4 effect(vec4 color, Image tex, vec2 uv, vec2 px) {
    vec4 pixel = Texel(tex, uv + lightUV)*color;
    if (pixel.a < 0.04) discard;
    return pixel;
  }
  #endif
]]

local function wrap(bits)
  if bits % 2 == 0 then return "clamp" end
  return bits % 8 >= 4 and "mirroredrepeat" or "repeat"
end

-- Closed pose. The two shell hinges have opposite rest rotations. The
-- specular highlight is a camera-facing dome with its own local scale.
local function bindPose(r, node, vertices)
  local flags, at = r.u16(node.offset), node.offset + 4
  local x, y, z, scale = 0, 0, 0, 1
  if flags % 2 == 0 then
    x, y, z = r.s32(at)/4096, r.s32(at+4)/4096, r.s32(at+8)/4096
    at = at + 12
  end
  if flags % 4 < 2 then at = at + (flags % 16 >= 8 and 4 or 16) end
  if flags % 8 < 4 then scale = r.s32(at)/4096 end
  if node.billboard then x, y, z = 0, 0, 0 end
  for i, p in ipairs(vertices) do
    vertices[i] = {p[1]*scale+x, p[2]*scale+y, p[3]*scale+z, p[4], p[5], p[6], p[7], p[8], 1}
  end
end

local function loadModel(cart, id)
  local bytes = cart:member(path, id)
  local r = Binary.reader(bytes)
  local set = id == 0 and {textures={}, palettes={}} or Nitro.textures(bytes)
  local parts = {}
  Nitro.model(bytes, set, function(mat, tex, palette, vertices, node)
    if #vertices == 0 then return end
    bindPose(r, node, vertices)
    local mesh = love.graphics.newMesh(format, vertices, "triangles", "static")
    if tex then
      local image = set.images[mat.texture]
      if not image then
        local data = love.image.newImageData(tex.width, tex.height, "rgba8", Nitro.pixels(set, tex, palette))
        image = love.graphics.newImage(data)
        data:release()
        image:setFilter("nearest", "nearest")
        image:setWrap(wrap(mat.wrap), wrap(math.floor(mat.wrap/2)))
        set.images[mat.texture] = image
      end
      mesh:setTexture(image)
    end
    local part = {mesh=mesh, lights=mat.texture == "tt_anime"}
    if node.billboard then parts.highlight = part else parts[#parts+1] = part end
  end, {nodes=true, untextured=true})
  if parts.highlight then parts[#parts+1] = parts.highlight end
  return parts
end

-- These two animations have one varying track each. The root joint's
-- rotation samples index six-byte pivot records. The turntable's texture
-- matrix stores separate arrays of signed 4.12 UV translations.
local function animation(cart, id, signature)
  local r = Binary.reader(cart:member(path, id))
  assert(r.sub(0, 4) == signature, "Invalid starter animation")
  local block = r.u32(16)
  local dict = block + 8
  local anim = block + r.u32(dict + r.u16(dict+6) + 4)
  return r, anim, r.u16(anim+4)
end

local function loadMotion(cart)
  local r, joint, frames = animation(cart, 6, "BCA0")
  local pivots = joint + r.u32(joint+12)
  local root = joint + r.u16(joint+20)
  local indices = joint + r.u32(root+8)
  local rocks, lights = {}, {}
  for i = 0, frames-1 do
    local p = pivots + 6*(r.u16(indices+2*i)%32768)
    rocks[i+1] = {r.s16(p+2)/4096, r.s16(p+4)/4096}
  end
  local s, uv, count = animation(cart, 7, "BTA0")
  local material = uv + 8 + s.u16(uv+14) + 4
  local u, v = uv + s.u32(material+28), uv + s.u32(material+36)
  for i = 0, count-1 do
    lights[i+1] = {s.s16(u+2*i)/4096, s.s16(v+2*i)/4096}
  end
  return rocks, lights
end

function Machine.new(cart)
  local rocks, lights = loadMotion(cart)
  return setmetatable({tabletop=loadModel(cart, 0), turntable=loadModel(cart, 1),
    ball=loadModel(cart, 2), rocks=rocks, lights=lights, shader=love.graphics.newShader(shader)}, Machine)
end

function Machine.camera(inspect, zoom, dual)
  local pitch = math.rad(49.57 - 18.81*zoom)
  local scale = dual and 1 or inspect and (0.62 - 0.06*zoom) or 0.93
  return {
    x=not dual and inspect and 180 or 128, y=dual and 96 or inspect and 54 or 86,
    focal=scale*96/math.tan(math.rad(24.805 - 2.105*zoom)),
    sin=math.sin(pitch), cos=math.cos(pitch), distance=100-40*zoom, target=14-2*zoom,
    tilt=math.rad(-30.76*zoom),
  }
end

function Machine.hit(camera, choice, confirm, x, y)
  for i = 1, 3 do
    local a = sector * (choice-i)
    local z = math.cos(a)*32 - camera.target
    local scale = camera.focal / (camera.distance - camera.cos*z - camera.sin*12)
    local dx = (x - camera.x)/scale - math.sin(a)*32
    local dy = (y - camera.y)/scale - (camera.sin*z - camera.cos*12)
    if dx*dx + dy*dy <= (confirm and 6 or 13)^2 then return i end
  end
end

local unit, zero = {1,0}, {0,0}
local function angle(a) return {math.cos(a),math.sin(a)} end

function Machine:draw(camera, choice, rotation, time, age, confirmed)
  local g, program = love.graphics, self.shader
  local frame = math.floor(age*60)
  local rock = age <= 0 and unit or self.rocks[1 + (confirmed and 80 + frame%(#self.rocks-80) or frame%#self.rocks)]
  local lights = self.lights[1 + math.floor(time*60)%#self.lights]
  g.push("all")
  g.setColor(1,1,1,1)
  g.setDepthMode("lequal", true)
  g.setShader(program)
  program:send("camera", {camera.sin, camera.cos, camera.distance, camera.target})
  program:send("viewport", {camera.x, camera.y, camera.focal})
  local function draw(parts, yaw, selected)
    program:send("yaw", angle(yaw))
    program:send("rock", selected and rock or unit)
    program:send("tilt", selected and angle(camera.tilt) or unit)
    program:send("ball", parts == self.ball)
    for _, part in ipairs(parts) do
      program:send("lightUV", part.lights and lights or zero)
      program:send("highlight", part == parts.highlight)
      g.draw(part.mesh)
    end
  end
  draw(self.tabletop, 0)
  draw(self.turntable, rotation)
  for i = 1, 3 do draw(self.ball, rotation + (choice-i)*sector, i == choice) end
  g.pop()
end

return Machine
