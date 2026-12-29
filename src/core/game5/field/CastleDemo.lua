-- Castle entry, IRBO script 556 entry 3. The script selects scenes 11
-- and 9 separately, with field events between the two playback calls.
local Binary = require("src.import.gen5.Binary")
local Model = require("src.core.game4.title.Model")
local Joints = require("src.core.game4.title.Joints")
local Materials = require("src.core.game4.title.Materials")
local Scene3D = require("src.core.game5.field.Scene3D")
local Scenes = require("src.core.game5.Scenes")
local CastleDemo = {}
local missing = "Missing or damaged castle scene data. Please re-import Black."

local function cue(tick,id,volume,pitch)
  return {tick=tick,id=id,gain=volume/127,pitch=2^((pitch or 0)/768)}
end

-- Overlay 203 +0x3ef8: parameters +0x31dc, cues +0x4358, object
-- descriptors +0x297c. Each animation has one sample per camera frame.
local function eleven(cart)
  local function file(id)
    local bytes=cart:member("a/1/6/0",id)
    assert(Binary.reader(bytes).u32(8)==#bytes)
    return bytes
  end
  local frames=1261
  local camera=Binary.reader(cart:member("a/1/6/0",182))
  assert(camera.size==8+24*frames and camera.u32(0)==frames and camera.u32(4)==0x10100)
  for i=8,camera.size-4,4 do assert(math.floor(camera.u32(i)/8388608)%256~=255) end
  local function object(id,motion,color,uv,pattern)
    local model,joints=Model.new(file(id)),Joints.new(file(motion))
    assert(joints.count==model.count and joints.frames==frames and #model:skin()>0)
    local function clip(member,decode)
      if member then
        local track=decode(file(member))
        assert(track.frames==frames)
        return track
      end
    end
    return {model=model,joints=joints,meshes={},color=clip(color,Materials.colorAnimation),
      uv=clip(uv,Materials.textureAnimation),pattern=clip(pattern,Materials.texturePattern)}
  end
  return {
    frames=frames,camera=camera,music=1166,fadeMusic={1220,30},
    objects={object(172,171,nil,173,174),object(177,175,176),object(180,178,179,181)},
    brightness={{1110,10,0,-16},{1121,20,-16,0},{1220,30,0,-16}},
    cues={
      cue(155,1885,120,-200),cue(155,1521,100,-500),cue(155,1700,100,-1000),
      cue(207,1520,100,-500),cue(250,1520,100,-500),cue(298,1520,100,-800),
      cue(317,1980,127,-200),cue(371,1435,100,-1000),cue(583,1985,127),
      cue(686,1514,100),cue(686,1885,100),cue(713,1981,100),cue(750,1976,100,-100),
      cue(807,1976,105,-500),cue(878,2006,100),cue(987,1590,100),cue(1000,1976,70,-200),
    },
  }
end

local function load(cart,id)
  local scene,err
  if id==11 then scene=eleven(cart)
  else scene,err=require("src.core.game5.field.CastleNine").load(cart) end
  if not scene then return nil,err end
  -- Both scenes use a 28-degree frustum, near plane 410, half-height
  -- 102 and signed LCD offsets +149/-142. Flag 0x2087 doubles ticks.
  scene.focal=96*410/102
  scene.shifts={96+96*149/102,96-96*142/102}
  scene.id,scene.rate,scene.opening=id,30,60
  return scene
end

function CastleDemo.release(g)
  local scene=g.castleDemo
  if not scene then return end
  g.castleDemo,g.mode,g.since,g.duration=nil,scene.previous,scene.since,nil
  g.blackHold,g.reveal=scene.hold,scene.reveal
  Scene3D.release(scene)
  if not scene.finished then
    for id in pairs(scene.played) do g.audio:stopEffect(id) end
  end
  g.audio:stopMusic()
end

function CastleDemo.play(g,id,param)
  if (id~=11 and id~=9) or param~=0 or g.castleDemo then return nil,"Unexpected castle scene" end
  local ok,scene,err=pcall(load,g.cart,id)
  if not ok or not scene then return nil,err or missing end
  scene.started,scene.previous,scene.since=g.time,g.mode,g.since
  scene.hold,scene.reveal,scene.played=g.blackHold,g.reveal,{}
  g.castleDemo,g.blackHold=scene,nil
  Scenes.reveal(g,scene.opening)
  g.audio:play(scene.music,true)
  -- Keep simultaneous effects in descriptor order. Drop no cues when
  -- a single update passes several deadlines.
  local function waitFor(tick)
    if scene.error then return false end
    local left=scene.started+tick/scene.rate-g.time
    if left>1e-8 then Scenes.timed(g,"castleDemo",left) end
    return not scene.error
  end
  for _,c in ipairs(scene.cues) do
    if not waitFor(c.tick) then break end
    scene.played[c.id]=true
    g.audio:effect(c.id,c.pitch,c.gain)
  end
  if waitFor(scene.fadeMusic[1]) then
    g.audio:fadeMusic(0,scene.fadeMusic[2])
    scene.finished=waitFor(scene.frames)
  end
  CastleDemo.release(g)
  if scene.error then return nil,scene.error end
  return true
end

-- Type 10 cues hold their final brightness until the next cue. A
-- negative level darkens the scene, a positive level fades to white.
local function brightness(scene,elapsed)
  local level=0
  for _,c in ipairs(scene.brightness) do
    if elapsed<c[1] then break end
    local progress=math.min(1,(elapsed-c[1])/c[2])
    level=c[3]+(c[4]-c[3])*progress
  end
  return level
end

function CastleDemo.draw(g,index)
  local scene=g.castleDemo
  if not scene or scene.error then return end
  local elapsed=(g.time-scene.started)*scene.rate
  if not Scene3D.draw(scene,index,elapsed) then
    scene.error,g.duration=missing,0
    return
  end
  local level=brightness(scene,elapsed)
  if level~=0 then
    local lg=love.graphics
    local c=level>0 and 1 or 0
    lg.push("all")
    lg.setColor(c,c,c,math.floor(math.abs(level)+1e-6)/16)
    lg.rectangle("fill",index and 0 or 64,0,index and 256 or 128,192)
    lg.pop()
  end
end

return CastleDemo
