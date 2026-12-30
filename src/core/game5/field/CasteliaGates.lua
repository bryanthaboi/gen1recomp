-- Castelia Gym (zone 29) uses seven north-south honey-wall doorways marked
-- by model-0 actors (0..6, script 2000) and ten switch-driven barrier gates
-- (0..9) flanking them. Four of the fourteen pillar slots are baked static
-- poles; the other ten are driven by script #58 switches (vars 0x4000..0x4007).
local Binary = require("src.import.gen5.Binary")
local Maps = require("src.core.game5.field.Maps")

local CasteliaGates = {zone = 29, map = "zone:29"}
local floor, abs = math.floor, math.abs
local cache = setmetatable({}, {__mode = "k"})
local missing = "Missing or damaged Castelia Gym gate data."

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

local function parseInitEntry(cart, z)
  local r = Binary.reader(cart:member("a/0/5/7", z.init))
  for at = 0, 6 * 16, 6 do
    local kind = r.u16(at)
    if kind == 0 then break end
    if kind == 2 then return r.u16(at + 2) end
  end
  error("missing zone 29 init entry")
end

local function verifyInitVars(r, entryOffset)
  assert(r.u16(entryOffset) == 0x018f, "missing switch init opcode")
  for i = 0, 7 do
    assert(r.u16(entryOffset + 2 + i * 2) == 0x4000 + i, "unexpected switch variable")
  end
end

local function parseCameras(r, gateHelper)
  assert(r.u16(gateHelper) == 0x0004, "missing camera subroutine call")
  local camSub = gateHelper + 6 + r.s32(gateHelper + 2)
  assert(r.u16(gateHelper + 10) == 0x018d and r.u16(gateHelper + 12) == 0x8020,
    "missing gate animation opcode")
  assert(r.u16(camSub) == 0x013f and r.u16(camSub + 2) == 0x0141, "missing camera lock")
  local cameras = {}
  local pc = camSub + 4
  for gate = 0, 8 do
    assert(r.u16(pc) == 0x0009 and r.u16(pc + 2) == 0x8020, "missing gate comparison")
    assert(r.u16(pc + 4) == 0x0008 and r.u16(pc + 6) == gate, "unexpected gate id")
    assert(r.u16(pc + 8) == 0x0011 and r.u16(pc + 10) == 1, "missing equality check")
    assert(r.u16(pc + 12) == 0x001f and r.u8(pc + 14) == 0xff, "missing gate branch")
    local nextPc = pc + 19 + r.s32(pc + 15)
    local camAt = pc + 19
    assert(r.u16(camAt) == 0x0143, "missing gate camera move")
    cameras[gate] = {
      x = floor(r.s32(camAt + 10) / 65536),
      y = floor(r.s32(camAt + 18) / 65536),
    }
    assert(r.u16(camAt + 24) == 0x001e, "missing gate branch end")
    pc = nextPc
  end
  assert(r.u16(pc) == 0x0143, "missing final gate camera move")
  cameras[9] = {
    x = floor(r.s32(pc + 10) / 65536),
    y = floor(r.s32(pc + 18) / 65536),
  }
  assert(r.u16(pc + 24) == 0x0145 and r.u16(pc + 26) == 0x0005, "unterminated camera table")
  return cameras
end

local function parseSwitches(r, entries, z)
  local triggers = {}
  for _, t in ipairs(z.triggers) do
    if t.var >= 0x4000 and t.var <= 0x4007 then
      local sw = t.var - 0x4000
      assert(not triggers[sw] and t.value == 0, "duplicate or invalid switch trigger")
      triggers[sw] = t
    end
  end
  local switchByGate, switchGates = {}, {}
  local gateHelper
  for sw = 0, 7 do
    local t = assert(triggers[sw], "missing switch trigger " .. sw)
    local pc = assert(entries[t.script], "missing switch script")
    assert(r.u16(pc) == 0x002e, "missing script lock")
    pc = pc + 2
    assert(r.u16(pc) == 0x0028 and r.u16(pc + 2) == 0x8020 and r.u16(pc + 4) == sw,
      "missing switch index load")
    assert(r.u16(pc + 6) == 0x0004, "missing switch helper call")
    local swHelper = pc + 12 + r.s32(pc + 8)
    assert(r.u16(swHelper + 4) == 0x018c and r.u16(swHelper + 6) == 0x8020,
      "invalid switch helper")
    pc = pc + 12
    local list = {}
    while r.u16(pc) == 0x0028 and r.u16(pc + 2) == 0x8020 do
      local gate = r.u16(pc + 4)
      assert(gate < 10 and switchByGate[gate] == nil, "duplicate or invalid gate id")
      assert(r.u16(pc + 6) == 0x0004, "missing gate helper call")
      local dest = pc + 12 + r.s32(pc + 8)
      if gateHelper then assert(dest == gateHelper, "inconsistent gate helper")
      else gateHelper = dest end
      switchByGate[gate] = sw
      list[#list + 1] = gate
      pc = pc + 12
    end
    assert(#list > 0, "switch opens no gates")
    assert(r.u16(pc) == 0x0028 and r.u16(pc + 2) == 0x4000 + sw and r.u16(pc + 4) == 1,
      "missing switch variable commit")
    assert(r.u16(pc + 6) == 0x0030 and r.u16(pc + 8) == 0x002f and r.u16(pc + 10) == 0x0002,
      "unexpected switch script tail")
    switchGates[sw] = {
      id = sw, var = 0x4000 + sw, x = t.x, y = t.y, script = t.script, gates = list,
    }
  end
  for gate = 0, 9 do
    assert(switchByGate[gate] ~= nil, "missing gate " .. gate)
  end
  return switchByGate, switchGates, assert(gateHelper, "missing gate helper")
end

local function decode(field)
  local z = assert(field and field:zone(CasteliaGates.map), "missing zone 29")
  assert(z.id == CasteliaGates.zone and z.script and z.init, "invalid zone 29 header")
  local scriptReader = Binary.reader(field.cart:member("a/0/5/7", z.script))
  local entries = scriptEntries(scriptReader)
  verifyInitVars(scriptReader, assert(entries[parseInitEntry(field.cart, z)], "missing init body"))

  -- Each doorway actor sits on the single walkable tile of a north-south gap.
  local walls, byTile = {}, {}
  for id = 0, 6 do
    local actor = assert(z.actors[id], "missing doorway actor " .. id)
    assert(actor.model == 0 and actor.script == 2000, "unexpected doorway actor " .. id)
    local x, y = actor.x, actor.y
    assert(gridWalkable(field, z, x, y), "doorway center is not walkable")
    assert(not gridWalkable(field, z, x - 1, y) and not gridWalkable(field, z, x + 1, y),
      "doorway flanks must be solid")
    assert(gridWalkable(field, z, x, y - 1) and gridWalkable(field, z, x, y + 1),
      "doorway approaches must be walkable")
    local wall = {id = id, x = x, y = y, gates = {}, sides = {}, vars = {}}
    walls[id] = wall
    byTile[tileKey(x, y)] = wall
  end

  local switchByGate, switches, gateHelper = parseSwitches(scriptReader, entries, z)
  local cameras = parseCameras(scriptReader, gateHelper)
  local gates = {}
  for id = 0, 9 do
    local cam = cameras[id]
    local matched
    for wid = 0, 6 do
      local w = walls[wid]
      if abs(cam.x - w.x) == 2 and abs(cam.y - w.y) <= 1 then
        assert(not matched, "ambiguous doorway match for gate " .. id)
        matched = w
      end
    end
    assert(matched, "no doorway match for gate " .. id)
    local side = cam.x < matched.x and "left" or "right"
    assert(not matched.sides[side], "duplicate gate side on doorway " .. matched.id)
    local sw = switchByGate[id]
    local gate = {
      id = id,
      wall = matched.id,
      side = side,
      x = matched.x + (side == "left" and -2 or 2),
      y = matched.y,
      camera = {x = cam.x, y = cam.y},
      switch = sw,
      var = 0x4000 + sw,
    }
    gates[id] = gate
    matched.sides[side] = gate
    matched.gates[#matched.gates + 1] = gate
  end

  for id = 0, 6 do
    local wall = walls[id]
    table.sort(wall.gates, function(a, b) return a.side < b.side end)
    local seen = {}
    for _, gate in ipairs(wall.gates) do
      if not seen[gate.var] then
        seen[gate.var] = true
        wall.vars[#wall.vars + 1] = gate.var
      end
    end
  end

  return {walls = walls, gates = gates, switches = switches, byTile = byTile}
end

function CasteliaGates.load(field)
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

-- Hide the seven invisible doorway marker actors so they neither render
-- placeholder sprites nor block/dispatch script 2000 via objectAt.
function CasteliaGates.hidden(p, actor)
  return p ~= nil and p.map == CasteliaGates.map
    and actor ~= nil and actor.model == 0 and actor.script == 2000
    and actor.id ~= nil and actor.id >= 0 and actor.id <= 6
end

function CasteliaGates.gateOpen(p, gate)
  return gate ~= nil and (p and p.vars and p.vars[gate.var] or 0) == 1
end

function CasteliaGates.wallOpen(p, wall)
  if not wall then return true end
  for _, gate in ipairs(wall.gates) do
    if not CasteliaGates.gateOpen(p, gate) then return false end
  end
  return true
end

function CasteliaGates.wallAt(field, x, y)
  if type(x) ~= "number" or type(y) ~= "number" or x % 1 ~= 0 or y % 1 ~= 0 then return end
  local data = CasteliaGates.load(field)
  return data and data.byTile[tileKey(x, y)] or nil
end

function CasteliaGates.blocked(field, p, x, y)
  if not p or p.map ~= CasteliaGates.map then return false end
  if type(x) ~= "number" or type(y) ~= "number" or x % 1 ~= 0 or y % 1 ~= 0 then return false end
  local data = CasteliaGates.load(field)
  if not data then
    -- Fail closed on doorway markers if zone 29 script data is damaged.
    local z = field and field:zone(CasteliaGates.map)
    if z then
      for id = 0, 6 do
        local a = z.actors[id]
        if a and a.model == 0 and a.script == 2000 and a.x == x and a.y == y then
          return true
        end
      end
    end
    return false
  end
  local wall = data.byTile[tileKey(x, y)]
  return wall ~= nil and not CasteliaGates.wallOpen(p, wall)
end

-- Verify an adjacent single-tile step in zone 29 across either direction.
function CasteliaGates.canCross(field, p, fromX, fromY, toX, toY)
  if not p or p.map ~= CasteliaGates.map then return false end
  if type(fromX) ~= "number" or type(fromY) ~= "number"
      or type(toX) ~= "number" or type(toY) ~= "number" then return false end
  if fromX % 1 ~= 0 or fromY % 1 ~= 0 or toX % 1 ~= 0 or toY % 1 ~= 0 then return false end
  if abs(toX - fromX) + abs(toY - fromY) ~= 1 then return false end
  local z = field and field:zone(CasteliaGates.map)
  if not z or not gridWalkable(field, z, toX, toY) then return false end
  local data = CasteliaGates.load(field)
  if not data then return false end
  local dest = data.byTile[tileKey(toX, toY)]
  if dest then
    if fromX ~= dest.x or abs(fromY - dest.y) ~= 1 then return false end
    return CasteliaGates.wallOpen(p, dest)
  end
  local origin = data.byTile[tileKey(fromX, fromY)]
  if origin then
    if toX ~= origin.x or abs(toY - origin.y) ~= 1 then return false end
  end
  return true
end

function CasteliaGates.walls(field, p)
  if not p or p.map ~= CasteliaGates.map then return nil end
  local data = CasteliaGates.load(field)
  if not data then return nil end
  local out = {}
  for id = 0, 6 do
    local wall = data.walls[id]
    local open = CasteliaGates.wallOpen(p, wall)
    local list = {}
    for i, gate in ipairs(wall.gates) do
      list[i] = {
        id = gate.id, wall = gate.wall, side = gate.side,
        x = gate.x, y = gate.y,
        camera = {x = gate.camera.x, y = gate.camera.y},
        switch = gate.switch, var = gate.var,
        open = CasteliaGates.gateOpen(p, gate),
      }
    end
    out[#out + 1] = {
      id = wall.id, x = wall.x, y = wall.y,
      open = open, blocked = not open, gates = list,
    }
  end
  return out
end

function CasteliaGates.gates(field, p)
  if not p or p.map ~= CasteliaGates.map then return nil end
  local data = CasteliaGates.load(field)
  if not data then return nil end
  local out = {}
  for id = 0, 9 do
    local gate = data.gates[id]
    out[#out + 1] = {
      id = gate.id, wall = gate.wall, side = gate.side,
      x = gate.x, y = gate.y,
      camera = {x = gate.camera.x, y = gate.camera.y},
      switch = gate.switch, var = gate.var,
      open = CasteliaGates.gateOpen(p, gate),
    }
  end
  return out
end

return CasteliaGates
