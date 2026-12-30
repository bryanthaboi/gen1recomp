-- How the room of the Wi-Fi Plaza is drawn.
-- src/wifi_plaza/wifi_plaza_camera.c, src/wifi_plaza/wifi_plaza_models.c:951
local LegendModel = require("src.core.game4.field.Legend.Model")
local Shading = require("src.core.game4.field.Shading")
local Show = require("src.core.game4.plaza.Show")
local Stage = {}
Stage.__index = Stage

local TURN = math.pi/32768
local CAMERA = {distance=0x29AEC1/4096, pitch=0xD602, fov=0x5C1, near=150, far=900}
local SPRITES, BOARD, SHADOW = "a/2/0/7", 0x7F, 0x80
local CLEAR = 0
local INK = {{0,0,0}, {4,4,4}, {4,4,4}, {4,4,4}}

local shader = [[
  #ifdef VERTEX
  uniform vec3 eye;
  uniform vec3 rightAxis;
  uniform vec3 upAxis;
  uniform vec3 backAxis;
  uniform float nearClip;
  uniform float farClip;
  uniform vec3 place;
  uniform vec3 lean; // cosine, sine and size
  uniform bool upright;
  vec4 position(mat4 transform_projection, vec4 p) {
    vec3 n = SurfaceNormal;
    illumination = lightMask > 0.0 ? upright ? shadeSprite(backAxis) : dot(n,n) > 0.0 ? shade(n,backAxis) : vec3(32.0) : vec3(32.0);
    vec3 at = vec3(p.x, p.y*lean.x - p.z*lean.y, p.y*lean.y + p.z*lean.x) * lean.z;
    vec3 w = at + place - eye;
    float q = -dot(w, backAxis);
    vec4 clip = transform_projection * vec4(dot(w,rightAxis), -dot(w,upAxis), 0.0, q);
    clip.z = ((farClip + nearClip) * q - 2.0 * farClip * nearClip) / (farClip - nearClip);
    return clip;
  }
  #endif
]]

local sx, cx = math.sin(CAMERA.pitch*TURN), math.cos(CAMERA.pitch*TURN)
local BACK, RIGHT, UP = {0,-sx,cx}, {1,0,0}, {0,cx,sx}
local SCALE = 96/math.tan(CAMERA.fov*TURN)

function Stage.new(game, show) return setmetatable({game=game, show=show, files={}, target={0,0,0}}, Stage) end

function Stage:look(x, y, z) self.target = {x+8, y, z-32} end

local function load(self, archive, id, skin, own)
  local key = archive..id.."/"..(skin or "").."/"..(own and 1 or 0)
  local parts = self.files[key]
  if parts then return parts end
  parts = self.game.scene:show(archive, id, nil, skin)
  if archive == Show.archive then parts.motion.tracks = self.show.tracks end
  parts.motion:pose().facing, parts.motion:pose().size = {RIGHT[1],UP[1],BACK[1], RIGHT[2],UP[2],BACK[2], RIGHT[3],UP[3],BACK[3]}, 1
  local low, high, light = {1e9,1e9,1e9}, {-1e9,-1e9,-1e9}, self.show.light
  parts.middle = {}
  for i, piece in ipairs(parts.motion:pose():skin()) do
    parts[i].mesh:setVertices(piece.vertices)
    local sum = {0,0,0}
    for _, v in ipairs(piece.vertices) do
      for j = 1, 3 do
        low[j], high[j] = math.min(low[j], v[j]), math.max(high[j], v[j])
        sum[j] = sum[j]+v[j]/#piece.vertices
      end
    end
    parts.middle[i] = sum
    local mat = parts[i].material
    parts[i].mask = mat.lights
    if not own then mat.diffuse, mat.ambient, mat.specular, mat.emission = light.diffuse, light.ambient, light.specular, light.emission end
  end
  parts.center = {(low[1]+high[1])/2, (low[2]+high[2])/2, (low[3]+high[3])/2}
  parts.radius = math.sqrt((high[1]-low[1])^2+(high[2]-low[2])^2+(high[3]-low[3])^2)/2
  self.files[key] = parts
  return parts
end

local function dot(a, b) return a[1]*b[1]+a[2]*b[2]+a[3]*b[3] end

local function visible(self, parts, x, y, z, size)
  local c, r = parts.center, parts.radius*(size or 1)
  local w = {x+c[1]-self.eye[1], y+c[2]-self.eye[2], z+c[3]-self.eye[3]}
  local q = -dot(w, BACK)
  if q < CAMERA.near-r or q > CAMERA.far+r then return false end
  local wide, high = 128/SCALE, 96/SCALE
  return math.abs(dot(w, RIGHT)) <= math.max(0,q)*wide+r*math.sqrt(1+wide^2)
    and math.abs(dot(w, UP)) <= math.max(0,q)*high+r*math.sqrt(1+high^2)
end

-- Takes a model back to what it looks like by itself.
local function rest(parts)
  if not parts.posed then return end
  parts.posed, parts.shown = nil, nil
  local model = parts.motion:pose()
  for i = 0, model.count-1 do model:pose(i) end
  for i, piece in ipairs(model:skin()) do parts[i].mesh:setVertices(piece.vertices) end
  for _, part in ipairs(parts) do
    part.material.fieldUV, part.alpha = nil, part.material.alpha
    if part.image then part.mesh:setTexture(part.image) end
  end
end

local function pose(self, parts, one)
  local names = {}
  for slot = 1, 4 do names[slot] = one.anims[slot] and one.anims[slot].clip or 0 end
  local key = table.concat(names, "/")
  if key ~= parts.posed then rest(parts) end
  for slot = 1, 4 do
    local anim = one.anims[slot]
    if anim then
      parts.posed = key
      parts.motion:apply(parts, anim.clip, anim.frame, function(mat, name, palette) return self.game.scene.picture(parts.motion.set, mat, name, palette) end,
        anim.only)
    end
  end
end

-- people: {image, x, y, z}, with shadow for one of the round ones below.
function Stage:draw(people)
  local g, show, game = love.graphics, self.show, self.game
  local t = self.target
  self.eye = {t[1], t[2]+CAMERA.distance*BACK[2], t[3]+CAMERA.distance*BACK[3]}
  if not self.shader then self.shader, self.targets, self.edges = Shading.new(g, shader) end
  local program, list, clear = self.shader, {}, {}
  local function add(one, parts)
    if one.visible and visible(self, parts, one.x, one.y, one.z, one.scale) then list[#list+1] = {one=one, parts=parts} end
  end
  for _, one in ipairs(show.bases) do add(one, load(self, Show.archive, one.model, nil, true)) end
  for _, one in ipairs(show.props) do if one.visible then add(one, load(self, Show.archive, one.model, nil, one.own)) end end
  for i = 0, 8 do
    local one = show.floats[i]
    if one.visible then add(one, load(self, Show.archive, one.model, one.skin)) end
  end
  g.push("all")
  g.origin()
  if self.targets then
    g.setCanvas(self.targets)
    g.clear(0,0,0,0,0,1)
  else
    g.setCanvas({game.canvas, depth=true})
    g.clear(CLEAR,CLEAR,CLEAR,1,0,1)
  end
  g.translate(256,192)
  g.scale(2*SCALE)
  g.setDepthMode("lequal",true)
  g.setShader(program)
  program:send("eye",self.eye)
  program:send("rightAxis",RIGHT)
  program:send("upAxis",UP)
  program:send("backAxis",BACK)
  program:send("nearClip",CAMERA.near)
  program:send("farClip",CAMERA.far)
  program:send("upright",false)
  local bind = Shading.bind(program, show.light, 0, self.edges)
  local function put(one)
    local turn = one.turn or 0
    program:send("place",{one.x,one.y+(one.lift or 0),one.z})
    program:send("lean",{math.cos(turn),math.sin(turn),one.scale or 1})
  end
  local function draw(part, one, blended, split)
    part.material.lights = one.mask or part.mask
    bind(part.material, blended, split)
    local faces = part.material.faces
    g.setMeshCullMode(faces == 2 and "back" or faces == 1 and "front" or "none")
    g.setColor(1,1,1,part.alpha*(one.alpha or 1))
    g.draw(part.mesh)
  end
  for _, entry in ipairs(list) do
    local one, parts = entry.one, entry.parts
    pose(self, parts, one)
    put(one)
    for i, part in ipairs(parts) do
      local alpha = part.alpha*(one.alpha or 1)
      if alpha == 1 then draw(part, one, false, part.blended) end
      if alpha > 0 and (alpha < 1 or part.blended) then
        local m, s = parts.middle[i], one.scale or 1
        clear[#clear+1] = {one=one, parts=parts, i=i, depth=dot({one.x+m[1]*s, one.y+m[2]*s, one.z+m[3]*s}, BACK)}
      end
    end
  end
  local board = load(self, SPRITES, BOARD, nil, true)[1]
  program:send("upright",true)
  for _, who in ipairs(people) do
    if who.image then
      put(who)
      board.material.lights = who.mask or board.mask
      bind(board.material, false, false)
      board.mesh:setTexture(who.image)
      g.setMeshCullMode("none")
      g.setColor(1,1,1)
      g.draw(board.mesh)
    end
  end
  program:send("upright",false)
  g.setDepthMode("lequal",false)
  local shade = load(self, SPRITES, SHADOW, nil, false)
  for _, who in ipairs(people) do
    if who.shadow then
      put({x=who.x, y=2, z=who.z-8})
      for _, part in ipairs(shade) do draw(part, who, true, false) end
    end
  end
  table.sort(clear, function(a,b) return a.depth < b.depth end)
  for _, c in ipairs(clear) do
    pose(self, c.parts, c.one)
    put(c.one)
    local part = c.parts[c.i]
    draw(part, c.one, true, part.alpha*(c.one.alpha or 1) == 1)
  end
  g.pop()
  if self.edges then
    g.setColor(CLEAR,CLEAR,CLEAR)
    g.rectangle("fill",0,0,256,192)
    g.setColor(1,1,1)
    g.push("all")
    g.scale(.5)
    Shading.finish(g, self.edges, self.targets[1], 0, nil, nil, INK)
    g.pop()
  end
end

function Stage:release()
  for _, parts in pairs(self.files) do LegendModel.release(parts) end
  self.files = {}
  if self.targets then
    self.edges:release()
    for _, canvas in ipairs(self.targets) do canvas:release() end
  end
  if self.shader then self.shader:release() end
  self.shader, self.targets, self.edges = nil, nil, nil
end

return Stage
