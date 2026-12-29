-- Nimbasa Gym (zone 63) 3D coaster, switch pad and track arch renderer.
-- Loads player-supplied models and animations from a/1/0/7 (39 members,
-- IRBO OV 39 +0x16b8..+0x1930). Degrades safely when a/1/0/7 is absent in
-- older caches without altering progression timing.
local Nitro = require("src.core.game4.Nitro")
local Model = require("src.core.game4.title.Model")
local Materials = require("src.core.game4.title.Materials")
local Joints = require("src.core.game4.title.Joints")
local Coaster = require("src.core.game5.field.Coaster")

local CoasterView = {archive = "a/1/0/7", floorHeight = 32}
local floor, abs = math.floor, math.abs
local missing = "Missing or damaged coaster data. Please re-import Black."

-- Exact member byte lengths in IRBO a/1/0/7 (0..30 used for rendering;
-- 31..38 are auxiliary 8+24*N frame tables matching BCA0 [11..18] frame counts).
local bmdMembers = {[0] = 6672, [2] = 1948, [19] = 17388, [20] = 13024, [21] = 12132, [22] = 15120}
local btaMembers = {
  [1] = 228,
  [3] = 172, [4] = 172, [5] = 172, [6] = 172, [7] = 172, [8] = 172, [9] = 172, [10] = 172,
  [23] = 252, [24] = 252, [25] = 252, [26] = 252, [27] = 252, [28] = 252, [29] = 252, [30] = 252,
}
local bcaMembers = {
  [11] = {4052, 182}, [12] = {4800, 221}, [13] = {3652, 159}, [14] = {4064, 179},
  [15] = {6280, 287}, [16] = {7864, 360}, [17] = {5332, 224}, [18] = {5416, 228},
}

-- Verified from IRBO OV 39 (+0x15e0..+0x17b0, +0x16b8 stop frames).
-- Scene tile coordinates place each tile center at integer (x, y), so OV 39
-- grid-edge anchors (x.5, z.5) shift by -0.5 into Scene tile coordinates.
local trackVisuals = {
  [0] = {
    x = 22, y = 37,
    arch = 20, archBta = {[0] = 25, [1] = 26},
    padX = 29, padY = 33, padBta = {[0] = 3, [1] = 4},
    loops = {
      [0] = {bca = 13, stops = {[1] = 0, [0] = 40}},
      [1] = {bca = 14, stops = {[1] = 0, [2] = 65}},
    },
  },
  [1] = {
    x = 41, y = 38,
    arch = 21, archBta = {[0] = 27, [1] = 28},
    padX = 13, padY = 16, padBta = {[0] = 5, [1] = 6},
    loops = {
      [0] = {bca = 15, stops = {[4] = 0}},
      [1] = {bca = 16, stops = {[4] = 0, [3] = 124}},
    },
  },
  [2] = {
    x = 34, y = 6,
    arch = 22, archBta = {[0] = 29, [1] = 30},
    padX = 46, padY = 41, padBta = {[0] = 7, [1] = 8},
    loops = {
      [0] = {bca = 17, stops = {[6] = 0}},
      [1] = {bca = 18, stops = {[6] = 0, [5] = 126}},
    },
  },
  [3] = {
    x = 5, y = 37,
    arch = 19, archBta = {[0] = 23, [1] = 24},
    padX = 25, padY = 9, padBta = {[0] = 9, [1] = 10},
    loops = {
      [0] = {bca = 11, stops = {[8] = 0}},
      [1] = {bca = 12, stops = {[8] = 0, [7] = 138}},
    },
  },
}

-- Unequal visual completion durations for paired switch channels (index+4 pad,
-- index+8 rail arch) so both completion signals are exercised without premature unlock.
local padSwitchDuration = 6 / 60
local archSwitchDuration = 12 / 60

local function decode(field)
  local archive = field.cart:archive(CoasterView.archive)
  assert(archive and archive.count == 39, "invalid coaster archive")
  local out = {bmd = {}, bta = {}, bca = {}}
  for id, size in pairs(bmdMembers) do
    local bytes = archive.member(id)
    assert(#bytes == size, "invalid coaster model " .. id)
    local set = Nitro.textures(bytes)
    local model = Model.new(bytes, set)
    assert(#model:skin() > 0, "empty coaster model " .. id)
    out.bmd[id] = {bytes = bytes, set = set, bind = model.nodes[0].bind}
  end
  for id, size in pairs(btaMembers) do
    local bytes = archive.member(id)
    assert(#bytes == size, "invalid coaster texture anim " .. id)
    out.bta[id] = Materials.textureAnimation(bytes)
  end
  for id, spec in pairs(bcaMembers) do
    local bytes = archive.member(id)
    assert(#bytes == spec[1], "invalid coaster joint anim " .. id)
    local anim = Joints.new(bytes)
    assert(anim.frames == spec[2] and anim.count == 1, "unexpected coaster joint anim " .. id)
    out.bca[id] = anim
  end
  return out
end

function CoasterView.load(field)
  if not field then return nil, missing end
  if field.coasterResources ~= nil then
    if field.coasterResources then return field.coasterResources end
    return nil, missing
  end
  local ok, res = pcall(decode, field)
  field.coasterResources = ok and res or false
  if ok then
    CoasterView.bind(field)
    return res
  end
  return nil, missing
end

-- Attach paired switch completion callback only when visual assets are loaded.
-- Keeps tested headless/older-cache progression timing unchanged when absent.
function CoasterView.bind(field)
  if not field or field.coasterAnimDone then return end
  field.coasterAnimDone = function(animId)
    local pending = field.coasterSwitch
    local anim = field.coasterSwitchAnim
    if not pending or not anim or anim.pending ~= pending then return false end
    local elapsed = anim.elapsed or 0
    if animId == pending.a then return elapsed + 1e-8 >= padSwitchDuration end
    if animId == pending.b then return elapsed + 1e-8 >= archSwitchDuration end
    return false
  end
end

-- Advance visual clock for an active paired switch transition.
function CoasterView.stepSwitch(field, time)
  if not field then return end
  local pending = field.coasterSwitch
  if not pending then
    field.coasterSwitchAnim = nil
    return
  end
  local anim = field.coasterSwitchAnim
  if not anim or anim.pending ~= pending then
    field.coasterSwitchAnim = {pending = pending, start = time or 0, elapsed = 0}
  else
    anim.elapsed = math.max(anim.elapsed, (time or 0) - anim.start)
  end
end

function CoasterView.height()
  return CoasterView.floorHeight
end

-- Resolve the BCA0 frame along a track loop for an active ride or docked car.
local function rideFrame(res, ride, sw, time)
  local spec = trackVisuals[ride.track]
  local loop = spec and spec.loops[sw]
  local anim = loop and res.bca[loop.bca]
  if not anim then return nil end
  local startFrame = loop.stops[ride.from.id] or 0
  local endFrame = loop.stops[ride.to.id] or 0
  local total = anim.frames - 1
  local elapsed = time ~= nil and (time - (ride.start or 0)) or (ride.elapsed or 0)
  local t = ride.duration > 0 and math.max(0, math.min(1, elapsed / ride.duration)) or 1
  if ride.looped or startFrame == endFrame then
    return (startFrame + t * total) % anim.frames, anim, spec
  end
  -- Follow forward loop direction from startFrame around to endFrame.
  local span = endFrame > startFrame and (endFrame - startFrame) or (total - startFrame + endFrame)
  return (startFrame + t * span) % anim.frames, anim, spec
end

local function sampleCarWorld(res, anim, spec, frame)
  local m = anim:sample(floor(frame) % anim.frames, 0, res.bmd[0].bind)
  return spec.x + m[4] / 16, CoasterView.floorHeight + m[8], spec.y + m[12] / 16
end

-- Supply camera/hero coordinates and elevation for Scene.draw on zone 63.
-- At rest, returns platform height (32) with zero hero lift. Mid-ride, tracks
-- the real a/1/0/7 BCA0 car curve (or falls back to Coaster.ridePose).
function CoasterView.frame(field, p, playerX, playerY, time)
  CoasterView.stepSwitch(field, time)
  local ride = field and field.coasterRide
  if not ride then
    return playerX, playerY, CoasterView.floorHeight, 0
  end
  local res = CoasterView.load(field)
  if res then
    local sw = Coaster.switchState(p, ride.track)
    local fr, anim, spec = rideFrame(res, ride, sw, time)
    if fr then
      local cx, cy, cz = sampleCarWorld(res, anim, spec, fr)
      -- Seat the hero cleanly inside the moving 3D car body.
      return cx, cz, cy, 10
    end
  end
  local pose = Coaster.ridePose(field, time)
  if pose then
    return pose.x, pose.y, CoasterView.floorHeight + pose.lift, 10
  end
  return playerX, playerY, CoasterView.floorHeight, 0
end

local function dockedFrame(p, trackId, spec, sw, res)
  local loop = spec.loops[sw]
  local anim = loop and res.bca[loop.bca]
  if not anim then return 0, nil end
  -- Dock at the station matching the player's current platform if on this track.
  local bestFrame, bestDist
  for stationId, frame in pairs(loop.stops) do
    local sx, _, sz = sampleCarWorld(res, anim, spec, frame)
    local d = abs(sx - p.x) + abs(sz - p.y)
    if not bestDist or d < bestDist then bestFrame, bestDist = frame, d end
  end
  return bestFrame or 0, anim
end

-- Draw all 4 track switch arches, 4 floor switch pads, and 4 coaster cars
-- from verified a/1/0/7 assets.
function CoasterView.draw(scene, p, time, meshes, animate, drawModel)
  local field = scene.field
  CoasterView.stepSwitch(field, time)
  local res = CoasterView.load(field)
  if not res then return false end
  local cars = Coaster.cars(field, p)
  if not cars then return false end

  scene.coasterMeshes = scene.coasterMeshes or {}
  local cache = scene.coasterMeshes
  local function getMesh(key, bmdId, animObj)
    local parts = cache[key]
    if not parts then
      local asset = res.bmd[bmdId]
      parts = meshes(asset.bytes, asset.set, nil, animObj)
      cache[key] = parts
    end
    return parts
  end

  local pending = field.coasterSwitch
  local swAnim = field.coasterSwitchAnim
  local ride = field.coasterRide
  local y = CoasterView.floorHeight

  for _, info in ipairs(cars) do
    local id = info.track
    local spec = trackVisuals[id]
    local sw = info.switch
    -- During an active switch transition, show target texture once each channel completes.
    local padSw, archSw = sw, sw
    if pending and pending.index == id and swAnim then
      local targetSw = 1 - sw
      if (swAnim.elapsed or 0) >= padSwitchDuration * 0.5 then padSw = targetSw end
      if (swAnim.elapsed or 0) >= archSwitchDuration * 0.5 then archSw = targetSw end
    end

    -- 1. Track switch rail arch (BMD0 19..22 + BTA0 23..30)
    local archClip = res.bta[spec.archBta[archSw]]
    local archParts = getMesh("arch" .. id, spec.arch, archClip)
    animate(archParts, 0, archClip)
    drawModel(archParts, spec.x, y, spec.y)

    -- 2. Floor switch pad (BMD0 2 + BTA0 3..10)
    local padClip = res.bta[spec.padBta[padSw]]
    local padParts = getMesh("pad" .. id, 2, padClip)
    animate(padParts, 0, padClip)
    drawModel(padParts, spec.padX, y, spec.padY)

    -- 3. Coaster car (BMD0 0 + BCA0 11..18)
    local carFrame, carAnim
    if ride and ride.track == id then
      carFrame, carAnim = rideFrame(res, ride, sw, time)
    else
      carFrame, carAnim = dockedFrame(p, id, spec, sw, res)
    end
    if carAnim then
      local carParts = getMesh("car" .. id, 0, carAnim)
      animate(carParts, floor(carFrame) % carAnim.frames, carAnim)
      drawModel(carParts, spec.x, y, spec.y)
    end
  end
  return true
end

return CoasterView
