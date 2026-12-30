-- Script 556 entry 3 plays scenes 11 and 9 (Black) or 12 and 10 (White)
-- separately, with field events between the two playback calls.
local Binary = require("src.import.gen5.Binary")
local Model = require("src.core.game4.title.Model")
local Joints = require("src.core.game4.title.Joints")
local Materials = require("src.core.game4.title.Materials")
local Scene3D = require("src.core.game5.field.Scene3D")
local Scenes = require("src.core.game5.Scenes")
local CastleDemo = {}
local function missing(cart)
  return "Missing or damaged castle scene data. Please re-import "..(cart and cart.version=="white" and "White." or "Black.")
end

local function cue(tick,id,volume,pitch)
  return {tick=tick,id=id,gain=volume/127,pitch=2^((pitch or 0)/768)}
end

-- Overlay 203 scenes 11 (Black, Zekrom, +0x3ef8) and 12 (White, Reshiram, +0x3f0c).
local function arrival(cart,white)
  local function file(id)
    local bytes=cart:member("a/1/6/0",id)
    assert(Binary.reader(bytes).u32(8)==#bytes)
    return bytes
  end
  local frames=1261
  local camera=Binary.reader(cart:member("a/1/6/0",white and 195 or 182))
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
  if white then
    return {
      frames=frames,camera=camera,music=1167,fadeMusic={1220,30},
      objects={object(184,183,nil,185,186),object(189,187,188),object(192,190,191,193,194)},
      brightness={{1110,10,0,-16},{1121,20,-16,0},{1220,30,0,-16}},
      cues={
        cue(155,1885,127,-200),cue(155,1521,110,-500),cue(155,1700,110,-1000),
        cue(207,1520,110,-500),cue(250,1520,110,-500),
        cue(267,2053,100),cue(272,2052,127),cue(281,2053,100),
        cue(289,2052,127),cue(297,2053,100),cue(306,2052,127),
        cue(317,1980,127,-200),cue(371,1435,110,-1000),
        cue(478,2052,100),cue(492,2053,100,200),cue(507,2052,100),
        cue(583,1982,110),cue(690,1885,110),cue(713,1981,120),
        cue(750,1976,110,-100),cue(807,1976,110,-500),cue(878,1984,110),
        cue(987,1907,110),cue(1000,1976,100,-200),cue(1005,1376,0),
      },
    }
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
  if id==11 or id==12 then scene=arrival(cart,id==12)
  else scene,err=require("src.core.game5.field.CastleNine").load(cart,id) end
  if not scene then return nil,err end
  -- All four scenes use a 28-degree frustum, near plane 410, half-height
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
  local first=g.cart and g.cart.version=="white" and 10 or 9
  if (id~=first and id~=first+2) or param~=0 or g.castleDemo then return nil,"Unexpected castle scene" end
  local ok,scene,err=pcall(load,g.cart,id)
  if not ok or not scene then
    return nil,err or missing(g.cart)
  end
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

function CastleDemo.draw(g,index)
  local scene=g.castleDemo
  if not scene or scene.error then return end
  local elapsed=(g.time-scene.started)*scene.rate
  if not Scene3D.draw(scene,index,elapsed) then
    scene.error,g.duration=missing(g.cart),0
  end
end

return CastleDemo
