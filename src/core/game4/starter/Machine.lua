-- Tabletop, turntable and ball models from choose_starter_main_res.
-- Camera and model pivots follow choose_starter_app.c. The projection is
-- shared with touch picking so the controls follow the moving balls.
local Binary = require("src.import.gen5.Binary")
local Nitro = require("src.core.game4.Nitro")
local Joints = require("src.core.game4.title.Joints")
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
  uniform mat4 pose;
  uniform vec3 anchor;
  uniform vec2 tilt;
  uniform bool ball;
  uniform bool highlight;
  uniform bool burst;
  vec2 rotatePair(vec2 p, vec2 cs) {
    return vec2(p.x*cs.x - p.y*cs.y, p.x*cs.y + p.y*cs.x);
  }
  vec4 position(mat4 tp, vec4 vertex) {
    vec3 p = vertex.xyz;
    if (ball) {
      p = highlight ? anchor : (pose*vec4(p,1.0)).xyz;
      p.y -= 13.453;
      p.yz = rotatePair(p.yz, tilt);
      p += vec3(0.0,27.453,32.0);
    }
    p.zx = rotatePair(p.zx, yaw);
    if (highlight) {
      p.x += vertex.x;
      p.yz += rotatePair(vertex.yz, vec2(camera.y,-camera.x));
    }
    if (burst) p = (pose*vec4(vertex.xyz,1.0)).xyz + vec3(0.0,14.0,32.0);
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

local function loadModel(cart, id, fixed)
  local bytes = cart:member(path, id)
  local r = Binary.reader(bytes)
  local set = id == 0 and {textures={}, palettes={}} or Nitro.textures(bytes)
  local parts = {}
  Nitro.model(bytes, set, function(mat, tex, palette, vertices, node)
    if #vertices == 0 then return end
    if fixed or node.billboard then bindPose(r, node, vertices)
    else for _, p in ipairs(vertices) do p[9] = 1 end end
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
    local part = {mesh=mesh, lights=mat.texture == "tt_anime", node=node.index}
    if node.billboard then parts.highlight = part else parts[#parts+1] = part end
  end, {nodes=true, untextured=true})
  if parts.highlight then parts[#parts+1] = parts.highlight end
  return parts
end

local function loadLights(cart)
  local s = Binary.reader(cart:member(path, 7))
  assert(s.sub(0, 4) == "BTA0", "Invalid starter animation")
  local block = s.u32(16)
  local dict = block + 8
  local uv = block + s.u32(dict + s.u16(dict+6) + 4)
  local material = uv + 8 + s.u16(uv+14) + 4
  local u, v = uv + s.u32(material+28), uv + s.u32(material+36)
  local lights = {}
  for i = 0, s.u16(uv+4)-1 do
    lights[i+1] = {s.s16(u+2*i)/4096, s.s16(v+2*i)/4096}
  end
  return lights
end

function Machine.new(cart)
  return setmetatable({tabletop=loadModel(cart, 0, true), turntable=loadModel(cart, 1, true),
    ball=loadModel(cart, 2), burst=loadModel(cart, 3), lights=loadLights(cart),
    rocking=Joints.new(cart:member(path, 6)), opening=Joints.new(cart:member(path, 5)),
    bursting=Joints.new(cart:member(path, 4)), shader=love.graphics.newShader(shader)}, Machine)
end

function Machine.camera(inspect, zoom, dual)
  local pitch = math.rad(49.57 - 18.81*zoom)
  local scale = dual and 1 or inspect and (0.62 - 0.06*zoom) or 0.93
  return {
    x=not dual and inspect and 180 or 128, y=dual and 96 or inspect and 54 or 86,
    focal=scale*96/math.tan(math.rad(24.805 - 2.105*zoom)),
    sin=math.sin(pitch), cos=math.cos(pitch), distance=100-40*zoom, target=14-2*zoom,
  }
end

function Machine.hit(camera, choice, confirm, x, y)
  for i = 1, 3 do
    local a = sector * (i-choice)
    local z = math.cos(a)*32 - camera.target
    local scale = camera.focal / (camera.distance - camera.cos*z - camera.sin*12)
    local dx = (x - camera.x)/scale - math.sin(a)*32
    local dy = (y - camera.y)/scale - (camera.sin*z - camera.cos*12)
    if dx*dx + dy*dy <= (confirm and 6 or 13)^2 then return i end
  end
end

local unit, zero = {1,0}, {0,0}
local function angle(a) return {math.cos(a),math.sin(a)} end

local function times(a, b)
  local m = {}
  for row = 0, 8, 4 do
    for col = 1, 4 do
      m[row+col] = a[row+1]*b[col] + a[row+2]*b[col+4] + a[row+3]*b[col+8] + (col == 4 and a[row+4] or 0)
    end
  end
  return m
end

function Machine:draw(camera, show)
  local g, program = love.graphics, self.shader
  local lights = self.lights[1 + show.lights%#self.lights]
  local function pose(joints, frame, part)
    local m = times(joints:sample(frame, 0), joints:sample(frame, part.node))
    program:send("pose", {{m[1],m[2],m[3],m[4]}, {m[5],m[6],m[7],m[8]}, {m[9],m[10],m[11],m[12]}, {0,0,0,1}})
    return m
  end
  g.push("all")
  g.setColor(1,1,1,1)
  g.setDepthMode("lequal", true)
  g.setShader(program)
  program:send("camera", {camera.sin, camera.cos, camera.distance, camera.target})
  program:send("viewport", {camera.x, camera.y, camera.focal})
  local function draw(parts, yaw, ball, joints, frame)
    program:send("yaw", angle(yaw))
    program:send("tilt", ball == show.choice and angle(show.tilt) or unit)
    program:send("ball", ball ~= nil)
    program:send("burst", parts == self.burst)
    for _, part in ipairs(parts) do
      program:send("lightUV", part.lights and lights or zero)
      program:send("highlight", part == parts.highlight)
      if joints then
        local m = pose(joints, frame, part)
        if part == parts.highlight then program:send("anchor", {m[4], m[8], m[12]}) end
      end
      g.draw(part.mesh)
    end
  end
  draw(self.tabletop, 0)
  draw(self.turntable, show.rotation)
  for i = 1, 3 do
    local open = show.open and i == show.choice
    draw(self.ball, show.rotation + (i-show.choice)*sector, i, open and self.opening or self.rocking,
      open and show.open or i == show.choice and show.rock or 0)
  end
  if show.open then
    g.setDepthMode("lequal", false)
    draw(self.burst, 0, nil, self.bursting, math.min(show.open, self.bursting.frames-1))
  end
  g.pop()
end

return Machine
