-- League chamber, script 288 entry 1 +0x1a6. Overlay 203 scene 6 uses
-- parameters +0x3380, object tree +0x29dc and cue sheet +0x5488.
local Binary = require("src.import.gen5.Binary")
local Model = require("src.core.game4.title.Model")
local Joints = require("src.core.game4.title.Joints")
local Materials = require("src.core.game4.title.Materials")
local Scenes = require("src.core.game5.Scenes")
local Scene3D = require("src.core.game5.field.Scene3D")
local CastleRise = {}
local frames,rate = 1615,30
local missing = "Missing or damaged castle scene data. Please re-import Black."

local function load(cart)
  local function file(id) return cart:member("a/1/6/0",id) end
  local camera = Binary.reader(file(144))
  assert(camera.size==8+24*frames and camera.u32(0)==frames and camera.u32(4)==0x10100)
  for i=8,camera.size-4,4 do assert(math.floor(camera.u32(i)/8388608)%256~=255) end
  local function object(id)
    local model,joints = Model.new(file(id)),Joints.new(file(id-2))
    assert(joints.count==model.count and joints.frames==frames and #model:skin()>0)
    local obj = {model=model,joints=joints,meshes={}}
    if id==135 then
      -- Member 134 has a named material animation with zero channels.
      local r = Binary.reader(file(134))
      assert(r.size==92 and r.sub(0,4)=="BMA0" and r.u32(8)==92 and r.u32(16)==20
        and r.sub(20,4)=="MAT0" and r.u32(24)==72 and r.u32(48)==48
        and r.sub(68,4)=="M\0AM" and r.u16(72)==frames and r.u8(77)==0)
    else
      obj.color = Materials.colorAnimation(file(id-1))
      obj.uv = Materials.textureAnimation(file(id+1))
      assert(obj.color.frames==frames and obj.uv.frames==frames)
    end
    return obj
  end
  -- The 35-degree frustum has fixed-point near 410 and half-height
  -- 125. The two LCD offsets at +0x33a0 are signed, in the same units.
  return {camera=camera,frames=frames,focal=96*410/125,fade={1582,30},
    shifts={96+96*191/125,96-96*176/125},objects={object(135),object(138),object(142)}}
end

-- Camera sample, effect, optional volume and pitch. The audio service
-- assigns voices and uses each sequence's own stereo placement.
local effects = {
  {170,2017,127,-500},{180,2011,70,-500},{185,2017,127,-200},{190,2011,50,-700},
  {215,1885},{215,1416},{273,1885},{273,1416},{330,1885},{330,1416},
  {350,1885,100},{350,1416,100},{375,1885,100},{375,1416,100},
  {413,1885,100},{413,1416,100},{420,1885,100},{420,1416,100},
  {442,1885,70},{442,1416,70},{472,1885},{472,1416,80},
  {555,1416,80,-20},{565,1416,80},{580,1416,80,20},{585,1416,80,10},
  {608,1416,80,-10},{630,1416,80,20},{632,1416,80,10},{650,1416,80,-20},
  {671,1416,80,-5},{687,1416,80,5},{726,1416,80,10},{750,1416,80,-15},
  {785,1416,80},{819,1416,80,10},{827,1416,70,-10},{827,1416,70},
  {893,1416,70},{893,1416,70,20},
  {947,1753,127,-500},{966,1753,127,-500},{992,1753,127,-500},
  {1015,1753,127,-500},{1025,1753,110,-550},{1043,1753,127,-500},{1051,1753,80,-500},
  {1111,1682,70},{1195,1688},{1195,1944,100},{1210,1944,70},{1210,1944,70},
  {1230,1688},{1241,1944,100},{1264,1688},{1270,1944,100,150},{1286,1944,100,150},
  {1291,1944,80,150},{1296,1944,75,150},{1300,1944,80,150},{1310,1944,90,140},
  {1322,1944,100,150},{1355,1944,90,160},{1366,1944,80,150},
  {1388,1491},{1391,1491},{1395,1491},{1396,1491},{1398,1491},
  {1401,1491},{1403,1491},{1406,1491},{1408,1491},{1411,1491},
  {1412,1885,127,-500},{1473,1682,80},{1541,1682,50},{1541,1682,50},
}

function CastleRise.release(g)
  local scene = g.castleRise
  if not scene then return end
  g.castleRise,g.mode,g.since,g.duration = nil,scene.previous,scene.since,nil
  g.blackHold,g.reveal = scene.hold,scene.reveal
  Scene3D.release(scene)
  if not scene.finished then
    for id in pairs(scene.played) do g.audio:stopEffect(id) end
  end
  g.audio:stopMusic()
end

function CastleRise.play(g,id,param)
  if id~=6 or param~=0 or g.castleRise then return nil,"Unexpected castle scene" end
  local ok,scene = pcall(load,g.cart)
  if not ok then return nil,missing end
  scene.started,scene.previous,scene.since = g.time,g.mode,g.since
  scene.hold,scene.reveal,scene.played = g.blackHold,g.reveal,{}
  g.castleRise,g.blackHold = scene,nil
  Scenes.reveal(g,20)
  g.audio:play(1104,true)
  local function waitFor(tick)
    if scene.error then return false end
    local left = scene.started+tick/rate-g.time
    if left>1e-8 then Scenes.timed(g,"castleRise",left) end
    return not scene.error
  end
  for _,cue in ipairs(effects) do
    if not waitFor(cue[1]) then break end
    scene.played[cue[2]]=true
    g.audio:effect(cue[2],2^((cue[4] or 0)/768),(cue[3] or 127)/127)
  end
  if waitFor(1582) then
    g.audio:fadeMusic(0,30)
    scene.finished=waitFor(frames)
  end
  CastleRise.release(g)
  if scene.error then return nil,scene.error end
  return true
end

function CastleRise.draw(g,index)
  local scene = g.castleRise
  if not scene or scene.error then return end
  if not Scene3D.draw(scene,index,(g.time-scene.started)*rate) then
    scene.error,g.duration = missing,0
  end
end

return CastleRise
