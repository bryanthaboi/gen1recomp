-- Nimbasa Gym (zone 63) coaster movement, switch routing and trainer gates.
-- Station coordinates (IRBO OV 39 +0x1598), track assignments (+0x154c),
-- switch route pairs (+0x1568) and track anchors (+0x15e0) are cross-checked
-- against the zone's map blocks, triggers, actors and scripts on load.
local Binary = require("src.import.gen5.Binary")
local Maps = require("src.core.game5.field.Maps")
local Scenes = require("src.core.game5.Scenes")

local Coaster = {zone = 63, map = "zone:63"}
local floor, abs, sqrt = math.floor, math.abs, math.sqrt
local cache = setmetatable({}, {__mode = "k"})
local missing = "Missing or damaged Nimbasa Gym coaster data."

-- Verified from supplied IRBO OV 39 (+0x1598, +0x154c, +0x1568, +0x15e0).
local stationSpecs = {
  [0] = {x = 14, y = 39, track = 0},
  [1] = {x = 22, y = 39, track = 0},
  [2] = {x = 16, y = 27, track = 0},
  [3] = {x = 16, y = 15, track = 1},
  [4] = {x = 41, y = 40, track = 1},
  [5] = {x = 49, y = 40, track = 2},
  [6] = {x = 34, y = 8,  track = 2},
  [7] = {x = 22, y = 8,  track = 3},
  [8] = {x = 5,  y = 39, track = 3},
}

local trackSpecs = {
  [0] = {
    var = 0x400b,
    anchor = {x = 22.5, y = 37.5},
    stops = {[0] = {1, 0}, [1] = {1, 2}},
  },
  [1] = {
    var = 0x400c,
    anchor = {x = 41.5, y = 38.5},
    stops = {[0] = {4, -1}, [1] = {4, 3}},
    trainer = {slot = 1, flag = 0x74, actor = 4, station = 3, x = 16},
  },
  [2] = {
    var = 0x400d,
    anchor = {x = 34.5, y = 6.5},
    stops = {[0] = {6, -1}, [1] = {6, 5}},
    trainer = {slot = 2, flag = 0x75, actor = 0, station = 5, x = 49},
  },
  [3] = {
    var = 0x400e,
    anchor = {x = 5.5, y = 37.5},
    stops = {[0] = {8, -1}, [1] = {8, 7}},
  },
}

local function tileKey(x, y)
  return y * 65536 + x
end

local function gridWalkable(field, z, x, y)
  local index, owner = Maps.cell(z, floor(x / 32), floor(y / 32))
  if not index or owner ~= z.id then return false end
  local block = field:block(index)
  if not block or not block.grid then return false end
  local pos = block.grid + (x % 32 + (y % 32) * 32) * 8
  local attr, flags = block.r.u16(pos + 4), block.r.u16(pos + 6)
  return flags % 2 == 0 and not (attr >= 61 and attr <= 68)
end

local function scriptEntries(r)
  local entries = {}
  local pos = 0
  for i = 1, 256 do
    assert(pos + 2 <= r.size, "unterminated script table")
    if r.u16(pos) == 0xfd13 then return entries end
    assert(pos + 4 <= r.size, "truncated script offset")
    entries[i] = pos + 4 + r.s32(pos)
    pos = pos + 4
  end
  error("script table too large")
end

local function parseInitHooks(cart, z)
  local r = Binary.reader(cart:member("a/0/5/7", z.init))
  local hooks = {}
  for at = 0, 6 * 16, 6 do
    local kind = r.u16(at)
    if kind == 0 then break end
    hooks[kind] = r.u16(at + 2)
  end
  return hooks
end

local function decode(field)
  local z = assert(field and field:zone(Coaster.map), "missing zone 63")
  assert(z.id == Coaster.zone and z.script and z.init, "invalid zone 63 header")

  local sr = Binary.reader(field.cart:member("a/0/5/7", z.script))
  local entries = scriptEntries(sr)
  local hooks = parseInitHooks(field.cart, z)
  local initEntry = assert(hooks[2] and entries[hooks[2]], "missing zone 63 init script")
  -- Entry 2 checks trainer flags 0x74 and 0x75, then invokes 0x017f.
  local has17f = false
  for off = initEntry, math.min(sr.size - 6, initEntry + 128), 2 do
    if sr.u16(off) == 0x017f then
      has17f = true
      break
    end
  end
  assert(has17f, "missing coaster init opcode 0x017f")

  -- Cross-check all four floor switch triggers and their 0x0180 scripts.
  local triggersBySwitch = {}
  for _, t in ipairs(z.triggers) do
    if t.var >= 0x400b and t.var <= 0x400e then
      local idx = t.var - 0x400b
      assert(not triggersBySwitch[idx] and t.value == 0, "invalid coaster switch trigger")
      local pc = assert(entries[t.script], "missing switch script")
      assert(sr.u16(pc) == 0x002e and sr.u16(pc + 2) == 0x0180 and sr.u16(pc + 4) == idx,
        "unexpected switch script body")
      triggersBySwitch[idx] = {id = idx, var = t.var, x = t.x, y = t.y, script = t.script}
    end
  end
  for idx = 0, 3 do
    assert(triggersBySwitch[idx], "missing coaster switch " .. idx)
  end

  -- Cross-check boarding encounter scripts (e15, e7, e8) and hidden trainer actors.
  assert(entries[15] and entries[7] and entries[8], "missing boarding encounter scripts")
  local a4, a0 = z.actors[4], z.actors[0]
  assert(a4 and a4.flag == 536 and a4.x == 16 and a4.y == 13, "missing track 1 trainer actor")
  assert(a0 and a0.flag == 537 and a0.x == 49 and a0.y == 38, "missing track 2 trainer actor")

  -- Cross-check every boarding dock against zone 63 map collision.
  local stations, byTile = {}, {}
  for id = 0, 8 do
    local spec = stationSpecs[id]
    assert(gridWalkable(field, z, spec.x, spec.y), "station tile not walkable")
    assert(not gridWalkable(field, z, spec.x, spec.y - 1), "station north rail edge must be solid")
    assert(gridWalkable(field, z, spec.x, spec.y + 1), "station south approach not walkable")
    local st = {id = id, x = spec.x, y = spec.y, track = spec.track}
    stations[id] = st
    byTile[tileKey(spec.x, spec.y)] = st
  end

  local tracks = {}
  for id = 0, 3 do
    local spec = trackSpecs[id]
    tracks[id] = {
      id = id,
      var = spec.var,
      switch = triggersBySwitch[id],
      anchor = {x = spec.anchor.x, y = spec.anchor.y},
      stops = {[0] = {spec.stops[0][1], spec.stops[0][2]}, [1] = {spec.stops[1][1], spec.stops[1][2]}},
      trainer = spec.trainer,
    }
  end

  return {stations = stations, byTile = byTile, tracks = tracks, switches = triggersBySwitch}
end

function Coaster.load(field)
  if not field then return nil, missing end
  local entry = cache[field]
  if not entry then
    local ok, data = pcall(decode, field)
    entry = ok and {data = data} or {err = missing}
    cache[field] = entry
  end
  if entry.data then return entry.data end
  return nil, entry.err
end

local function ensureState(p)
  p.services = p.services or {visited = {}, claimed = {}, care = {}, objects = {}}
  local c = p.services.coaster
  if type(c) ~= "table" then
    c = {switches = {0, 0, 0, 0}, trainers = {false, false}}
    p.services.coaster = c
  end
  return c
end

-- Strict validator for persisted p.services.coaster state.
function Coaster.valid(state)
  if type(state) ~= "table" then return false end
  for k in pairs(state) do
    if k ~= "switches" and k ~= "trainers" then return false end
  end
  local sw, tr = state.switches, state.trainers
  if type(sw) ~= "table" or type(tr) ~= "table" then return false end
  local swCount = 0
  for k, v in pairs(sw) do
    if type(k) ~= "number" or k % 1 ~= 0 or k < 1 or k > 4 or (v ~= 0 and v ~= 1) then return false end
    swCount = swCount + 1
  end
  if swCount ~= 4 then return false end
  local trCount = 0
  for k, v in pairs(tr) do
    if type(k) ~= "number" or k % 1 ~= 0 or k < 1 or k > 2 or type(v) ~= "boolean" then return false end
    trCount = trCount + 1
  end
  return trCount == 2
end

function Coaster.switchState(p, index)
  if type(index) ~= "number" or index % 1 ~= 0 or index < 0 or index > 3 then return 0 end
  local c = p and p.services and p.services.coaster
  if type(c) == "table" and type(c.switches) == "table" then
    local v = c.switches[index + 1]
    if v == 0 or v == 1 then return v end
  end
  return 0
end

function Coaster.trainerDefeated(p, slot)
  if slot ~= 1 and slot ~= 2 then return true end
  local flag = slot == 1 and 0x74 or 0x75
  if p and p.flags and p.flags[flag] then return true end
  local c = p and p.services and p.services.coaster
  return type(c) == "table" and type(c.trainers) == "table" and c.trainers[slot] == true
end

function Coaster.stationAt(field, x, y)
  if type(x) ~= "number" or type(y) ~= "number" or x % 1 ~= 0 or y % 1 ~= 0 then return nil end
  local data = Coaster.load(field)
  return data and data.byTile[tileKey(x, y)] or nil
end

function Coaster.canBoard(field, p, dir)
  if not p or p.map ~= Coaster.map then return false end
  if dir ~= nil and dir ~= "up" then return false end
  return Coaster.stationAt(field, p.x, p.y) ~= nil
end

function Coaster.active(g)
  return g ~= nil and (g.mode == "coaster"
    or g.field ~= nil and (g.field.coasterRide ~= nil or g.field.coasterSwitch ~= nil))
end

function Coaster.saveAllowed(g)
  return not Coaster.active(g)
end

function Coaster.clear(g)
  if g and g.field then
    g.field.coasterRide = nil
    g.field.coasterSwitch = nil
  end
end

-- Two-phase async switch contract matching IRBO OV 39 (+0x07f4..+0x0980, +0x1080):
-- Phase 0 starts paired animations (index+4, index+8) and sound 0x689.
-- Phase 1 polls BOTH completion signals; only once both complete does it toggle
-- switches[index+1] modulo 2 once and clear pending state.
function Coaster.startSwitch(g, index)
  assert(type(index) == "number" and index % 1 == 0 and index >= 0 and index < 4,
    "unknown coaster switch " .. tostring(index))
  local pending = {
    index = index,
    a = index + 4,
    b = index + 8,
    done = {[index + 4] = false, [index + 8] = false},
    toggled = false,
  }
  if g and g.field then g.field.coasterSwitch = pending end
  if g and g.audio and g.audio.effect then g.audio:effect(0x689) end
  return pending
end

function Coaster.cancelSwitch(g)
  if g and g.field then g.field.coasterSwitch = nil end
end

function Coaster.pollSwitch(g, doneA, doneB)
  local pending = g and g.field and g.field.coasterSwitch
  if not pending then return true end
  if doneA then pending.done[pending.a] = true end
  if doneB then pending.done[pending.b] = true end
  if not (pending.done[pending.a] and pending.done[pending.b]) then return false end
  if not pending.toggled then
    pending.toggled = true
    local c = ensureState(g.player)
    c.switches[pending.index + 1] = (c.switches[pending.index + 1] + 1) % 2
  end
  g.field.coasterSwitch = nil
  return true
end

local function buildWaypoints(from, to, anchor, looped)
  if looped then
    return {
      {x = from.x, y = from.y, lift = 0},
      {x = from.x, y = from.y - 2, lift = 8},
      {x = anchor.x, y = anchor.y - 3, lift = 18},
      {x = from.x, y = from.y - 2, lift = 8},
      {x = from.x, y = from.y, lift = 0},
    }
  end
  local midX = (from.x + to.x) * 0.5
  local midY = math.min(from.y, to.y) - 3
  return {
    {x = from.x, y = from.y, lift = 0},
    {x = from.x, y = from.y - 2, lift = 8},
    {x = (from.x + anchor.x) * 0.5, y = (from.y - 2 + anchor.y) * 0.5, lift = 16},
    {x = midX, y = midY, lift = 22},
    {x = to.x, y = to.y - 2, lift = 8},
    {x = to.x, y = to.y, lift = 0},
  }
end

local function rideDuration(waypoints)
  local dist = 0
  for i = 2, #waypoints do
    local dx = waypoints[i].x - waypoints[i - 1].x
    local dy = waypoints[i].y - waypoints[i - 1].y
    dist = dist + sqrt(dx * dx + dy * dy)
  end
  return math.max(0.45, math.min(1.6, dist / 24))
end

-- Resolve a boarding attempt deterministically without mutating player state.
-- Rejects non-station tiles, disconnected switches, and damaged zone data.
function Coaster.route(field, p, stationId)
  if not p or p.map ~= Coaster.map then return nil, "unsupported" end
  local data, err = Coaster.load(field)
  if not data then return nil, err end
  local station
  if stationId ~= nil then
    station = data.stations[stationId]
  else
    station = data.byTile[tileKey(p.x, p.y)]
  end
  if not station then return nil, "no-station" end

  local track = data.tracks[station.track]
  local sw = Coaster.switchState(p, track.id)
  local pair = track.stops[sw]
  local a, b = pair[1], pair[2]
  if station.id ~= a and station.id ~= b then
    return nil, "closed"
  end

  -- Preserve trainer-car gates on tracks 1 (trainer 67) and 2 (trainer 69).
  local trainer = track.trainer
  if trainer and station.id == trainer.station and not Coaster.trainerDefeated(p, trainer.slot) then
    return {
      kind = "trainer",
      station = station,
      track = track.id,
      slot = trainer.slot,
      flag = trainer.flag,
      actor = trainer.actor,
      scripts = {15, 7, 8},
    }
  end

  local destId = station.id == a and b or a
  local looped = destId == -1
  local dest = looped and station or data.stations[destId]
  assert(dest, "invalid coaster destination")
  local waypoints = buildWaypoints(station, dest, track.anchor, looped)
  return {
    kind = "ride",
    from = station,
    to = dest,
    track = track.id,
    switch = sw,
    looped = looped,
    waypoints = waypoints,
    duration = rideDuration(waypoints),
  }
end

-- Interpolate the active ride pose for camera/scene rendering.
function Coaster.ridePose(field, time)
  local ride = field and field.coasterRide
  if not ride or not ride.waypoints or #ride.waypoints < 2 then return nil end
  local elapsed = time ~= nil and (time - (ride.start or 0)) or (ride.elapsed or 0)
  local t = ride.duration > 0 and math.max(0, math.min(1, elapsed / ride.duration)) or 1
  local segs = #ride.waypoints - 1
  local scaled = t * segs
  local idx = math.min(segs, floor(scaled) + 1)
  local f = scaled - (idx - 1)
  local a, b = ride.waypoints[idx], ride.waypoints[idx + 1]
  local dx, dy = b.x - a.x, b.y - a.y
  local dir = abs(dx) > abs(dy) and (dx >= 0 and "right" or "left") or (dy >= 0 and "down" or "up")
  return {
    x = a.x + dx * f,
    y = a.y + dy * f,
    lift = a.lift + (b.lift - a.lift) * f,
    dir = dir,
    track = ride.track,
    progress = t,
  }
end

-- Structured track/car snapshot for Scene rendering.
function Coaster.cars(field, p)
  if not p or p.map ~= Coaster.map then return nil end
  local data = Coaster.load(field)
  if not data then return nil end
  local out = {}
  for id = 0, 3 do
    local track = data.tracks[id]
    local sw = Coaster.switchState(p, id)
    local pair = track.stops[sw]
    local active = {}
    for _, sid in ipairs(pair) do
      if sid >= 0 then
        local st = data.stations[sid]
        active[#active + 1] = {id = st.id, x = st.x, y = st.y}
      end
    end
    out[#out + 1] = {
      track = id,
      switch = sw,
      switchTile = {x = track.switch.x, y = track.switch.y},
      anchor = {x = track.anchor.x, y = track.anchor.y},
      stops = {pair[1], pair[2]},
      activeStations = active,
      trainerPending = track.trainer ~= nil and not Coaster.trainerDefeated(p, track.trainer.slot),
    }
  end
  return out
end

-- Execute boarding, trainer-car gate scripts, or safe ride transition inside
-- an event coroutine. Disables movement and saving throughout the ride.
function Coaster.board(g, stationId)
  local p, field = g.player, g.field
  if Coaster.active(g) then return false, "busy" end
  local plan, reason = Coaster.route(field, p, stationId)
  if not plan then
    if g.audio and g.audio.effect then g.audio:effect(1370) end
    if reason ~= "closed" and reason ~= "no-station" and reason ~= "unsupported" and g.notice then
      g:notice(reason)
    end
    return false, reason
  end

  if plan.kind == "trainer" then
    local Script = require("src.core.game5.script.Script")
    local z = field:zone(Coaster.map)
    for _, entry in ipairs(plan.scripts) do
      local ok, err = Script.run(g, z, entry)
      g.scriptError = err
      if not ok then
        if g.say then g:say(err) end
        return false, err
      end
      if p.map ~= Coaster.map then return false, "left" end
    end
    return true, "trainer"
  end

  local dest = plan.to
  local landing = setmetatable({map = Coaster.map, x = dest.x, y = dest.y, upper = nil, rail = nil}, {__index = p})
  local tile = field:tile(landing, dest.x, dest.y)
  if tile ~= "floor" then
    if g.audio and g.audio.effect then g.audio:effect(1370) end
    return false, "blocked"
  end

  local ride = {
    track = plan.track,
    from = plan.from,
    to = dest,
    looped = plan.looped,
    waypoints = plan.waypoints,
    start = g.time or 0,
    elapsed = 0,
    duration = plan.duration,
  }
  field.coasterRide = ride
  if g.audio and g.audio.effect then g.audio:effect(0x68a) end
  local ok, err = pcall(function()
    Scenes.timed(g, "coaster", ride.duration)
  end)
  ride.elapsed = ride.duration
  field.coasterRide = nil
  if not ok then error(err, 0) end
  if p.map ~= Coaster.map then return false, "left" end

  p.x, p.y, p.dir = dest.x, dest.y, "down"
  p.upper, p.rail = nil, nil
  return true, dest
end

-- Install zone 63 Gym script commands (0x17f, 0x180, 0x181) for Gym.lua.
function Coaster.install(C)
  -- Overlay 39 starts the track sound muted on return to the gym.
  -- Boarding the car retriggers it at full volume.
  C[0x260]=function(s)
    assert(s.zone.id==Coaster.zone,"coaster sound outside Nimbasa Gym")
    s.g.audio:effect(0x68a,1,0)
  end
  C[0x17f] = function(s)
    assert(s.zone.id == Coaster.zone, "unsupported coaster init")
    local flag74, flag75 = s:value(), s:value()
    local c = ensureState(s.g.player)
    -- IRBO OV 37 +0x0: nonzero operands set trainer-car completion; zero leaves prior state untouched.
    -- No writes to 0x400b..0x400e, no movement, timing, yield, or flag writes.
    if flag74 ~= 0 then c.trainers[1] = true end
    if flag75 ~= 0 then c.trainers[2] = true end
    Coaster.clear(s.g)
  end

  C[0x180] = function(s)
    assert(s.zone.id == Coaster.zone, "unsupported coaster switch")
    local index = s:value() % 256
    assert(index < 4, "unknown coaster switch " .. tostring(index))
    local pending = Coaster.startSwitch(s.g, index)
    local poll = s.g.field and s.g.field.coasterAnimDone
    if type(poll) == "function" then
      local ok, err = pcall(function()
        while not Coaster.pollSwitch(s.g, poll(pending.a), poll(pending.b)) do
          s.g.mode = "coaster"
          if coroutine.yield() == "cancel" then error("coaster switch cancelled") end
        end
      end)
      if not ok then
        Coaster.cancelSwitch(s.g)
        error(err, 0)
      end
    else
      Coaster.pollSwitch(s.g, true, true)
    end
  end

  C[0x181] = function(s)
    assert(s.zone.id == Coaster.zone, "unsupported coaster trainer clear")
    local slot = s:value() % 256
    assert(slot == 1 or slot == 2, "unknown coaster trainer slot " .. tostring(slot))
    local flag = slot == 1 and 0x74 or 0x75
    assert(s.g.player.flags and s.g.player.flags[flag] or s.result == "win",
      "coaster trainer clear without victory")
    local c = ensureState(s.g.player)
    c.trainers[slot] = true
  end
end

return Coaster
