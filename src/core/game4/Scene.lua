-- Native field rendering. World coordinates are DS model units, 16 per tile.
-- The camera looks north and down. Both terrain and billboards write depth,
-- so walking behind a house or a tree naturally hides the player.
local Binary = require("src.import.gen5.Binary")
local Nitro = require("src.core.game4.Nitro")
local Actors = require("src.core.game4.Actors")
local Lighting = require("src.core.game4.field.Lighting")
local Shading = require("src.core.game4.field.Shading")
local Lens = require("src.core.game4.field.Lens")
local Bounds = require("src.core.game4.field.Bounds")
local Tilt = require("src.core.ds.Tilt")
local Trail = require("src.core.game4.field.Trail")
local FieldTextures = require("src.core.game4.field.FieldTextures")
local Grass = require("src.core.game4.field.Grass")
local Turbine = require("src.core.game4.field.Turbine")
local Weather = require("src.core.game4.field.Weather")
local Tasks = require("src.core.game4.field.WeatherTasks")
local Shadow = require("src.core.game4.field.Shadow")
local Maps = require("src.core.game4.Maps")
local Props = require("src.core.game4.Props")
local PartnerBall = require("src.core.game4.field.PartnerBall")
local AzaleaGym = require("src.core.game4.AzaleaGym")
local BlackthornGym = require("src.core.game4.BlackthornGym")
local CianwoodGym = require("src.core.game4.CianwoodGym")
local VermilionGym = require("src.core.game4.VermilionGym")
local EcruteakGym = require("src.core.game4.EcruteakGym")
local FuchsiaGym = require("src.core.game4.FuchsiaGym")
local ViridianGym = require("src.core.game4.ViridianGym")
local Reflections = require("src.core.game4.Reflections")
local Ground = require("src.core.game4.field.Ground")
local Heal = require("src.core.game4.field.Heal")
local Trees = require("src.core.game4.field.Trees")
local DSSprites = require("src.mods.DSSprites")
local LegendModel = require("src.core.game4.field.Legend.Model")
local Scene = {}
Scene.__index = Scene
local g = love and love.graphics
local meshFormat = {
  {"VertexPosition", "float", 3}, {"VertexTexCoord", "float", 2},
  {"VertexColor", "byte", 4}, {"SurfaceNormal", "float", 3},
}
local shader = [[
  #ifdef VERTEX
  uniform vec3 offset;
  uniform bool billboard;
  uniform vec2 sprite; // texture height and jump, in field units
  uniform vec3 camera; // sin(pitch), cos(pitch), inverse distance
  uniform vec2 turn; // sin and cos of how far it stands to the east
  uniform float nearClip;
  uniform float farClip;
  uniform bool raster;
  uniform highp vec2 dots;
  uniform float nearer; // how far a silhouette stands before its person
  vec4 position(mat4 transform_projection, vec4 p) {
    vec3 eye = vec3(turn.x * camera.y, camera.x, turn.y * camera.y);
    illumination = vec3(32.0);
    if (lightMask > 0.0) {
      if (billboard) { if (sprite.x > 0.0) illumination = shadeSprite(eye); }
      else if (dot(SurfaceNormal,SurfaceNormal) > 0.0) illumination = shade(SurfaceNormal,eye);
    }
    vec3 w = p.xyz + offset;
    w.xz = vec2(w.x * turn.y - w.z * turn.x, w.x * turn.x + w.z * turn.y);
    vec2 screen = vec2(w.x, w.z * camera.x - w.y * camera.y);
    vec3 d = billboard ? offset : w;
    float depth = d.z * camera.y + d.y * camera.x;
    float q = 1.0 - depth * camera.z;
    // Keep sprites facing the camera, but depth-test each row against
    // the upright plane through the feet. A single depth for the whole
    // texture lets the top of a wall behind an actor cut through its head.
    // UVs stay local even when LÖVE batches transformed image vertices.
    float delta = 0.0;
    if (billboard && sprite.x > 0.0) {
      float rise = (1.0 - VertexTexCoord.y) * sprite.x + sprite.y;
      delta = rise * camera.x / max(0.001, camera.y - camera.z * offset.z) + nearer;
    }
    // The DS cuts the place of a vertex down to a whole pixel and samples at
    // the corner of each pixel. Sprites already have their own origin. A view
    // of another size has no such raster.
    vec2 bias = raster || billboard ? vec2(0.0) : camera.z == 0.0 ? vec2(0.0,0.5) : vec2(0.35);
    vec4 clip = transform_projection * (billboard ? p*q : vec4(screen - bias*q, 0.0, q));
    if (raster && !billboard && clip.w > 0.0) {
      vec2 at = floor((clip.xy / clip.w * 0.5 + 0.5) * dots + 0.001) + 0.24;
      clip.xy = (at / (dots * 0.5) - 1.0) * clip.w;
    }
    // At this height the perspective divisor is q/(1 + invDistance*delta).
    // Change only clip.z so perspective interpolation cannot warp the art.
    clip.z = camera.z == 0.0 ? -(depth + delta) / 1024.0
      : ((farClip + nearClip) * q - 2.0 * farClip * nearClip * camera.z *
         (1.0 + camera.z * delta)) / (farClip - nearClip);
    return clip;
  }
  #endif
]]

local function wrap(bits)
  if bits % 2 == 0 then return "clamp" end
  return math.floor(bits / 4) % 2 == 1 and "mirroredrepeat" or "repeat"
end

local function createImage(tex, flags, rgba)
  local pixels = love.image.newImageData(tex.width, tex.height, "rgba8", rgba)
  local image = g.newImage(pixels)
  pixels:release()
  image:setFilter("nearest", "nearest")
  image:setWrap(wrap(flags), wrap(math.floor(flags / 2)))
  return image
end

-- Keep the material name, which the prop animations are bound to.
local function readMaterial(mat, name, p, r)
  Shading.material(mat, name, p, r)
  mat.name = name
end

local function textureImage(set, mat, texture, palette)
  local key = texture .. "/" .. palette .. "/" .. mat.wrap
  if not set.images[key] then
    local tex = set.textures[texture]
    set.images[key] = createImage(tex, mat.wrap, Nitro.pixels(set, tex, set.palettes[palette]))
  end
  return set.images[key], key
end

local function model(bytes, set, escalatorFrame, turbine, moving, turn)
  local parts = {}
  local function shape(mat, tex, palette, vertices, _, billboard)
    if #vertices == 0 then return end
    parts.billboard = parts.billboard or billboard
    local name,colors=mat.texture,mat.palette
    if escalatorFrame and name and name:match("^esca_up%d%.1$") then
      name=name:sub(1,-2)..escalatorFrame
      colors=name.."_pl"
      tex=set.textures[name]
    end
    local image, key
    if tex then image, key = textureImage(set, mat, name, colors) end
    for _,v in ipairs(vertices) do
      if not v[10] then v[10],v[11],v[12]=0,0,0 end
      if turn and not v.turned then turn(v); v.turned=true end
    end
    local mesh = g.newMesh(meshFormat, vertices, "triangles", (turbine or moving) and "dynamic" or "static")
    if image then mesh:setTexture(image) end
    local frames = tex and set.animations and set.animations:images(set,mat,key,createImage)
    parts[#parts + 1] = {mesh=mesh,vertices=moving and turn and vertices,alpha=mat.alpha,material=mat,frames=frames,image=image,box=Bounds.box(vertices),
      blended=tex and (tex.format==1 or tex.format==6)}
  end
  if turbine then
    for _,mat in ipairs(turbine:sample(0)) do
      shape(mat,set.textures[mat.texture],set.palettes[mat.palette],mat.vertices)
    end
    parts.turbine=turbine
  else
    Nitro.model(bytes,set,shape,{normals=true,based=true,material=readMaterial,untextured=true})
  end
  return parts
end

-- The far plane of most cameras. Only a few of them have another.
local far = 1200
-- Silhouettes: how dark, and how many units deep a person has to be hidden.
local dim, margin = 0.5, 6
-- No land lies below -36, and the trees of model 208 are 50 units tall.
local sunken = 88
Scene.sunken = sunken

function Scene.new(cart, world, game)
  local self = setmetatable({cart = cart, world = world, game = game, actors = Actors.new(cart),
    textures = FieldTextures.new(cart), grass = Grass.new(cart,world), ground = Ground.new(cart,world), weather = Weather.new(world), shadow = Shadow.new(),
    trail = Trail.new(), areas = {}, lands = {}, frame = 0, objects = {}, bubbles = {}, emotes = setmetatable({}, {__mode="k"}),
    lighting=Lighting.new(cart)}, Scene)
  self:prepareScreen(game)
  self.shader:send("farClip", far)
  return self
end

function Scene:prepareScreen(game)
  Shading.prepare(g, self, shader, game)
end

function Scene:area(id)
  if not self.areas[id] then
    local r = Binary.reader(self.cart:member("a/0/4/2", id))
    -- Caves have no building textures. Their prop bank is a four-byte stub.
    local props = self.cart:member("a/0/7/0", r.u16(0))
    self.areas[id] = {
      terrain = Nitro.textures(self.cart:member("a/0/4/4", r.u16(2))),
      props = #props > 4 and Nitro.textures(props)
        or {textures = {}, palettes = {}, images = {}, textureByIndex = {}, paletteByIndex = {}},
      lightKind = r.u8(7), uvAnimation = r.u16(4),
      path = r.u8(6) == 0 and "a/1/4/8" or "a/0/4/0", models = {},
    }
    local area = self.areas[id]
    area.terrain.animations = self.textures
    area.picture = function(...) return (textureImage(area.props, ...)) end
  end
  self.areas[id].used = self.frame
  return self.areas[id]
end

-- Things among the actors that are models of their own, with their textures.
local function objectModel(self, sprite)
  local parts=self.objects[sprite]
  if not parts then
    parts=model(self.actors:solid(sprite))
    self.objects[sprite]=parts
  end
  return parts
end

-- field_surf_mount.c: the Pokémon under a surfing player is one model with
-- its head to the south, turned the way they face.
local mountTurn = {down={0,1}, right={1,0}, up={0,-1}, left={-1,0}}
local function facing(dir)
  local sin,cos=unpack(mountTurn[dir])
  return function(v)
    v[1],v[3]=v[1]*cos+v[3]*sin,v[3]*cos-v[1]*sin
    v[10],v[12]=v[10]*cos+v[12]*sin,v[12]*cos-v[10]*sin
  end
end
local function mountModel(self, dir)
  local key="mount/"..dir
  local parts=self.objects[key]
  if not parts then
    local bytes=self.cart:member("a/1/0/3",86)
    parts=model(bytes,Nitro.textures(bytes),nil,nil,nil,facing(dir))
    self.objects[key]=parts
  end
  return parts
end

-- It rises and sinks by three units, a quarter of a unit at each field tick.
local function bob(time)
  local n=math.floor(time*30+1e-6)%24
  return 1+math.min(n,24-n)/4
end

-- tag names a separate copy, for one placement that moves on its own.
local function propModel(self, area, id, frame, tag)
  local key=tag and id.."/"..tag or frame and frame>1 and id.."/"..frame or id
  if not area.models[key] then
    local bytes=self.cart:member(area.path,id)
    local outdoor=area.path=="a/0/4/0"
    local turbine=outdoor and id==27 and Turbine.new(bytes,area.props,self.cart)
    local jointed=not turbine and Props.jointed(bytes)
    local parts=model(bytes,area.props,frame,turbine,jointed)
    if not turbine then
      parts.motion=Props.new(self.cart,area.props,bytes)
      local poses=jointed and parts.motion:pose():skin()
      for i,pose in ipairs(poses or {}) do parts[i].mesh:setVertices(pose.vertices) end
      parts.clips=Props.clips(self.cart,outdoor,id)
      -- Props.apply takes the box away once a joint moves.
      if not parts.billboard then Bounds.set(parts,poses) end
    end
    area.models[key]=parts
  end
  return area.models[key]
end

-- A platform of Blackthorn Gym, turned about its middle button. Every one has
-- a mesh of its own, and none of the models has joints.
local function platformModel(self, area, i, turn)
  local parts=propModel(self,area,BlackthornGym.models[i],nil,"platform"..i)
  if parts.turn~=turn then
    parts.turn,parts.box=turn,nil
    local angle=turn*math.pi/2
    local c,s=math.cos(angle),math.sin(angle)
    local pose,world=parts.motion:pose(),{}
    for n=0,pose.count-1 do world[n]={c,0,-s,0, 0,1,0,0, s,0,c,0} end
    for n,skin in ipairs(pose:skin(world)) do parts[n].mesh:setVertices(skin.vertices) end
  end
  return parts
end

-- One statue mirrors its room. Its texture coordinates come from where each
-- vertex stands in the matrix, so this placement gets a mesh of its own.
local function mirrored(self, area, id, parts, x, y, z)
  local effect
  for _,part in ipairs(parts) do effect=effect or part.material.projected and part.material.effect end
  if not effect then return parts end
  parts=propModel(self,area,id,nil,"mirror")
  for i,pose in ipairs(parts.motion:pose():skin()) do
    if parts[i].material.projected then
      for _,v in ipairs(pose.vertices) do
        local a,b,c=v[1]+x,v[2]+y,v[3]+z
        v[4]=(1+a*effect[1]+b*effect[5]+c*effect[9]+effect[13])/2
        v[5]=(1-a*effect[2]-b*effect[6]-c*effect[10]-effect[14])/2
      end
      parts[i].mesh:setVertices(pose.vertices)
    end
  end
  return parts
end

local function origin(cell)
  return cell.cx * 512 + 256, (cell.altitude or 0) * 8, cell.cz * 512 + 256
end

-- What the player has placed in the Safari Zone stands there in place of the
-- land's own props.
local function furnish(self, land, area, placed)
  land.placed, land.props = placed, {}
  for i,o in ipairs(placed) do
    land.props[i] = {id=o.id,parts=propModel(self,area,o.id),x=o.x,y=o.y,z=o.z}
  end
end

function Scene:land(cell)
  local key = cell.model .. "/" .. cell.area .. (cell.placed and "/" .. cell.cx .. "/" .. cell.cz or "")
  local kept = self.lands[key]
  if kept then
    kept.used = self.frame
    if kept.placed ~= cell.placed then furnish(self, kept, self:area(cell.area), cell.placed) end
    return kept
  end
  local area = self:area(cell.area)
  local r = Binary.reader(self.cart:member("a/0/6/5", cell.model))
  local objects = 20 + r.u16(18) + r.u32(0)
  local terrain = objects + r.u32(4)
  local bytes = r.sub(terrain, r.u32(8))
  local parts = model(bytes, area.terrain)
  local poses = Props.jointed(bytes) and Props.new(self.cart,area.terrain,bytes):pose():skin()
  for i,pose in ipairs(poses or {}) do parts[i].mesh:setVertices(pose.vertices) end
  if not parts.billboard then Bounds.set(parts, poses, true) end
  local land = {parts = parts, props = {}, used = self.frame, area = cell.area}
  local ox, oy, oz = origin(cell)
  if cell.placed then furnish(self, land, area, cell.placed) end
  for p = objects, (cell.placed and objects or terrain) - 1, 48 do
    local id = r.u32(p)
    local x, y, z = r.s32(p + 4) / 4096, r.s32(p + 8) / 4096, r.s32(p + 12) / 4096
    local parts=mirrored(self,area,id,propModel(self,area,id),ox+x,oy+y,oz+z)
    land.props[#land.props + 1] = {id=id,parts=parts,offset=p,wind=area.path=="a/0/4/0" and id==28,
      escalator = area.path=="a/1/4/8" and id>=11 and id<=14 and id, x = x, y = y, z = z}
  end
  self.lands[key] = land
  return land
end

local function releaseMeshes(parts)
  for _,part in ipairs(parts) do part.mesh:release() end
  if parts.moving then releaseMeshes(parts.moving) end
end

-- Forget the land seen longest ago, and an area with its props and textures
-- once none of its land is left. What this frame drew always stays, and enough
-- of the way here that turning back never loads a piece again.
local memory = 32
function Scene:forget()
  local drawn, old = 0, {}
  for key,land in pairs(self.lands) do
    if land.used == self.frame then drawn = drawn + 1 else old[#old+1] = key end
  end
  local room = math.max(memory, 2 * drawn) - drawn
  if #old <= room then return end
  table.sort(old, function(a,b) return self.lands[a].used > self.lands[b].used end)
  local gone = {}
  for i = room + 1, #old do
    local land = self.lands[old[i]]
    releaseMeshes(land.parts)
    gone[land.area], self.lands[old[i]] = true, nil
  end
  for _,land in pairs(self.lands) do gone[land.area] = nil end
  for id in pairs(gone) do
    local area = self.areas[id]
    if area.used ~= self.frame then
      for _,parts in pairs(area.models) do releaseMeshes(parts) end
      for _,set in ipairs({area.terrain, area.props}) do
        for _,image in pairs(set.images) do image:release() end
        for _,frames in pairs(set.frames or {}) do
          for i,image in pairs(frames) do if i ~= "track" then image:release() end end
        end
      end
      self.areas[id] = nil
    end
  end
end

-- The gym's movable height plate and its prop travel together at 16 units
-- per original frame. Loading a save starts directly on the saved floor.
local function liftTarget(player)
  return player and player.liftUp and 496 or 32
end

function Scene:lifting()
  local p = self.world.player
  return p ~= nil and p.map == 135 and self.liftY ~= nil and self.liftY ~= liftTarget(p)
end

function Scene:update(dt)
  local p, legend = self.world.player, self.world.legend
  if legend then legend:update(dt) end
  if not p or p.map ~= 135 then
    self.liftY = nil
    return
  end
  local y = liftTarget(p)
  local h = self.liftY or y
  local speed = 16 * 60 * dt
  self.liftY = h < y and math.min(h + speed, y) or math.max(h - speed, y)
end

-- y picks the floor where there are two, as in World:height.
function Scene:height(map, x, z, y)
  if map == 135 and self.world:onLift(math.floor(x + 0.5), math.floor(z + 0.5)) then
    return self.liftY or liftTarget(self.world.player)
  end
  return self.world:height(map, x, z, y)
end

-- How far, in tiles, a prop may reach outside the land cell that owns it.
local overhang = 6
local labBalls={{131,65},{141,65},{136,72}}

-- field_emote_bubble.c uses one billboard per effect. Its four animation
-- durations and texture indices are stored separately from the texture set.
local function bubble(self, id, x, y, scale, elapsed)
  local b = self.bubbles[id]
  if not b then
    local set = Nitro.textures(self.cart:member("a/1/0/3", id + 1))
    local sequence = Binary.reader(self.cart:member("a/1/0/3", id + 149))
    local n = sequence.u32(0)
    b = {}
    for i = 0, n-1 do
      local tex = set.textureByIndex[sequence.u8(4 + 2*n + i)]
      local data = love.image.newImageData(tex.width,tex.height,"rgba8",
        Nitro.pixels(set,tex,set.paletteByIndex[0]))
      local image = g.newImage(data)
      data:release()
      image:setFilter("nearest","nearest")
      b[i+1] = {image=image, duration=sequence.u16(4+2*i)}
    end
    self.bubbles[id] = b
  end
  local tick = math.max(0, math.floor(60 * elapsed))
  local rise = tick < 7 and (tick+1) * (6-tick) or 0
  tick = tick-7
  for i, frame in ipairs(b) do
    if tick < frame.duration or i == #b then
      g.draw(frame.image, x, y-(21+rise)*scale, 0, scale, scale, 16, 31)
      break
    end
    tick = tick-frame.duration
  end
end

-- Never update the shared closed-door mesh. The Centers and Marts can
-- both be on screen and use the exact same model and material.
local function movingDoor(door,parts,set)
  local moving=parts.moving or {}
  if moving.clip~=door.clip or moving.frame~=door.frame then
    for i,pose in ipairs(door:sample(set)) do
      if not moving[i] then
        local base=parts[i]
        local mesh=g.newMesh(meshFormat,#pose.vertices,"triangles","dynamic")
        mesh:setTexture(base.mesh:getTexture())
        moving[i]={mesh=mesh,material=base.material,alpha=base.alpha,blended=base.blended}
      end
      moving[i].mesh:setVertices(pose.vertices)
      if pose.shows then
        moving[i].mesh:setTexture((textureImage(set,parts[i].material,pose.shows,
          pose.colors or parts[i].material.palette)))
      end
    end
    moving.clip,moving.frame=door.clip,door.frame
    parts.moving=moving
  end
  return moving
end

-- Where a point of the field was last drawn on the 512 by 384 picture, in
-- pixels, and how many pixels a field unit takes there. The vertex shader
-- does the same. Nothing for a point behind the camera.
function Scene:project(x, y, z)
  local v = self.view
  x, y, z = x - v.x, y - v.y, z - v.z
  local q = 1 - (z * v.cos + y * v.sin) * v.inv
  if q <= v.near * v.inv then return end
  return 256 + v.scale * x / q, 192 + v.scale * v.tall * (z * v.sin - y * v.cos) / q, v.scale / q
end

-- The other way round: the x and z drawn at a pixel, on ground of height y.
function Scene:unproject(px, py, y)
  local v = self.view
  local sx, sy = (px - 256) / v.scale, (py - 192) / (v.scale * v.tall)
  y = y - v.y
  local over = v.sin + sy * v.inv * v.cos
  if over <= 0 then return end -- above the horizon
  local z = (sy - sy * v.inv * y * v.sin + y * v.cos) / over
  local q = 1 - (z * v.cos + y * v.sin) * v.inv
  return v.x + sx * q, v.z + z
end

-- Only the escalator under the player moves. A shop floor has two of them.
function Scene:escalator(map, x, z)
  local found, best = nil, 3
  for i=-1,1 do for j=-1,1 do
    local cell=self.world:renderCell(map,math.floor(x)+i*3,math.floor(z)+j*3)
    if cell then
      local ox,_,oz=origin(cell)
      for _,prop in ipairs(self:land(cell).props) do
        local away=math.abs((ox+prop.x)/16-x-0.5)+math.abs((oz+prop.z)/16-z-0.5)
        if prop.escalator and away<best then found,best=prop,away end
      end
    end
  end end
  return found
end

-- The lit hole around the player in a cave that needs Flash. It hangs a third
-- of the way to the camera, clears the fog behind it and is four times as wide
-- once Flash was used. Weather knows its size while it grows.
local function spot(self, player, time)
  local parts = self.objects.spot
  if not parts then
    local bytes = self.cart:member("a/1/0/3", 106)
    local set = Nitro.textures(bytes)
    parts = model(bytes, set, nil, nil, true)
    parts.motion = Props.new(self.cart, set, bytes)
    self.objects.spot = parts
  end
  return parts, Weather.light(self.world, player, time)
end

-- Models that a script or a film shows for a moment, with textures and clips
-- in the same archive. Some turn the way the player faces, dir.
function Scene:show(archive, id, dir, skin)
  return LegendModel.load(self.cart, archive, id, function(bytes, set)
    return model(bytes, set, nil, nil, true)
  end, dir and facing(dir), skin)
end

function Scene.picture(...) return (textureImage(...)) end

-- Another set of clips starts from what the model looks like by itself.
function Scene.play(parts, clips, tick)
  if parts.playing ~= clips then
    if parts.playing then
      parts.shown = nil
      for _, part in ipairs(parts) do
        part.material.fieldUV, part.alpha = nil, part.material.alpha
        if part.image then part.mesh:setTexture(part.image) end
      end
    end
    parts.playing = clips
  end
  for _, clip in ipairs(clips) do
    -- Clips of different lengths can each stop at their own end.
    local at = clips.hold and math.min(tick,parts.motion:clip(clip).frames-1) or tick
    parts.motion:apply(parts, clip, at, function(...) return (textureImage(parts.motion.set, ...)) end)
  end
end

-- demo/legend/legend.narc. The rays around the lens of the Lighthouse have one
-- clip that turns them and one that changes their pictures. The effects of
-- field moves are in an archive of their own. tag names a separate copy.
local rays = {model=0, clips={1,2}}
local function effectModel(self, what)
  local archive = what.archive or "a/1/7/4"
  local key = "effect/"..archive.."/"..what.model.."/"..(what.dir or "").."/"..(what.tag or "")
  local parts = self.objects[key]
  if not parts then
    parts = self:show(archive, what.model, what.dir)
    self.objects[key] = parts
  end
  return parts
end

-- src/field/field_shadow.c:78
local function shadowModel(self, alpha, east, south)
  local parts = self.objects.shadow
  if not parts then
    local bytes = self.cart:member("a/1/0/3", 31)
    parts = model(bytes, Nitro.textures(bytes), nil, nil, true, function(v) v.east, v.south = v[1], v[3] end)
    self.objects.shadow = parts
  end
  if parts.east ~= east or parts.south ~= south then
    parts.east, parts.south = east, south
    for _, part in ipairs(parts) do
      for _, v in ipairs(part.vertices) do v[1], v[3] = v.east*east, v.south*south end
      part.mesh:setVertices(part.vertices)
    end
  end
  for _, part in ipairs(parts) do part.alpha = alpha/31 end
  return parts
end

local function covered(o) return o.movement ~= nil and o.movement >= 51 and o.movement <= 54 end

function Scene:emote(person, x, y, scale)
  bubble(self, person.emote.id, x, y, scale, person.emote.time)
end

function Scene:overlay()
  local over, legend = self.over, self.world.legend
  if not self.photo then self.weather:draw(over.time) end
  if legend and legend.overlay then
    g.push("all")
    g.scale(2)
    legend:overlay()
    g.pop()
  end
end

-- The canvas that is drawn on, or nil for the screen.
function Scene.canvas()
  local canvas = g.getCanvas and g.getCanvas()
  while type(canvas) == "table" do canvas = canvas[1] end
  return canvas
end

-- pass is "actors" to draw people over the depth of the map alone, or "none".
function Scene:draw(map, x, z, characters, time, escalatorFrame, door)
  local pass, painted = self.pass, self.pass ~= "actors"
  if self.game then self:prepareScreen(self.game.fieldHost or self.game) end
  local across, down = (self.spanX or 512) / 512, (self.spanY or 384) / 384
  self.frame = self.frame + 1
  -- The wipes of legendary Pokémon bring a camera of their own.
  local base = self.shot or Maps.cameras[self.world:camera(map)]
  -- A picture from the photo album is drawn at its own hour, and nothing on
  -- it moves by itself. See PhotoAlbum.lua.
  local photo = self.photo
  local camera = base
  local riding = escalatorFrame and self:escalator(map,x,z)
  local passage = not photo and self.passage
  if passage then camera=passage:camera(camera) end
  -- The dance on the Bell Tower has a camera of its own, much wider than the
  -- field's.
  local legend = self.world.legend
  local wide = legend and legend.view and legend:view()
  if wide then camera=wide end
  local hero = characters[1]
  -- A scene can turn the camera away from the player.
  local focus = self.world.focus
  if focus then x,z = focus.x,focus.z end
  local restX,restZ
  if passage and not focus then restX,restZ = passage:rest() end
  if restX then x,z = restX,restZ end
  local cell = self.world:renderCell(map,math.floor(x),math.floor(z))
  local active = cell and cell.area and self:area(cell.area)
  local kind = active and active.lightKind
  local tick, uv = self.textures:sample(time, active and active.uvAnimation)
  local entry = kind and self.lighting:at(kind, photo and photo.seconds)
  self.light = entry -- a film keeps the light of the map
  local y = focus and focus.y or not focus and not restX and hero and hero.y or self:height(map,x,z,hero and hero.floor)
  if not photo then y = self.trail:height(time, x, y, z, self.climbing) end
  local ride = map == AzaleaGym.map and self.world.ride
  local quake = self.world.quake
  local cx = x * 16 + 8 + (camera.x or 0) + (quake and quake.x or 0)
  local cy, cz = y + (camera.y or 0) + (quake and quake.y or 0),
    z * 16 + 8 + (camera.z or 0) + (ride and ride.shake or 0)
  -- Black fog fills this gym. Actors and the lights stand clear of it. In a
  -- cave that needs Flash the fog takes the actors too.
  local cave = Weather.dark(self.world:weather(map))
  local dark = map == EcruteakGym.map or cave
  local unlit = dark
  if pass then cave, dark = false, false end
  local tasks = not photo and self.weather:advance(map, time, cx, cz, Tasks.view(camera, self.zoom))
  local mist = tasks and tasks.fog and tasks.fog.on and tasks.fog or nil
  -- src/field/gymmick/ecruteak.c:177
  local misty = map ~= EcruteakGym.map
  g.push("all")
  if self.targets and pass ~= "none" then
    g.setCanvas((dark or mist) and self.foggy or self.targets)
    g.clear(0,0,0,0,0,1)
  end
  g.translate(256, 192)
  -- A scene can turn the whole picture. People stay upright all the same.
  local roll = legend and legend.roll or 0
  if roll ~= 0 then g.rotate(-roll) end
  -- Survey the map with its camera. The HUD still uses DS pixels.
  local zoom = wide and 1 or self.zoom or 1
  local reach = wide and 4 or math.max(1, 1 / zoom) * (base.reach or 1)
  -- The field preset's half-angle and distance set the number of pixels
  -- per unit at the look-at point. Even the standard camera isn't 1:1.
  local focal,tall=Lens.scale(camera == wide and base or camera)
  local lens=wide and 96*wide.inv/math.tan(wide.fov*math.pi/32768) or focal
  g.scale(2 * zoom * (camera.zoom or 1) * lens, 2 * zoom * (camera.zoom or 1) * lens * tall)
  g.setDepthMode("lequal", true)
  g.setShader(self.shader)
  local pitch = (65536 - camera.angle) * math.pi / 32768
  local sin, cos, inv = Lens.placed(camera)
  local near, back = camera.near, camera.far or far
  local tilt = not (wide or self.shot or photo) and self.tilt or 0
  local north, below, aside = 9*reach*down, 12*reach*down, 10*reach*across
  local depth
  if tilt > 0 or not wide and (zoom < 1 or across > 1 or down > 1) then
    local lowSin, lowCos, lowInv, ahead, before, beside =
      Tilt.lens(sin, cos, inv, zoom * (camera.zoom or 1) * focal, tilt, across, down)
    north, aside = math.max(north, ahead / 16), math.max(aside, beside / 16)
    below = math.max(below, before / 16 + 6)
    if tilt > 0 or lowInv < inv * 0.999 then
      local distance = inv > 0 and 1 / inv or camera.ortho.distance
      depth = {near=near,far=back,distance=inv > 0 and distance or 0}
      sin, cos, inv = lowSin, lowCos, lowInv
      pitch = math.atan2(sin, cos)
      near = near / distance / inv
      back = math.max(back, 1 / inv + ahead * cos + 256)
      depth.toNear, depth.toFar, depth.toDistance = near, back, 1 / inv
    end
  end
  local around = (tilt > 0 or zoom < 1 or across > 1 or down > 1) and not pass and not photo and self.world:surroundings(map)
  local fills = around and around:sheets(map, time)
  local deeper = 0
  if fills and inv > 0 then
    deeper = math.min(96, (cy + sunken) / 16 * (cos + north*16*inv) / sin)
    back = math.max(back, 1 / inv + (north + deeper) * 16 * cos + 256)
    if depth then depth.toFar = back end
  end
  -- The original vertex and outline passes snap to the DS pixel grid.
  local crisp = self.modelDpi == 1 and zoom == 1 and roll == 0 and tilt == 0
  self.shader:send("raster", crisp)
  self.shader:send("dots", {256*across, 192*down})
  self.shader:send("camera", {sin, cos, inv})
  local yaw = (camera.yaw or 0) * math.pi / 32768
  local east, south = math.sin(yaw), math.cos(yaw)
  self.shader:send("turn", {east, south})
  -- The shader turns the models. Sprites are placed here.
  local function turned(dx, dz) return dx * south - dz * east, dx * east + dz * south end
  self.view = {x=cx,y=cy,z=cz,sin=sin,cos=cos,inv=inv,near=near,ground=y,tilted=tilt>0,
    rx=south,rz=-east,dark=unlit,
    scale=2 * zoom * (camera.zoom or 1) * lens, tall=tall}
  self.shader:send("nearer", 0)
  self.shader:send("nearClip", near)
  self.shader:send("farClip", back)
  self.shader:send("billboard", false)
  local bind=Shading.bind(self.shader,entry,kind,self.edges)
  local translucent, flash={}
  local sights
  local left,top,right,bottom=Bounds.edges(g,self.targets and pass~="none" and self.targets[1] or Scene.canvas())
  if left then sights=Bounds.test(left,top,right,bottom,sin,cos,inv,east,south) end
  local share = 0
  -- Map models are closed on the side that faces the camera only. The DS
  -- never draws the outside of a cave wall.
  local cull="none"
  local function side(mat)
    local mode=mat and (mat.faces==2 and "back" or mat.faces==1 and "front") or "none"
    if mode~=cull then g.setMeshCullMode(mode); cull=mode end
  end
  local function paint(on)
    if pass == "actors" then painted = on; g.setColorMask(on,on,on,on) end
  end
  paint(false)
  local function draw(parts, dx, dy, dz, alpha, size, foreground)
    if pass == "none" then return end
    local box=sights and parts.box
    local away=box and not foreground and not sights(box,dx,dy,dz)
    local each=box and parts.each
    if parts.turbine then
      local poses=parts.turbine:sample(photo and 0 or time)
      if parts.frame~=parts.turbine.frame then
        for i,pose in ipairs(poses) do parts[i].mesh:setVertices(pose.vertices) end
        parts.frame=parts.turbine.frame
      end
    end
    size=size or 1
    if parts.billboard and (parts.pitch~=pitch or parts.size~=size) then
      parts.pitch,parts.size=pitch,size
      local posed=parts.motion:pose()
      posed:face(sin,cos,size)
      for i,pose in ipairs(posed:skin()) do parts[i].mesh:setVertices(pose.vertices) end
    end
    if foreground then
      if painted then flash={parts=parts,offset={dx,dy,dz}} end
      return
    end
    if not away then self.shader:send("offset", {dx, dy, dz}) end
    for _, part in ipairs(parts) do
      local opacity=part.alpha*(alpha or 1)
      local unseen=away or each and part.box and not sights(part.box,dx,dy,dz)
      -- A3I5 and A5I3 may have solid geometry and translucent shadow
      -- texels on the same mesh. Only the former write depth and IDs.
      if painted and opacity>0 and (opacity<1 or part.blended) then
        -- Parts of equal depth come out of the sort in an order that depends
        -- on the whole list, so those out of sight keep their place in it.
        local depth=(dx*east+dz*south)*cos+dy*sin
        translucent[#translucent+1]=unseen and {depth=depth} or {mesh=part.mesh,material=part.material,offset={dx,dy,dz},
          alpha=opacity,share=share,depth=depth,split=opacity==1}
      end
      if opacity==1 and not unseen then
        bind(part.material,false,part.blended,nil,share)
        side(part.material)
        g.setColor(1,1,1,1)
        g.draw(part.mesh)
      end
    end
  end
  local function animate(area, parts, clip, at)
    parts.motion:apply(parts, clip, at, area.picture)
  end
  -- Loops run on the field clock. The puzzle webs hold the clip of their
  -- switch, and time-of-day props follow the real clock. A script can play a
  -- clip of one prop, such as the lights of a lift, which then rests again.
  local phase = Props.phase(photo and photo.hour or os.date("*t").hour)
  local beat = photo and 0 or tick
  local playing = self.world.playing
  -- A map script can also choose the loop of a prop: the generators of the
  -- Rocket hideout run or stand still.
  local chosen = self.world.clips
  if chosen and chosen.map ~= map then chosen = nil end
  local function ambient(area, id, parts)
    local clips = parts.clips
    if not clips or not clips[1] or parts.turbine then return end
    local gym = map == AzaleaGym.map and AzaleaGym.clip(self.world.player or {}, id)
    if gym then animate(area, parts, clips[gym], 0)
    elseif clips.flags == 0 then
      for _, clip in ipairs(clips) do animate(area, parts, clip, beat) end
    elseif clips.flags == 8 then animate(area, parts, clips[phase], beat)
    elseif area.path == "a/1/4/8" and (id == Heal.monitor or id == Heal.ball) then
      local heal = self.world.heal
      animate(area, parts, clips[1], heal and heal:frame(parts.motion:clip(clips[1]).frames) or 0)
    elseif playing and playing.id == id then animate(area, parts, clips[playing.clip], playing.tick)
    elseif chosen and chosen[id] then animate(area, parts, clips[chosen[id]], tick)
    elseif clips.flags == 3 and parts.clip then animate(area, parts, parts.clip, 0) end
  end
  -- With the water off in Cianwood Gym a second copy of the falls and of the
  -- winch plays its clips once and keeps the last picture.
  local function winch(area, id)
    local source, at
    -- An electric gate that is off is a second copy that plays nothing.
    if map == VermilionGym.map and VermilionGym.off(self.world.player or {}, id) then
      return propModel(self, area, id, nil, "off")
    end
    if map == CianwoodGym.map then source, at = CianwoodGym.clip(self.world, id) end
    if not source then return end
    local parts = propModel(self, area, id, nil, "dry")
    parts.dry = parts.dry or Props.clips(self.cart, false, source)
    for _, clip in ipairs(parts.dry) do animate(area, parts, clip, at) end
    return parts
  end
  -- Every ball is the same model, so they all flash together.
  local function balls(area, dx, dy, dz)
    local parts = propModel(self, area, Heal.ball)
    ambient(area, Heal.ball, parts)
    for i = 1, self.world.heal.balls do
      local at = Heal.offsets[i]
      draw(parts, dx + at[1], dy + at[2], dz + at[3])
    end
  end
  local visible = {}
  local function fill(ox, oy, oz)
    for _, sheet in ipairs(fills) do
      local model = sheet.fill.model
      local parts = self:land({cx=0, cz=0, area=0, model=model}).parts
      share = sheet.share
      self.shader:send("dissolve", share)
      FieldTextures.apply(parts, model, tick, uv)
      draw(parts, ox - cx, oy - cy, oz - cz)
    end
    share = 0
    self.shader:send("dissolve", 0)
  end
  -- Buildings hang over the edge of their 32-tile land cell. Violet Gym is
  -- on screen while its cell is still 14 tiles away, so look past the view.
  for j = math.floor((z - north - overhang) / 32), math.floor((z + below + overhang) / 32) do
    for i = math.floor((x - aside - overhang) / 32), math.floor((x + aside + overhang) / 32) do
      local cell = self.world:renderCell(map, i * 32, j * 32)
      if cell then
        local ox, oy, oz = origin(cell)
        local land = self:land(cell)
        local dx, dy, dz = ox - cx, oy - cy, oz - cz
        FieldTextures.apply(land.parts, cell.model, tick, uv)
        draw(land.parts, dx, dy, dz)
        for _, prop in ipairs(land.props) do
          if photo and (prop.wind or photo.hide[prop.id]) then -- not in the picture
          else
            local parts=prop.parts
            if door and door:matches(cell,prop.offset) then
              parts=movingDoor(door,parts,self:area(cell.area).props)
            elseif prop==riding then
              parts=propModel(self,self:area(cell.area),prop.escalator,
                prop.escalator<13 and 5-escalatorFrame or escalatorFrame)
            else
              local dry=winch(self:area(cell.area),prop.id)
              if dry then parts=dry else ambient(self:area(cell.area),prop.id,parts) end
            end
            draw(parts, dx + prop.x, dy + prop.y, dz + prop.z)
            if self.world.heal and prop.id == self.world.heal.machine then
              balls(self:area(cell.area), dx + prop.x, dy + prop.y, dz + prop.z)
            end
          end
        end
        visible[cell.map] = true
      end
      if fills and not cell then
        local ox, oy, oz = origin({cx=i, cz=j, altitude=around:beside(i, j).altitude})
        fill(ox, oy, oz)
      end
    end
  end
  -- The cells stand at different heights. Fill the gaps between them too.
  if fills then
    for j = math.floor((z - north - deeper) / 32), math.floor((z + below) / 32) do
      for i = math.floor((x - aside - deeper) / 32), math.floor((x + aside + deeper) / 32) do
        fill(i * 512 + 256, -sunken, j * 512 + 256)
      end
    end
  end
  self.shown = visible
  for id in pairs(visible) do visible[id] = self.world:objects(id) end
  paint(true)
  for _, objects in pairs(visible) do
    for _, o in ipairs(objects) do
      if (Actors.models[o.sprite] or Actors.doors[o.sprite]) and not o.hidden and not o.unseen then
        draw(objectModel(self,o.sprite), o.x*16+8-cx, self:height(map,o.x,o.z,o.floor)-cy, o.z*16+8-cz)
      end
    end
  end
  -- While the player gets on or off, their Pokémon waits on its tile.
  -- It is drawn a little nearer than the ground, as people and all effects of
  -- the field are (projZOffset), or it would sink below the water.
  local mount = self.world.mount
  local swim = hero and hero.surf and bob(time)
  local lift = 8*cos
  local liftX,liftY,liftZ = lift*cos*east,lift*sin,lift*cos*south
  local function float()
    if mount then
      draw(mountModel(self,mount.dir), mount.x*16+8-cx+liftX, self:height(map,mount.x,mount.z)-cy+liftY, mount.z*16+8-cz+liftZ)
    elseif swim then
      draw(mountModel(self,hero.dir), hero.x*16+8-cx+liftX,
        (hero.y or self:height(map,hero.x,hero.z,hero.floor))+swim-1-cy+liftY, hero.z*16+8-cz+liftZ)
    end
  end
  -- Silhouettes need the depth of the map alone, so people wait for them.
  local waiting = tilt > 0 and not pass and {}
  if not waiting then float() end
  paint(false)
  if map==61 and active then
    -- The script adds up to three instances of labo_mb to labo_select.
    for i=1,self.world.starterBalls or 0 do
      local ball=labBalls[i]
      draw(propModel(self,active,141),ball[1]-cx,-cy,ball[2]-cz)
    end
  elseif map == 135 then
    local y = self.liftY or liftTarget(self.world.player)
    draw(propModel(self, self:area(28), 111), 248 - cx, y - cy, 328 - cz)
  elseif map == AzaleaGym.map then
    -- A carrier's model runs south from the top edge of its stop and also
    -- covers the tile below. Only the one in use moves its legs.
    local stops = AzaleaGym.stops(self.cart, self.world.player or {})
    for i, stop in ipairs(stops) do
      local parts, at = propModel(self, active, AzaleaGym.model), stop
      if ride and ride.index == i then
        parts, at = propModel(self, active, AzaleaGym.model, nil, "ride"), ride
        if ride:moving() then animate(active, parts, parts.clips[1], ride.time) end
      end
      draw(parts, at.x * 16 + 8 - cx, -cy, at.z * 16 - cz)
    end
  elseif map == BlackthornGym.map then
    for i = 1, #BlackthornGym.models do
      local px, pz, turn = BlackthornGym.place(self.world, i)
      draw(platformModel(self, active, i, turn), px*16+8-cx, BlackthornGym.height-cy, pz*16+8-cz)
    end
  elseif map == EcruteakGym.map then
    for _, o in ipairs(self.world:objects(map)) do
      local size = o.sprite == EcruteakGym.lit and EcruteakGym.light(self.world, o.id)
      if size then
        local parts = propModel(self, active, EcruteakGym.model, nil, size < 1 and "small")
        ambient(active, EcruteakGym.model, parts)
        draw(parts, o.x*16+8-cx, self:height(map,o.x,o.z,o.floor)-cy, o.z*16+8-cz, nil, size)
      end
    end
  end
  local function effect(what, at, ex, ey, ez)
    local parts = effectModel(self, what)
    Scene.play(parts, what.clips, at)
    draw(parts, ex-cx, ey-cy, ez-cz, nil, nil, what.foreground)
  end
  if self.world.beam then effect(rays, self.world.beam, 136, 0, 160) end
  -- The floor traps of the Rocket hideout, foam in a whirlpool, the ring around Ho-Oh.
  local trap = self.world.effect
  if trap then effect(trap, trap.tick, trap.x, trap.y, trap.z) end
  paint(true)
  self.ground:each(map, time, function(what, at)
    if what.model then effect(what, at, what.x+liftX, what.y+liftY, what.z+liftZ) end
  end)
  local ball = PartnerBall.model(self.world, map, time)
  if ball then
    effect(ball, ball.tick, ball.x+liftX, (ball.y or self:height(map, ball.tileX, ball.tileZ))+liftY, ball.z+liftZ)
  end
  paint(false)
  if legend then
    for _, what in ipairs(legend:models()) do effect(what, what.tick, what.x, what.y, what.z) end
  end
  -- Two walls that flash together may have the same shape.
  FuchsiaGym.each(self.world, map, time, function(slot, id, clips, at, ex, ey, ez)
    effect({model=id, clips=clips, archive=FuchsiaGym.archive, tag="wall"..slot.."/"}, at, ex, ey, ez)
  end)
  -- People of the movement types 51 to 54 wait underground beneath a flat
  -- cover, such as those that make Snorlax as wide as it looks.
  for _, objects in pairs(visible) do
    for _, o in ipairs(objects) do
      if covered(o) then
        effect({model=o.movement+49, clips={}, archive="a/1/0/3", tag="cover"}, 0,
          o.x*16+8, self:height(map,o.x,o.z,o.floor), o.z*16+8)
      end
    end
  end
  for _, light in ipairs(ViridianGym.lights(self.world, map, time)) do
    effect(light, light.tick, light.x, light.y, light.z)
  end
  if cave and hero then
    local parts, size = spot(self, self.world.player or {}, time)
    local px, py, pz = hero.x*16+8-cx, (hero.y or self:height(map,hero.x,hero.z,hero.floor))-cy, hero.z*16+8-cz
    draw(parts, px*2/3, py*2/3 + sin/inv/3, pz*2/3 + cos/inv/3, nil, size)
  end
  paint(true)
  self.shader:send("billboard", true)
  bind(nil,false,false,misty)
  side()
  local flat={0,0}
  self.shader:send("sprite",flat)
  local function billboard(pose,dx,dy,bz,jump,size,alpha,tone)
    local q=1-inv*(bz*cos+dy*sin)
    if pass=="none" or q<=near*inv or cos<=inv*bz then return end
    local scale=1/q
    size,tone=size or 1,tone or 1
    g.setColor(tone,tone,tone,alpha or 1)
    self.shader:send("offset", {dx,dy,bz})
    self.shader:send("sprite",{pose.height*size,jump})
    g.draw(pose.image,dx*scale,(bz*sin-dy*cos-jump)*scale,
      roll,scale*size/focal,scale*size/focal,pose.width/2,pose.height)
    self.shader:send("sprite",flat)
  end
  -- A mirror image is a surface in the room, unlike the one it shows.
  local function reflect(pose,dx,dy,rz,size,kind)
    if pass=="none" then return end
    local corners=Reflections.corners(pose.width*size*Reflections.width(kind,math.floor(time*30)),pose.height*size,sin,cos)
    for _,v in ipairs(corners) do for i=6,9 do v[i]=1 end; v[10],v[11],v[12]=0,0,0 end
    self.mirror=self.mirror or g.newMesh(meshFormat,6,"triangles","stream")
    self.mirror:setVertices(corners)
    self.mirror:setTexture(pose.image)
    self.shader:send("billboard",false)
    self.shader:send("offset",{dx,dy-kind.depth,rz-Reflections.back})
    g.setColor(1,1,1,1)
    -- It has the polygon ID of the ground, so no line is drawn where a bank
    -- covers it.
    if self.edges then self.shader:send("polygon",1) end
    g.draw(self.mirror)
    if self.edges then self.shader:send("polygon",0) end
    self.shader:send("billboard",true)
  end
  -- One picture of an effect that is drawn like people are.
  local function sheet(kind,at,dx,dy,bz)
    local pose=self.grass:frame(kind,at)
    if not pose.image then pose.image=createImage(pose,0,pose.rgba) end
    billboard(pose,dx,dy,bz,0)
  end
  local shade
  if photo then shade = shadowModel(self, Shadow.rest(photo.hour))
  else shade = shadowModel(self, self.shadow:at(time, os.date("*t").hour)) end
  local function actor(a, owner, home)
    if a.hidden or a.unseen or covered(a) then return end
    owner = owner or a
    if not a.emote then self.emotes[owner] = nil end
    local dx, dz = turned(a.x * 16 + 8 - cx, a.z * 16 + 8 - cz)
    if math.abs(dx) > math.max(160*reach*across, aside*16) or math.abs(dz) > math.max(176*reach*down, north*16) then return end
    -- y puts an actor in the air. floor only says which floor it walks on.
    local dy = (a.y or self:height(map, a.x, a.z, a.floor)) - cy
    local q = 1 - inv * (dz * cos + dy * sin)
    if q <= near * inv then return end
    local scale = 1 / q
    local sx, sy = dx * scale, (dz * sin - dy * cos) * scale
    local sprite = a.sprite
    if map == EcruteakGym.map and sprite == EcruteakGym.lit and EcruteakGym.isOut(self.world.player or {}, a.id) then
      sprite = EcruteakGym.out
    end
    sprite = Actors.sprite(self.world.player or {},sprite)
    if home and sprite == Trees.bare then sprite = Trees.sprite(self.world.player,home,owner) end
    if not sprite or Actors.doors[sprite] then return end
    -- MapObject_UpdateBillboardPosition adds six world units toward
    -- camera. Walking actors add half a unit, ladders use their own offset.
    local ladder=sprite==248 or sprite==249
    local bz=dz+6+(ladder and (a.dir=="down" and 6 or 0) or 0.5)
    local still=dy
    if a.surf then dy,bz=dy+swim+4,bz+4 end
    -- Ho-Oh and Lugia never stop gliding.
    local ticks=a.runTick or (sprite==425 or sprite==426) and time*30 or nil
    local look=a.look or type(owner)=="table" and owner.look or sprite
    local pose=a.picture and a:picture() or DSSprites.picture(look,a.dir,a.frame,a.runTick)
      or self.actors:image(sprite,a.dir,a.frame or 0,ticks,a.shiny)
    if not pose then return end
    if pose.feet then dy=dy-pose.height+pose.feet end
    if a.white then pose=PartnerBall.blank(pose) end
    local leanX,leanZ=Shadow.lean(sprite,a.dir)
    leanX,leanZ=leanX+(a.shiftX or 0),leanZ+(a.shiftZ or 0)
    local person=pass and {actor=a,index=type(owner)=="number" and owner or nil,sprite=sprite,dir=a.dir,
      image=pose.image,width=pose.width,height=pose.height,foot=0,
      x=cx+(dx+leanX)*south+(bz+leanZ)*east,y=dy-(a.drop or 0)+cy,z=cz+(bz+leanZ)*south-(dx+leanX)*east,
      jump=a.jump or 0,scale=(a.scale or 1)/focal,alpha=a.alpha or 1}
    if person then self.people[#self.people+1]=person end
    local mirror=Ground.mirrored(sprite) and Reflections.seen(self.world,map,a)
    if mirror then
      reflect(pose,dx+leanX,still-(a.jump or 0)/6-(a.large~=nil and 0.32 or 0),
        dz+(a.large~=nil and -0.5 or 0.5)+leanZ,a.scale or 1,mirror)
    end
    local spot=a~=owner and type(owner)=="table" and owner or a
    if not a.y and not a.surf and not self.grass:cover(map,a) and Ground.shade(sprite)
        and not self.ground:dark(map,spot) then
      -- src/field/field_shadow.c:325 and 351
      local offX,offZ=Shadow.offset(sprite,a.dir)
      -- src/field/fieldmap.c:597
      local above=1+0.25/lift
      draw(shade, a.x*16+8-cx-0.5+offX+liftX*above, dy-4+liftY*above, a.z*16+8-cz+1+offZ+liftZ*above)
    end
    -- A fishing rod takes the picture off the middle of the tile.
    local function show()
      billboard(pose,dx+leanX,dy-(a.drop or 0),bz+leanZ,a.jump or 0,a.scale,a.alpha)
      if self.ground:foam(map,spot) then sheet("foam",math.floor(time*30)%12,dx,dy,dz+8) end
      if a.emote and a.emote >= 1 and a.emote <= 14 then
        local state = self.emotes[owner]
        if not state or state.id ~= a.emote then
          state = {id=a.emote,start=time}
          self.emotes[owner] = state
        end
        if person then person.emote={id=a.emote,time=time-state.start,x=a.x*16+8,y=still+cy,z=a.z*16+8} end
        if pass=="none" then return end
        self.shader:send("offset", {dx, dy + 32, dz + 5})
        bind()
        bubble(self, a.emote, sx, sy, scale, time-state.start)
        bind(nil,false,false,misty)
      end
    end
    if not waiting then return show() end
    waiting[#waiting+1]=show
    g.setDepthMode("greater",false)
    self.shader:send("nearer",margin)
    billboard(pose,dx+leanX,dy-(a.drop or 0),bz+leanZ,a.jump or 0,a.scale,(a.alpha or 1)*dim,0)
    self.shader:send("nearer",0)
    g.setDepthMode("lequal",true)
  end
  for id, objects in pairs(visible) do
    for _, a in ipairs(objects) do
      if a.sprite==Trees.bare then
        self.ground:tree(map,a,Trees.sprite(self.world.player,id,a)==Trees.bare,time)
      end
      actor(a.walk or a, a, id)
    end
  end
  -- The hero and follower are temporary records for interpolation.
  -- Key their emote timers by cast index, and NPC timers by object.
  if not characters[2] then self.emotes[2] = nil end
  for i, a in ipairs(characters) do actor(a, i) end
  if waiting then
    self.shader:send("billboard", false)
    float()
    self.shader:send("billboard", true)
    bind(nil,false,false,misty)
    side()
    for _, show in ipairs(waiting) do show() end
  end
  self.grass:each(map,time,function(tx,tz,pose)
    -- Both grass billboards sit ten units toward the camera from the
    -- tile centre, just in front of the actor's feet.
    if not pose.image then pose.image=createImage(pose,0,pose.rgba) end
    local dx,dz=turned(tx*16+8-cx,tz*16+8-cz)
    billboard(pose,dx,self:height(map,tx,tz)-cy,dz+10,0)
  end)
  self.ground:each(map,time,function(what,at)
    if not what.sheet then return end
    local dx,dz=turned(what.x-cx,what.z-cz)
    sheet(what.sheet,at,dx,what.y-cy,dz)
  end)
  -- Glass, gusts and building shadows blend over visible surfaces. They
  -- must never cut holes in a later sprite or occlude each other.
  if #translucent>0 then
    self.shader:send("billboard",false)
    g.setDepthMode("lequal",false)
    table.sort(translucent,function(a,b) return a.depth<b.depth end)
    for _,part in ipairs(translucent) do if part.mesh then
      bind(part.material,true,part.split)
      self.shader:send("dissolve",part.share)
      side(part.material)
      self.shader:send("offset",part.offset)
      g.setColor(1,1,1,part.alpha)
      g.draw(part.mesh)
    end end
    self.shader:send("dissolve",0)
  end
  -- The flash spreads over the whole view. Testing its depth against the
  -- water would cut Lugia's ring in half. Leave the field's edge IDs intact.
  if flash then
    if self.targets then g.setCanvas(self.targets[1]) end
    g.setDepthMode()
    self.shader:send("billboard",false)
    self.shader:send("offset",flash.offset)
    for _,part in ipairs(flash.parts) do
      bind(part.material,true,false)
      side(part.material)
      g.setColor(1,1,1,part.alpha)
      g.draw(part.mesh)
    end
  end
  self.shader:send("farClip", far)
  self.shader:send("raster", false)
  g.pop()
  self:forget()
  if self.edges and pass~="none" then Shading.finish(g,self.edges,self.targets[1],kind,map,dark,nil,mist,crisp,depth,self.spanX,self.spanY) end
  self.over = {map=map,time=time}
  if not pass then self:overlay() end
end

return Scene
