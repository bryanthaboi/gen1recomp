-- #316 entry 5 and #32 entry 12 use field effect 17. Its a/1/1/7 descriptor selects
-- a/1/1/5 members 103..106 and delays particle bank 57 by 56 samples.
local Model = require("src.core.game4.title.Model")
local Joints = require("src.core.game4.title.Joints")
local Materials = require("src.core.game4.title.Materials")
local Particles = require("src.core.game4.battle.Particles")
local Scenes = require("src.core.game5.Scenes")
local Scene3D = require("src.core.game5.field.Scene3D")
local RelicExit = {}
local rate = 30
local missing = "Missing or damaged departure data. Please re-import Black."

local function load(cart)
  local function file(id) return cart:member("a/1/1/5",id) end
  local obj = {model=Model.new(file(103)),joints=Joints.new(file(104)),meshes={},
    color=Materials.colorAnimation(file(105)),pattern=Materials.texturePattern(file(106))}
  assert(obj.model.count==obj.joints.count and obj.joints.frames==71)
  assert(obj.color.frames==71 and obj.pattern.frames==71)
  local set = Particles.decode(file(57))
  local e = set.emitters[0]
  assert(e.span==1 and e.life==35 and not set.emitters[1])
  local at = 56+e.offset
  local cloud = {set=set,e=e,at=at,untilFrame=at+e.life,
    origin={x=128+e.x*4096/172,y=96+e.y*4096/172}}
  -- Match the fixed projection of the other field cut-ins. The last
  -- particles continue after the model's three animation tracks end.
  return {objects={obj},eye={0,0,700},focal=1400,frames=obj.joints.frames,
    particles={clouds={cloud}},length=math.max(obj.joints.frames,cloud.untilFrame)}
end

function RelicExit.release(g)
  local scene = g.field.departure
  if not scene then return end
  g.field.departure,g.mode,g.since,g.duration = nil,scene.previous,scene.since,nil
  Scene3D.release(scene)
  for _,tex in pairs(scene.particles.clouds[1].set.textures) do
    if tex.image then tex.image:release() end
    for _,quad in pairs(tex.quads) do quad:release() end
  end
  scene.particles = nil
  if scene.cued and not scene.finished then g.audio:stopEffect(1650) end
end

function RelicExit.play(g,id)
  local field,p = g.field,g.player
  local pose = field:pose(p)
  local actor = field:zone(p.map).actors[id]
  local supported = p.map=="zone:158" and id==4 or p.map=="zone:16" and id==11
  if field.departure or not pose or not actor or actor.model~=97 or not supported then
    return nil,"Unexpected departure scene"
  end
  local ok,scene = pcall(load,g.cart)
  if not ok then return nil,missing end
  scene.id,scene.started,scene.previous,scene.since = id,g.time,g.mode,g.since
  -- Suppress just this sprite while drawing. The script owns the pose
  -- and hides the actor permanently only once the effect succeeds.
  field.departure = scene
  for tick=1,scene.length do
    local left = scene.started+tick/rate-g.time
    if left>1e-8 then Scenes.timed(g,"departure",left) end
    if scene.error then break end
    -- Overlay 21 +0x52820, cue list 17 at +0x52320.
    if tick==24 then
      scene.cued = true
      g.audio:effect(1650)
    end
  end
  scene.finished = not scene.error
  RelicExit.release(g)
  if scene.error then return nil,scene.error end
  return true
end

local function render(scene,tick)
  local lg = love.graphics
  if tick<scene.frames then
    lg.clear(false,false,true)
    assert(Scene3D.draw(scene,1,tick))
  end
  scene.particles.frame = tick
  Particles.draw(lg,scene.particles)
end

function RelicExit.draw(field,time)
  local scene = field.departure
  if not scene or scene.error then return end
  love.graphics.push("all")
  local ok = pcall(render,scene,math.floor((time-scene.started)*rate+1e-6))
  love.graphics.pop()
  if not ok then scene.error = missing end
end

return RelicExit
