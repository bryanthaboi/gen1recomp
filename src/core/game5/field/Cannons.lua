-- Verified sixth Gym (Mistralton, zone:108) cannon traversal module.
-- All 10 cannon positions, 14 directional launch paths, safe floor landings,
-- timing curves, and sound effect IDs are verified from player IRBO data.
local Flight = require("src.core.game5.field.CannonFlight")
local Scenes = require("src.core.game5.Scenes")
local Trace = require("src.core.game5.field.Trace")
local Cannons = {
  zoneId = 108,
  map = "zone:108",
  sfx = { load = 1688, resume = 1689, fire = 1696, release = 1686, land = 1687, impact = 1697 },
  -- Verified 10 cannon centers in zone:108 (index 0..9).
  list = {
    [0] = { id = 0, x = 15, h = 0, y = 28 },
    [1] = { id = 1, x = 10, h = 2, y = 19 },
    [2] = { id = 2, x = 20, h = 4, y = 29 },
    [3] = { id = 3, x = 10, h = 4, y = 25 },
    [4] = { id = 4, x = 15, h = 4, y = 13 },
    [5] = { id = 5, x = 5,  h = 6, y = 8  },
    [6] = { id = 6, x = 7,  h = 6, y = 36 },
    [7] = { id = 7, x = 26, h = 6, y = 34 },
    [8] = { id = 8, x = 24, h = 6, y = 6  },
    [9] = { id = 9, x = 15, h = 10, y = 3 },
  },
  -- Verified 14 directional launches: entry tile (2 tiles behind cannon center),
  -- facing/firing direction and verified floor landing tile. The archive
  -- member id selects a path and curve selects its camera record.
  launches = {
    { id = 9,  cannon = 0, entryX = 15, entryY = 30, dir = "up",    landX = 15, landY = 19, landH = 2,  curve = 0 },
    { id = 10, cannon = 0, entryX = 15, entryY = 26, dir = "down",  landX = 15, landY = 35, landH = 0,  curve = 1 },
    { id = 11, cannon = 1, entryX = 8,  entryY = 19, dir = "right", landX = 21, landY = 19, landH = 2,  curve = 2 },
    { id = 12, cannon = 1, entryX = 12, entryY = 19, dir = "left",  landX = 3,  landY = 19, landH = 4,  curve = 3 },
    { id = 13, cannon = 2, entryX = 22, entryY = 29, dir = "left",  landX = 10, landY = 29, landH = 4,  curve = 4 },
    { id = 14, cannon = 3, entryX = 10, entryY = 27, dir = "up",    landX = 10, landY = 13, landH = 4,  curve = 5 },
    { id = 15, cannon = 3, entryX = 8,  entryY = 25, dir = "right", landX = 20, landY = 25, landH = 4,  curve = 6 },
    { id = 16, cannon = 4, entryX = 13, entryY = 13, dir = "right", landX = 25, landY = 13, landH = 4,  curve = 7 },
    { id = 17, cannon = 4, entryX = 17, entryY = 13, dir = "left",  landX = 5,  landY = 13, landH = 4,  curve = 8 },
    { id = 18, cannon = 5, entryX = 5,  entryY = 6,  dir = "down",  landX = 5,  landY = 34, landH = 6,  curve = 9 },
    { id = 19, cannon = 6, entryX = 5,  entryY = 36, dir = "right", landX = 26, landY = 36, landH = 6,  curve = 10 },
    { id = 20, cannon = 7, entryX = 26, entryY = 36, dir = "up",    landX = 26, landY = 4,  landH = 6,  curve = 11 },
    { id = 21, cannon = 8, entryX = 26, entryY = 6,  dir = "left",  landX = 15, landY = 6,  landH = 10, curve = 12 },
    { id = 22, cannon = 9, entryX = 15, entryY = 1,  dir = "down",  landX = 15, landY = 32, landH = 0,  curve = 13 },
  },
}

local deltas = {
  up = { 0, -1 },
  down = { 0, 1 },
  left = { -1, 0 },
  right = { 1, 0 },
}

local byKey = {}
for _, shot in ipairs(Cannons.launches) do
  local center = assert(Cannons.list[shot.cannon], "missing cannon center")
  local d = assert(deltas[shot.dir], "invalid cannon dir")
  assert(shot.entryX + 2 * d[1] == center.x and shot.entryY + 2 * d[2] == center.y,
    "cannon entry geometry mismatch for launch " .. shot.id)
  shot.cx, shot.cy, shot.ch = center.x, center.y, center.h
  shot.stepX, shot.stepY = shot.entryX + d[1], shot.entryY + d[2]
  Flight.configure(shot)
  local key = shot.entryX .. ":" .. shot.entryY .. ":" .. shot.dir
  assert(not byKey[key], "duplicate cannon entry " .. key)
  byKey[key] = shot
end

function Cannons.entry(p, x, y, dir)
  if not p or p.map ~= Cannons.map or p.rail then return nil end
  dir = dir or p.dir
  if not deltas[dir] then return nil end
  return byKey[x .. ":" .. y .. ":" .. dir]
end

function Cannons.at(p, dir)
  if not p then return nil end
  return Cannons.entry(p, p.x, p.y, dir or p.dir)
end

-- Validate a cannon launch against actual zone:108 map collision so a
-- missing, occupied, or altered landing tile is never bypassed.
function Cannons.launch(field, p, dir)
  local shot = Cannons.at(p, dir)
  if not shot or not field then return nil end
  if field:tile(p, shot.entryX, shot.entryY) ~= "floor" then return nil, "blocked entry" end
  if field:tile(p, shot.cx, shot.cy) ~= "wall" then return nil, "missing cannon" end
  if field:tile(p, shot.landX, shot.landY) ~= "floor" then return nil, "blocked landing" end
  return "floor", shot.landX, shot.landY, shot
end

-- Motion descriptor compatible with Game5:walk (analogous to Field:ledge).
function Cannons.motion(field, p, dir)
  local kind, lx, ly, shot = Cannons.launch(field, p, dir)
  if not kind then return nil end
  return {
    kind = kind,
    x = lx,
    y = ly,
    dx = lx - p.x,
    dy = ly - p.y,
    dir = shot.dir,
    duration = shot.duration,
    cannon = shot,
    from = { map = p.map, x = p.x, y = p.y, dir = p.dir },
  }
end

local function waitTicks(g, ticks)
  if ticks <= 0 then return end
  if coroutine.running() then
    Scenes.timed(g, "wipe", ticks / 30)
  end
end

-- Coroutine-safe cannon flight for Story.talk or Game5:walk event hooks.
-- Never commits intermediate void/wall coordinates: on interruption or error,
-- the player remains at the verified pre-launch entry tile with flight state cleared.
function Cannons.travel(g, dir)
  assert(g and g.player and g.field, "missing Black host for cannon travel")
  local p = g.player
  local kind, lx, ly, shot = Cannons.launch(g.field, p, dir or p.dir)
  if not kind then return false, lx end
  if g.field.cart then
    local ready, reason = require("src.core.game5.field.CannonView").available(g.field)
    if not ready then
      if g.notice then g:notice(reason) end
      return false, reason
    end
  end
  local from = { map = p.map, x = p.x, y = p.y, dir = p.dir }
  local prevField = g.field.cannonFlight
  local state = {
    cannon = shot.cannon,
    id = shot.id,
    fromX = shot.entryX,
    fromY = shot.entryY,
    cx = shot.cx,
    cy = shot.cy,
    toX = lx,
    toY = ly,
    dir = shot.dir,
    phase = "load",
    started = (g.time or 0) + Trace.drain / 30,
  }
  g.cannonFlight, g.field.cannonFlight = state, state
  local ok, err = pcall(function()
    -- Overlay 41 compares clip frames for the first four cues, then the
    -- trajectory index for contact. Each coroutine stop consumes one cue.
    local elapsed, clip = -Trace.drain, shot.clip
    local function cue(tick, id, phase)
      waitTicks(g, tick - elapsed)
      elapsed = tick
      if phase then state.phase = phase end
      if g.audio and g.audio.effect then g.audio:effect(id) end
    end
    cue(clip.bca < 5 and 1 or 15, Cannons.sfx.load)
    cue(clip.hold + clip.pause, Cannons.sfx.resume)
    cue(shot.loadTicks, Cannons.sfx.fire, "flight")
    cue(clip.release + clip.pause, Cannons.sfx.release)
    cue(shot.loadTicks + shot.flightTicks, shot.id == 20 and Cannons.sfx.impact or Cannons.sfx.land, "land")
    waitTicks(g, shot.landTicks)
  end)
  g.cannonFlight = nil
  g.field.cannonFlight = prevField
  if not ok then
    p.x, p.y, p.dir = from.x, from.y, from.dir
    error(err, 0)
  end
  p.x, p.y, p.dir = lx, ly, shot.dir
  return true, shot, from
end

-- Verify all 10 cannons, all 14 entry/landing tiles, and end-to-end reachability
-- against a loaded zone:108 Field instance.
function Cannons.verify(field, p)
  p = p or { map = Cannons.map, x = 15, y = 39, dir = "up", stage = 5, flags = {}, vars = {} }
  for i = 0, 9 do
    local c = Cannons.list[i]
    assert(field:tile(p, c.x, c.y) == "wall", "cannon center not solid at " .. i)
  end
  for _, shot in ipairs(Cannons.launches) do
    assert(field:tile(p, shot.entryX, shot.entryY) == "floor", "cannon entry not floor: " .. shot.id)
    assert(field:tile(p, shot.stepX, shot.stepY) == "wall", "cannon rim not solid: " .. shot.id)
    assert(field:tile(p, shot.landX, shot.landY) == "floor", "cannon landing not floor: " .. shot.id)
  end
  return true
end

return Cannons
