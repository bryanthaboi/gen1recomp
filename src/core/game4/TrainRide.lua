-- The Magnet Train film: the train leaves the station, passes by night or by
-- day and arrives. It plays by itself in the place of the field, and the lower
-- screen stays dark. Reference: pokeheartgold's magnet_train_cutscene.c.
local Movement = require("src.core.game4.field.Movement")
local Nitro = require("src.core.game4.Nitro")
local Props = require("src.core.game4.Props")
local Shading = require("src.core.game4.field.Shading")
local TrainRide = {}
TrainRide.__index = TrainRide

local archive = "a/2/3/3"
-- Way 0 goes to Saffron City and way 1 to Goldenrod City. The first model of
-- each shot, by day and by night, for a boy and a girl. Its joints and its
-- pictures follow it in the archive.
local models = {
  [0]={{{0,12,24}, {3,15,24}}, {{6,18,27}, {9,21,27}}},
  {{{30,42,54}, {33,45,54}}, {{36,48,57}, {39,51,57}}},
}
local sounds = {[0]={1749,1779,1777}, {1750,1778,1776}}
local song = 1095
-- The angles are out of 65536 and fov is half the angle. The camera looks at
-- x, y, z. Only the first shot is seen from another side on the way back.
local cameras = {
  {distance=0x1B8152, pitch=0xFAA2, yaw=0xCAE0, fov=0x8C1, far=1700, x=0x65CA8, y=0x3C3AA, z=-0x80AA2},
  {distance=0x29AEC1, pitch=0xDC22, yaw=0, fov=0x5C1, far=900, x=0x18000, y=0x39F71, z=-0x51BCB},
  {distance=0x299EC1, pitch=0xE002, yaw=0, fov=0x6C1, far=900, x=0, y=0x13885, z=-0x1C7CD},
}
local back = {distance=0x1B8152, pitch=0xFAA2, yaw=0x33E0, fov=0x8C1, far=1700, x=-0x5AA89, y=0x3C3AA, z=-0x78FF3}
local near = 150
local steps = 6 -- of every fade
local last = 205 -- the third shot is cut off here

local shader = [[
  #ifdef VERTEX
  uniform vec3 eye;
  uniform vec3 rightAxis;
  uniform vec3 upAxis;
  uniform vec3 backAxis;
  uniform float nearClip;
  uniform float farClip;
  vec4 position(mat4 transform_projection, vec4 p) {
    vec3 n = SurfaceNormal;
    illumination = lightMask > 0.0 && dot(n,n) > 0.0 ? shade(n,backAxis) : vec3(32.0);
    vec3 w = p.xyz - eye;
    float q = -dot(w, backAxis);
    vec4 clip = transform_projection * vec4(dot(w,rightAxis), -dot(w,upAxis), 0.0, q);
    clip.z = ((farClip + nearClip) * q - 2.0 * farClip * nearClip) / (farClip - nearClip);
    return clip;
  }
  #endif
]]

-- Camera_CalcLookAtPosFromTargetAndAngle, and the axes of the picture.
local function lens(c)
  local turn, distance = math.pi/32768, c.distance/4096
  local sx, cx, sy, cy = math.sin(c.pitch*turn), math.cos(c.pitch*turn), math.sin(c.yaw*turn), math.cos(c.yaw*turn)
  return {back={sy*cx,-sx,cy*cx}, right={cy,0,-sy}, up={sy*sx,cx,cy*sx}, far=c.far,
    scale=96/math.tan(c.fov*turn),
    eye={c.x/4096+distance*sy*cx, c.y/4096-distance*sx, c.z/4096+distance*cy*cx}}
end

-- way is the one of the script. done runs behind a black screen.
function TrainRide.start(game, way, done)
  local hour = os.date("*t").hour
  local night = Props.phase(hour) >= 3 and 2 or 1
  local ids = models[way][night][game.player.sprite == 97 and 2 or 1]
  local self = setmetatable({game=game, way=way, done=done, ids=ids, shots={}, shot=1, frame=0, time=0,
    fade={n=0}}, TrainRide)
  for i, id in ipairs(ids) do
    local bytes = game.cart:member(archive, id)
    self.shots[i] = {motion=Props.new(game.cart, Nitro.textures(bytes), bytes, archive)}
    self.shots[i].frames = self.shots[i].motion:clip(id+1).frames
  end
  if love and love.graphics then self:load() end
  game.pc = self
  return self
end

local wraps = {[0]="clamp","repeat","clamp","mirroredrepeat"}
local format = {{"VertexPosition","float",3},{"VertexTexCoord","float",2},{"VertexColor","byte",4},
  {"SurfaceNormal","float",3}}

local function picture(set, mat, texture, palette)
  local key = texture.."/"..palette.."/"..mat.wrap
  if not set.images[key] then
    local g, tex = love.graphics, set.textures[texture]
    local data = love.image.newImageData(tex.width, tex.height, "rgba8", Nitro.pixels(set,tex,set.palettes[palette]))
    local image = g.newImage(data)
    data:release()
    image:setFilter("nearest","nearest")
    local s, t = mat.wrap%2, math.floor(mat.wrap/2)%2
    image:setWrap(wraps[s+s*2*(math.floor(mat.wrap/4)%2)], wraps[t+t*2*(math.floor(mat.wrap/8)%2)])
    set.images[key] = image
  end
  return set.images[key]
end

local function five(rgb)
  return {math.floor(rgb[1]*31+0.5), math.floor(rgb[2]*31+0.5), math.floor(rgb[3]*31+0.5)}
end

function TrainRide:load()
  local g = love.graphics
  for i, shot in ipairs(self.shots) do
    local camera = i == 1 and self.way == 1 and back or cameras[i]
    local motion, view = shot.motion, lens(camera)
    motion.set.images = motion.set.images or {}
    local pose = motion:pose()
    -- The player is flat and turns to the camera.
    local r, u, b = view.right, view.up, view.back
    pose.facing, pose.size = {r[1],u[1],b[1], r[2],u[2],b[2], r[3],u[3],b[3]}, 1
    for _, v in ipairs(pose.points) do
      if not v[10] then v.output[10],v.output[11],v.output[12] = 0,0,0 end
    end
    shot.view, shot.parts = view, {}
    for n, mat in ipairs(pose:skin()) do
      mat.name = mat.material
      mat.diffuse, mat.ambient, mat.specular, mat.emission =
        five(mat.diffuse), five(mat.ambient), five(mat.specular), five(mat.emission)
      local mesh = g.newMesh(format, mat.vertices, "triangles", "dynamic")
      local tex = motion.set.textures[mat.texture]
      local clear = tex and (tex.format == 1 or tex.format == 6)
      if tex then mesh:setTexture(picture(motion.set,mat,mat.texture,mat.palette)) end
      -- Only a polygon's own border gets an outline, not the shape in its picture.
      if clear or pose.nodes[mat.node].billboard then mat.polygonId = nil end
      shot.parts[n] = {mesh=mesh, material=mat, alpha=mat.alpha, clear=clear}
    end
  end
  self.light = self.game.scene.lighting:at(1)
  self.shader, self.targets, self.edges, self.foggy = Shading.new(g, shader)
end

local function finish(self)
  self.game.pc = nil
  for _, shot in ipairs(self.shots) do
    for _, part in ipairs(shot.parts or {}) do part.mesh:release() end
    if shot.parts then for _, image in pairs(shot.motion.set.images) do image:release() end end
  end
  if self.edges then
    self.edges:release()
    for _, canvas in ipairs(self.foggy) do canvas:release() end
  end
  if self.shader then self.shader:release() end
  if self.done then self.done() end
end

-- One tick. A fade takes one more than it has steps to be over.
function TrainRide:advance()
  local shot, fade = self.shots[self.shot], self.fade
  if fade.out and fade.n > steps then
    if self.shot == 3 then return finish(self) end
    self.shot, self.frame, self.fade = self.shot+1, 0, {n=1}
    return
  end
  if not fade.out and self.frame+1 == (self.shot == 3 and last or shot.frames) then
    fade = {n=0, out=true, wipe=self.shot < 3}
    self.fade = fade
  end
  if self.frame == 0 then
    self.game:effect(sounds[self.way][self.shot])
    if self.shot == 3 then self.game.audio:play(song) end
  end
  self.frame = math.min(self.frame+1, shot.frames-1)
  fade.n = fade.n+1
end

function TrainRide:update(dt)
  self.time = self.time+dt*Movement.rate
  while self.time >= 1-1e-6 and self.game.pc == self do
    self.time = self.time-1
    self:advance()
  end
end

-- Nothing can be pressed.
function TrainRide:action() end
function TrainRide:pointer() end

-- Two shutters close over the first two shots. The rest goes dark.
local function cover(g, fade)
  local n = math.min(steps, fade.n)
  if fade.wipe then
    g.setColor(0,0,0)
    g.rectangle("fill",0,0,256,16*n)
    g.rectangle("fill",0,192-16*n,256,16*n)
  else
    g.setColor(0,0,0,fade.out and n/steps or 1-n/steps)
    g.rectangle("fill",0,0,256,192)
  end
  g.setColor(1,1,1)
end

local function paint(self, g, shot)
  local view, program = shot.view, self.shader
  local id = self.ids[self.shot]
  local function image(mat, texture, palette) return picture(shot.motion.set, mat, texture, palette) end
  shot.motion:apply(shot.parts, id+1, self.frame, image)
  shot.motion:apply(shot.parts, id+2, self.frame, image)
  g.push("all")
  g.origin()
  if self.targets then
    g.setCanvas(self.targets)
    g.clear(0,0,0,0,0,1)
  end
  g.translate(256,192)
  g.scale(2*view.scale)
  g.setDepthMode("lequal",true)
  g.setShader(program)
  program:send("eye",view.eye)
  program:send("rightAxis",view.right)
  program:send("upAxis",view.up)
  program:send("backAxis",view.back)
  program:send("nearClip",near)
  program:send("farClip",view.far)
  -- The landscape takes the colors of the light table, the stations have
  -- their own.
  local bind = Shading.bind(program, self.light, self.shot == 3 and 1 or 0, self.edges)
  local function draw(part, blended, split)
    bind(part.material, blended, split)
    local faces = part.material.faces
    g.setMeshCullMode(faces == 2 and "back" or faces == 1 and "front" or "none")
    g.setColor(1,1,1,part.alpha)
    g.draw(part.mesh)
  end
  for _, part in ipairs(shot.parts) do
    if part.alpha == 1 then draw(part, false, part.clear) end
  end
  -- GX_SORTMODE_MANUAL: what shines through is drawn in the model's order.
  g.setDepthMode("lequal",false)
  for _, part in ipairs(shot.parts) do
    if part.alpha > 0 and (part.alpha < 1 or part.clear) then draw(part, true, part.alpha == 1) end
  end
  g.pop()
  if self.edges then
    g.push("all")
    g.origin()
    Shading.finish(g, self.edges, self.targets[1], 0)
    g.pop()
  end
end

function TrainRide:draw()
  local g, game = love.graphics, self.game
  if game.dualScreen then game:screen(1) end
  paint(self, g, self.shots[self.shot])
  cover(g, self.fade)
end

return TrainRide
