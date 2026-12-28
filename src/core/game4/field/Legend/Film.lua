-- Ho-Oh's film: the bells ring and light bursts from the tower, then the bird
-- flies through the autumn woods. It plays by itself in the place of the
-- field, and the lower screen stays dark.
-- Reference: pokeheartgold's legendary_cinematic.c and ho_oh_cinematic.c.
local Model = require("src.core.game4.field.Legend.Model")
local Movement = require("src.core.game4.field.Movement")
local Props = require("src.core.game4.Props")
local Shading = require("src.core.game4.field.Shading")
local Dance = require("src.core.game4.field.Legend.Dance")
local Film = {}
Film.__index = Film

-- Each part has a model for day, evening and night with its clips after it, a
-- camera and sounds by tick. The camera's angles are out of 65536, fov is half
-- the angle, and it looks at x, y, z.
local films = {[0]={archive="a/2/4/3",
  {models={0,5,10}, clips=4, pictures=135, white=true,
    camera={distance=1204.08252, pitch=0x0C80, yaw=0xD8E0, fov=0x881, near=9, far=1700,
      x=602.49707, y=578.511475, z=-604.906982},
    -- A fade to black at 129 is written there too, but the pictures run out
    -- three ticks before that: the woods follow at once.
    sounds={[0]=2352,[40]=2350,[78]=2354,[98]=2351}, music={[78]=1165}},
  {models={15,19,23}, clips=3, pictures=200,
    camera={distance=442.08252, pitch=0xECA2, yaw=0x8380, fov=0x381, near=150, far=1700,
      x=-18.497803, y=-32.875977, z=58.973389},
    every={ticks=64, sound=2349}, fade={at=190, ticks=10, white=true}},
}}
Film.films = films
local fadeIn = 6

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
  local turn = math.pi/32768
  local sx, cx, sy, cy = math.sin(c.pitch*turn), math.cos(c.pitch*turn), math.sin(c.yaw*turn), math.cos(c.yaw*turn)
  local back = {sy*cx, -sx, cy*cx}
  local flat = math.sqrt(back[1]^2+back[3]^2)
  local right = {back[3]/flat, 0, -back[1]/flat}
  return {back=back, right=right, near=c.near, far=c.far, scale=96/math.tan(c.fov*turn),
    up={back[2]*right[3], back[3]*right[1]-back[1]*right[3], -back[2]*right[1]},
    eye={c.x+c.distance*back[1], c.y+c.distance*back[2], c.z+c.distance*back[3]}}
end

-- scene is the number a script gives. Lugia's film (1) is SoulSilver's.
function Film.start(game, scene)
  if scene == 2 then return require("src.core.game4.field.Legend.ArceusFilm").start(game) end
  local film = films[scene]
  if not film then return false end
  Dance.stop(game)
  local hour = Props.phase(os.date("*t").hour)
  game.pc = setmetatable({game=game, film=film, time=0, n=0, variant=math.max(1,hour-1),
    light=game.scene.light}, Film)
  game.pc:open(1)
  return true
end

function Film:open(i)
  self:close()
  local part = self.film[i]
  self.part, self.index, self.tick, self.play, self.over = part, i, 0, nil, nil
  self.shade = {from=1, to=0, ticks=fadeIn, n=0, white=part.white}
  if love and love.graphics then self:load() end
end

function Film:load()
  local part = self.part
  local id = part.models[self.variant]
  self.parts = self.game.scene:show(self.film.archive, id)
  self.clips = {}
  for i = 1, part.clips do self.clips[i] = id+i end
  self.lens = lens(part.camera)
  local pose = self.parts.motion:pose()
  local r, u, b = self.lens.right, self.lens.up, self.lens.back
  pose.facing, pose.size = {r[1],u[1],b[1], r[2],u[2],b[2], r[3],u[3],b[3]}, 1
  if not self.shader then
    local g = love.graphics
    self.shader, self.targets, self.edges, self.fogged = Shading.new(g, shader)
    if self.targets then
      -- The layer below needs the depth of the picture again.
      self.depth = g.newCanvas(512,384,{dpiscale=1,readable=false,
        format=g.getCanvasFormats(false).depth24 and "depth24" or "depth16"})
      self.targets.depth, self.targets.depthstencil = nil, self.depth
      self.layer = g.newCanvas(512,384,{dpiscale=1})
      self.layer:setFilter("nearest","nearest")
    end
  end
end

function Film:close()
  if self.parts then Model.release(self.parts) end
  self.parts = nil
end

local function finish(self)
  local game = self.game
  self:close()
  if self.targets then
    self.edges:release()
    self.depth:release()
    self.layer:release()
    for _, list in ipairs({self.targets, self.fogged}) do
      for _, canvas in ipairs(list) do canvas:release() end
    end
  end
  if self.shader then self.shader:release() end
  game.pc = nil
  -- The field comes back as after a battle.
  game.events:resume()
end

-- A fade takes one tick more than it has steps to be over.
local function faded(self)
  local f = self.shade
  return f.n > f.ticks
end

-- One tick of the part, and true when there is nothing left of it.
local function play(self)
  local part, game, n = self.part, self.game, self.play
  if not n then
    if faded(self) then self.play = 0 end
    return
  end
  if self.tick >= part.pictures and faded(self) then return true end
  if part.music and part.music[n] then game.audio:play(part.music[n]) end
  if part.sounds and part.sounds[n] then game:effect(part.sounds[n]) end
  if part.every and n%part.every.ticks == 0 then game:effect(part.every.sound) end
  local f = part.fade
  if f and n == f.at then self.shade = {from=0, to=1, ticks=f.ticks, n=0, white=f.white} end
  self.play = n+1
end

function Film:advance()
  if self.over then
    if not self.film[self.index+1] then return finish(self) end
    self:open(self.index+1)
  end
  self.tick = self.tick+1
  self.over = play(self)
  self.shade.n = self.shade.n+1
end

function Film:update(dt)
  self.time = self.time+dt*Movement.rate
  while self.n < math.floor(self.time+1e-6) and self.game.pc == self do
    self.n = self.n+1
    self:advance()
  end
end

-- Nothing can be pressed.
function Film:action() end
function Film:pointer() end

local function cover(g, f)
  local alpha = f.from+(f.to-f.from)*math.min(1,f.n/f.ticks)
  if alpha <= 0 then return end
  local c = f.white and 1 or 0
  g.setColor(c,c,c,alpha)
  g.rectangle("fill",0,0,256,192)
  g.setColor(1,1,1)
end

-- The DS draws the polygons that let something shine through by the lowest
-- line they reach, and one never covers another with the same number. So the
-- halo, the sparks and the tail don't add up. For each number the polygons are
-- drawn here the other way round, each in place of what was there, and the
-- result is laid over the picture. Without canvases that share their depth
-- they do add up.
local function layers(self, clear)
  local at, list, skinned = self.lens, {}, self.parts.motion:pose().skinned
  local function line(v)
    local x, y, z, u, b = v[1]-at.eye[1], v[2]-at.eye[2], v[3]-at.eye[3], at.up, at.back
    local q = -(x*b[1]+y*b[2]+z*b[3])
    if q <= at.near then return 191 end
    return math.max(0,math.min(191,math.floor(96-at.scale*(x*u[1]+y*u[2]+z*u[3])/q)))
  end
  for _, c in ipairs(clear) do
    local id = c.part.material.polygonId
    local layer = list[id]
    if not layer then
      layer = {depth=0}
      list[id] = layer
    end
    local v, first = skinned[c.index].vertices, 1
    for _, count in ipairs(c.part.polygons) do
      local low, high = 0, 191
      for i = first, first+3*count-1 do
        local y = line(v[i])
        low, high = math.max(low,y), math.min(high,y)
      end
      layer[#layer+1] = {part=c.part, first=first, count=3*count, key=low*256+high, n=#layer}
      first = first+3*count
      layer.depth = layer.depth+c.depth
    end
  end
  local out = {}
  for _, layer in pairs(list) do
    table.sort(layer, function(a,b) if a.key == b.key then return a.n > b.n end return a.key > b.key end)
    layer.depth = layer.depth/#layer
    out[#out+1] = layer
  end
  table.sort(out, function(a,b) return a.depth < b.depth end)
  return out
end

function Film:picture(g)
  local parts, at, program = self.parts, self.lens, self.shader
  self.game.scene.play(parts, self.clips, math.min(self.tick,self.part.pictures-1))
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
  -- The models bring their own materials, as buildings outdoors do. The light
  -- is that of the map.
  local bind = Shading.bind(program, self.light, 0, self.edges)
  local clear = {}
  local function dress(part, blended, split)
    bind(part.material, blended, split)
    local faces = part.material.faces
    g.setMeshCullMode(faces == 2 and "back" or faces == 1 and "front" or "none")
    g.setColor(1,1,1,part.alpha)
  end
  local function draw(part, blended, split)
    dress(part, blended, split)
    g.draw(part.mesh)
  end
  for i, part in ipairs(parts) do
    if part.alpha > 0 and (part.alpha < 1 or part.blended) then
      clear[#clear+1] = {part=part, index=i, depth=Model.depth(parts,i,at.back)}
    end
    if part.alpha == 1 then draw(part, false, part.blended) end
  end
  g.setDepthMode("lequal",false)
  if self.layer then
    for _, layer in ipairs(layers(self, clear)) do
      local last
      g.setCanvas({self.layer, depthstencil=self.depth})
      g.clear(0,0,0,0,false,false)
      g.setBlendMode("replace","premultiplied")
      for _, t in ipairs(layer) do
        if t.part ~= last then dress(t.part, true, t.part.alpha == 1) end
        last = t.part
        last.mesh:setDrawRange(t.first,t.count)
        g.draw(last.mesh)
        last.mesh:setDrawRange()
      end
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
    end
  else
    table.sort(clear, function(a,b) return a.depth < b.depth end)
    for _, c in ipairs(clear) do draw(c.part, true, c.part.alpha == 1) end
  end
  g.pop()
  if self.edges then
    g.push("all")
    g.origin()
    Shading.finish(g, self.edges, self.targets[1], 0)
    g.pop()
  end
end

function Film:draw()
  local g, game = love.graphics, self.game
  if game.dualScreen then
    cover(g, self.shade)
    game:screen(1)
  end
  g.push("all")
  self:picture(g)
  g.pop()
  cover(g, self.shade)
end

return Film
