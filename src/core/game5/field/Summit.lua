-- Zone 213, script 426 entry 1 selects scene 13 on IRBO. Overlay 203
-- +0x3f20 points to parameters +0x33d4, cues +0x38a4 and objects +0x28e8.
local Binary = require("src.import.gen5.Binary")
local Model = require("src.core.game4.title.Model")
local Joints = require("src.core.game4.title.Joints")
local Materials = require("src.core.game4.title.Materials")
local Scenes = require("src.core.game5.Scenes")
local Scene3D = require("src.core.game5.field.Scene3D")
local Summit = {}
local frames,rate = 552,30
local missing = "Missing or damaged summit data. Please re-import Black."

local function load(cart)
  local function file(id) return cart:member("a/1/6/0",id) end
  local camera = Binary.reader(file(203))
  assert(camera.size==8+24*frames and camera.u32(0)==frames and camera.u32(4)==0x10100)
  for i=8,camera.size-4,4 do assert(math.floor(camera.u32(i)/8388608)%256~=255) end
  local function object(id,motion,count)
    local model,joints = Model.new(file(id)),Joints.new(file(motion))
    assert(joints.count==model.count and joints.frames==count and #model:skin()>0)
    return {model=model,joints=joints,meshes={}}
  end
  local tower = object(198,196,551)
  tower.color = Materials.colorAnimation(file(197))
  tower.uv = Materials.textureAnimation(file(199))
  tower.pattern = Materials.texturePattern(file(200))
  assert(tower.color.frames==551 and tower.uv.frames==551 and tower.pattern.frames==551)
  -- Integer half-angle of 35 degrees, sine table index 193.
  return {camera=camera,frames=frames,focal=96/math.tan(193*math.pi/2048),
    fade={430,120},objects={tower,object(202,201,552)}}
end

function Summit.release(g)
  local scene = g.summit
  if not scene then return end
  g.summit,g.mode,g.since,g.duration = nil,scene.previous,scene.since,nil
  g.blackHold,g.reveal = scene.hold,scene.reveal
  Scene3D.release(scene)
  if scene.wind then g.audio:stopEffect(2044) end
  if scene.cry and not scene.finished then g.audio:stopEffect(2045) end
end

function Summit.play(g,id,param)
  if id~=13 or param~=0 or g.summit then return nil,"Unexpected summit scene" end
  local ok,scene = pcall(load,g.cart)
  if not ok then return nil,missing end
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
  if waitFor(100) then
    scene.wind=true
    g.audio:effect(2044,2^(-1000/768),20/127)
  end
  if not scene.error and waitFor(330) then
    scene.cry=true
    g.audio:effect(2045,2^(-500/768),1)
  end
  if not scene.error and waitFor(549) then
    g.audio:stopEffect(2044)
    scene.wind=false
    scene.finished=waitFor(frames)
  end
  Summit.release(g)
  if scene.error then return nil,scene.error end
  return true
end

function Summit.draw(g,index)
  local scene = g.summit
  if index==2 or not scene or scene.error then return end
  local ok = Scene3D.draw(scene,index,(g.time-scene.started)*rate)
  if not ok then
    -- Unwind from the waiting script on the next update, never mid-draw.
    scene.error,g.duration = missing,0
  end
end

return Summit
