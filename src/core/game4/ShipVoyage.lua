-- The S.S. Aqua leaves port. The field goes dark, the ship sails out in a
-- short film on the upper screen, and the player is somewhere else.
-- Reference: pokeheartgold's ship_voyage.c and ship_departure_cutscene.c.
local Lighting = require("src.core.game4.field.Lighting")
local Movement = require("src.core.game4.field.Movement")
local Nitro = require("src.core.game4.Nitro")
local Props = require("src.core.game4.Props")
local Shading = require("src.core.game4.field.Shading")
local Show = require("src.core.game4.field.Show")
local Voyage = {}

local archive = "a/2/3/8"
-- The model by port (0 Olivine, 1 Vermilion), by day and at night. Its four
-- clips come after it.
local models = {[0]={0,5}, {10,15}}
local clips, horn, hornAt, fadeTicks = 4, 2140, 30, 6
-- Angles out of 65536; fov is half the angle. The camera looks at x, y, z.
local camera = {distance=0x1B7152/4096, pitch=0xE162, yaw=0x1360, fov=0xB81, near=150, far=1700,
  x=0x10F279/4096, y=0, z=0x274F/4096}

-- Morning and day count as day here, the evening as night.
function Voyage.model(port, hour)
  return assert(models[port], "Unknown port")[Props.phase(hour) <= 2 and 1 or 2]
end

-- The harbour's wall in Olivine sets neither a color nor a normal. The DS then
-- starts from the diffuse color.
local wall = "lambert34"

local shader = [[
  #ifdef VERTEX
  uniform bool dyed;
  uniform vec3 eye;
  uniform vec3 rightAxis;
  uniform vec3 upAxis;
  uniform vec3 backAxis;
  uniform float nearClip;
  uniform float farClip;
  vec4 position(mat4 transform_projection, vec4 p) {
    // The windows have a color of their own, white, and no light on them.
    vec3 n = SurfaceNormal;
    illumination = dyed ? material[0] : dot(n,n) > 0.0 ? shade(n,backAxis) : vec3(32.0);
    vec3 w = p.xyz - eye;
    float q = -dot(w, backAxis);
    vec4 clip = transform_projection * vec4(dot(w,rightAxis), -dot(w,upAxis), 0.0, q);
    clip.z = ((farClip + nearClip) * q - 2.0 * farClip * nearClip) / (farClip - nearClip);
    return clip;
  }
  #endif
]]
local meshFormat = {
  {"VertexPosition", "float", 3}, {"VertexTexCoord", "float", 2},
  {"VertexColor", "byte", 4}, {"SurfaceNormal", "float", 3},
}

-- Camera_CalcLookAtPosFromTargetAndAngle, and the axes of the picture.
local function lens(c)
  local turn = math.pi/32768
  local sx, cx, sy, cy = math.sin(c.pitch*turn), math.cos(c.pitch*turn), math.sin(c.yaw*turn), math.cos(c.yaw*turn)
  local back = {sy*cx, -sx, cy*cx}
  local flat = math.sqrt(back[1]^2+back[3]^2)
  local right = {back[3]/flat, 0, -back[1]/flat}
  return {back=back, right=right, near=c.near, far=c.far, scale=96/math.tan(c.fov*turn),
    up={back[2]*right[3], back[3]*right[1]-back[1]*right[3], -back[2]*right[1]},
    eye={c.x+c.distance*back[1], c.y+c.distance*back[2], c.z+c.distance*back[3]}}
end
Voyage.view = lens(camera)

local function wrap(bits)
  if bits%2 == 0 then return "clamp" end
  return math.floor(bits/4)%2 == 1 and "mirroredrepeat" or "repeat"
end
local function picture(set, mat, name, palette)
  local key = name.."/"..palette
  if not set.images[key] then
    local tex = set.textures[name]
    local data = love.image.newImageData(tex.width, tex.height, "rgba8", Nitro.pixels(set, tex, set.palettes[palette]))
    local image = love.graphics.newImage(data)
    data:release()
    image:setFilter("nearest","nearest")
    set.images[key] = image
  end
  set.images[key]:setWrap(wrap(mat.wrap), wrap(math.floor(mat.wrap/2)))
  return set.images[key]
end

-- Meshes that clips can move. Those that let something shine through draw
-- their triangles last to first, see Film:layer.
local function load(cart, id)
  local bytes = cart:member(archive, id)
  local set, parts = Nitro.textures(bytes), {}
  Nitro.model(bytes, set, function(mat, tex, _, vertices)
    for _, v in ipairs(vertices) do
      if not v[10] then v[10],v[11],v[12] = 0,0,0 end
    end
    local part = {material=mat, alpha=mat.alpha, blended=tex.format == 1 or tex.format == 6,
      mesh=love.graphics.newMesh(meshFormat, vertices, "triangles", "dynamic")}
    part.mesh:setTexture(picture(set, mat, mat.texture, mat.palette))
    if part.blended or part.alpha < 1 then
      local order = {}
      for i = #vertices-2, 1, -3 do
        order[#order+1], order[#order+2], order[#order+3] = i, i+1, i+2
      end
      part.mesh:setVertexMap(order)
    end
    parts[#parts+1] = part
  end, {normals=true, material=function(mat, name, p, r)
    Shading.material(mat, name, p, r)
    mat.name = name
  end})
  parts.motion = Props.new(cart, set, bytes, archive)
  return parts
end

local Film = {}
Film.__index = Film

function Voyage.film(game, port, light)
  local id = Voyage.model(port, os.date("*t").hour)
  -- film tells the route player that this screen runs by itself.
  local self = setmetatable({game=game, film=true, id=id, light=light, time=0, tick=0, fade={n=0}, clips={}}, Film)
  for i = 1, clips do self.clips[i] = id+i end
  self.length = Props.load(game.cart, id+1, archive).frames
  if love and love.graphics then self:open() end
  return self
end

function Film:open()
  local g = love.graphics
  self.parts = load(self.game.cart, self.id)
  self.shader, self.targets, self.edges, self.fogged = Shading.new(g, shader)
  if not self.targets then return end
  -- What shines through needs the depth of the picture again.
  self.depth = g.newCanvas(512,384,{dpiscale=1,readable=false,
    format=g.getCanvasFormats(false).depth24 and "depth24" or "depth16"})
  self.targets.depth, self.targets.depthstencil = nil, self.depth
  self.layer = g.newCanvas(512,384,{dpiscale=1})
  self.layer:setFilter("nearest","nearest")
end

function Film:close()
  if self.game.pc == self then self.game.pc = nil end
  if not self.parts then return end
  for _, part in ipairs(self.parts) do part.mesh:release() end
  for _, image in pairs(self.parts.motion.set.images) do image:release() end
  self.shader:release()
  self.parts = nil
  if not self.targets then return end
  for _, thing in ipairs({self.edges, self.depth, self.layer, self.fogged[1], self.fogged[2], self.fogged[3]}) do
    thing:release()
  end
end

-- One tick of the original. The picture before last starts the fade, and a
-- fade takes one tick more than it has steps to be over.
function Film:advance()
  self.tick = self.tick+1
  local fade = self.fade
  if fade.out and fade.n > fadeTicks then return self:close() end
  if self.tick == self.length then
    fade = {n=0, out=true}
    self.fade = fade
  end
  if self.tick == hornAt then self.game:effect(horn) end
  fade.n = fade.n+1
end

function Film:update(dt)
  self.time = self.time+dt*Movement.rate
  while self.tick < math.floor(self.time+1e-6) and self.game.pc == self do self:advance() end
end

-- Nothing can be pressed.
function Film:action() end
function Film:pointer() end

-- The DS draws what shines through in the order of the model, and nothing of
-- one polygon ID covers another of the same: the wake and the shadows don't add
-- up. So the parts of an ID are drawn last to first here, each in place of what
-- was there, and the result is laid over the picture. Without canvases that
-- share their depth they do add up.
function Film:layers(g, clear, draw)
  local from = 1
  while clear[from] do
    local id, last = clear[from].material.polygonId, from
    while clear[last+1] and clear[last+1].material.polygonId == id do last = last+1 end
    g.setCanvas({self.layer, depthstencil=self.depth})
    g.clear(0,0,0,0,false,false)
    g.setBlendMode("replace","premultiplied")
    for i = last, from, -1 do draw(clear[i], true) end
    g.push("all")
    g.origin()
    g.setCanvas(self.targets[1])
    g.setShader()
    g.setDepthMode()
    g.setMeshCullMode("none")
    g.setBlendMode("alpha")
    g.setColor(1,1,1)
    g.draw(self.layer)
    g.pop()
    from = last+1
  end
end

function Film:picture(g)
  local parts, at, program = self.parts, Voyage.view, self.shader
  local frame, set = math.min(self.tick, self.length-1), parts.motion.set
  for _, clip in ipairs(self.clips) do
    parts.motion:apply(parts, clip, frame, function(mat, name, palette) return picture(set, mat, name, palette) end)
  end
  g.push("all")
  g.origin()
  if self.targets then
    g.setCanvas(self.targets)
    g.clear(0,0,0,0,0,1)
  end
  g.translate(256,192)
  g.scale(2*at.scale)
  g.setDepthMode("lequal",true)
  g.setShader(program)
  program:send("eye",at.eye)
  program:send("rightAxis",at.right)
  program:send("upAxis",at.up)
  program:send("backAxis",at.back)
  program:send("nearClip",at.near)
  program:send("farClip",at.far)
  -- Every material takes the colors of the outdoor light.
  local light = self.light
  program:send("material", light.diffuse, light.ambient, light.specular, light.emission)
  local bind = Shading.bind(program, light, 1, self.edges)
  local function draw(part, blended)
    bind(part.material, blended, part.blended and part.alpha == 1)
    local faces = part.material.faces
    g.setMeshCullMode(faces == 2 and "back" or faces == 1 and "front" or "none")
    g.setColor(1,1,1,part.alpha)
    program:send("dyed", part.material.name == wall)
    g.draw(part.mesh)
  end
  local clear = {}
  for _, part in ipairs(parts) do
    if part.alpha == 1 then draw(part, false) end
    if part.alpha > 0 and (part.alpha < 1 or part.blended) then clear[#clear+1] = part end
  end
  g.setDepthMode("lequal",false)
  if self.layer then self:layers(g, clear, draw)
  else for _, part in ipairs(clear) do draw(part, true) end end
  g.pop()
  if self.edges then
    g.push("all")
    g.origin()
    Shading.finish(g, self.edges, self.targets[1], 0)
    g.pop()
  end
end

-- The lower screen stays black.
function Film:draw()
  local g, game, fade = love.graphics, self.game, self.fade
  if game.dualScreen then game:screen(1) end
  g.push("all")
  self:picture(g)
  g.pop()
  local dark = math.min(1, fade.n/fadeTicks)
  g.setColor(0,0,0, fade.out and dark or 1-dark)
  g.rectangle("fill",0,0,256,192)
  g.setColor(1,1,1)
end

-- Sails from a port to dest, {map=,x=,z=,dir=}. The task it returns is for a
-- script that waits, and is done when the field can be seen again.
function Voyage.start(game, port, dest)
  -- The light is that of the moment the ship is boarded.
  local light, audio = Lighting.new(game.cart):at(1), game.audio
  return Show.start(game, function(show)
    show:fadeOut()
    if audio.fadeMusic then audio:fadeMusic(0,fadeTicks) end
    repeat coroutine.yield() until show:faded()
    if audio.stopMusic then audio:stopMusic() end
    local film = Voyage.film(game, port, light)
    game.pc = film
    repeat coroutine.yield() until game.pc ~= film
    -- The place has its own music.
    if not show:warp(dest) then return end
    show:fadeIn()
    repeat coroutine.yield() until show:faded()
  end)
end

return Voyage
