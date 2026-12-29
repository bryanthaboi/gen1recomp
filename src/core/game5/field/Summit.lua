-- Zone 213, script 426 selects scene 13 (Black, Zekrom) or 14 (White, Reshiram).
-- Overlay 203 +0x3f20 / +0x3f34 hold parameters, cues and objects.
local Binary = require("src.import.gen5.Binary")
local Model = require("src.core.game4.title.Model")
local Joints = require("src.core.game4.title.Joints")
local Materials = require("src.core.game4.title.Materials")
local Scenes = require("src.core.game5.Scenes")
local Scene3D = require("src.core.game5.field.Scene3D")
local Summit = {}
local rate = 30
local function missing(cart)
  return "Missing or damaged summit data. Please re-import "..(cart and cart.version=="white" and "White." or "Black.")
end

local function load(cart,id)
  local white=id==14
  local frames=white and 551 or 552
  local function file(member) return cart:member("a/1/6/0",member) end
  local camera = Binary.reader(file(white and 211 or 203))
  assert(camera.size==8+24*frames and camera.u32(0)==frames and camera.u32(4)==0x10100)
  for i=8,camera.size-4,4 do assert(math.floor(camera.u32(i)/8388608)%256~=255) end
  local function object(modelId,motion,count)
    local model,joints = Model.new(file(modelId)),Joints.new(file(motion))
    assert(joints.count==model.count and joints.frames==count and #model:skin()>0)
    return {model=model,joints=joints,meshes={}}
  end
  local base=white and 204 or 196
  local tower = object(base+2,base,551)
  tower.color = Materials.colorAnimation(file(base+1))
  tower.uv = Materials.textureAnimation(file(base+3))
  tower.pattern = Materials.texturePattern(file(base+4))
  assert(tower.color.frames==551 and tower.uv.frames==551 and tower.pattern.frames==551)
  -- Integer half-angle of 35 degrees, sine table index 193.
  local scene={camera=camera,frames=frames,focal=96/math.tan(193*math.pi/2048),
    objects={tower,object(base+6,base+5,frames)},
    windTick=white and 80 or 100,windId=white and 2046 or 2044,windGain=(white and 70 or 20)/127,
    windPitch=white and 1 or 2^(-1000/768),
    cryTick=white and 302 or 330,cryId=white and 2047 or 2045}
  if white then
    scene.brightness={{430,60,0,16},{490,60,16,-16}}
  else
    scene.fade={430,120}
  end
  return scene
end

function Summit.release(g)
  local scene = g.summit
  if not scene then return end
  g.summit,g.mode,g.since,g.duration = nil,scene.previous,scene.since,nil
  g.blackHold,g.reveal = scene.hold,scene.reveal
  Scene3D.release(scene)
  if scene.wind then g.audio:stopEffect(scene.windId) end
  if scene.cry and not scene.finished then g.audio:stopEffect(scene.cryId) end
end

function Summit.play(g,id,param)
  local expected=g.cart and g.cart.version=="white" and 14 or 13
  if id~=expected or param~=0 or g.summit then return nil,"Unexpected summit scene" end
  local ok,scene = pcall(load,g.cart,id)
  if not ok then return nil,missing(g.cart) end
  scene.started,scene.previous,scene.since = g.time,g.mode,g.since
  scene.hold,scene.reveal = g.blackHold,g.reveal
  g.summit,g.blackHold = scene,nil
  -- The opening fade comes from the descriptor, not the cue list.
  -- +0x1e0 reads bytes 78/79 via +0xf08 and doubles the 30 samples.
  Scenes.reveal(g,60)
  -- The camera, sound cues and fade share one half-speed sample clock.
  -- Use absolute deadlines so late updates never delay later cues.
  local function waitFor(tick)
    local left = scene.started+tick/rate-g.time
    if left>0 then Scenes.timed(g,"summit",left) end
    return not scene.error
  end
  if waitFor(scene.windTick) then
    scene.wind=true
    g.audio:effect(scene.windId,scene.windPitch,scene.windGain)
  end
  if not scene.error and waitFor(scene.cryTick) then
    scene.cry=true
    g.audio:effect(scene.cryId,2^(-500/768),1)
  end
  if not scene.error and waitFor(549) then
    g.audio:stopEffect(scene.windId)
    scene.wind=false
    scene.finished=waitFor(scene.frames)
  end
  Summit.release(g)
  if scene.error then return nil,scene.error end
  return true
end

function Summit.draw(g,index)
  local scene = g.summit
  if index==2 or not scene or scene.error then return end
  local elapsed=(g.time-scene.started)*rate
  local ok = Scene3D.draw(scene,index,elapsed)
  if not ok then
    -- Unwind from the waiting script on the next update, never mid-draw.
    scene.error,g.duration = missing(g.cart),0
  end
end

return Summit
