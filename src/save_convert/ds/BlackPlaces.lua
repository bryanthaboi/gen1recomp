local Elevation = require("src.core.game5.field.Elevation")
local BlackPlaces = {}

local floor = math.floor
local HEADING = { up = 0, down = 1, left = 2, right = 3 }
local DIRS = { [0] = "up", "down", "left", "right" }
-- ARM9 0x0209dfa8
local ANGLES = { up = 0, down = 0x8000, left = 0x4000, right = 0xC000 }
-- ARM9 0x0209e050
local TURN = { up = 1, down = 3, left = 4, right = 2 }
local NEXT, ESCAPE, CONTINUE, EVENTS = 0x38, 0x54, 0x966, 0x27C
local WALK, BIKE, SURF = 0, 1, 2
-- Rooms that move with the player, and the sea floor.
local LOOSE = { [97] = true, [98] = true, [108] = true, [114] = true, [121] = true }
for zone = 241, 248 do LOOSE[zone] = true end

local function signed(value) return value >= 2147483648 and value - 4294967296 or value end
local function short(value) return value >= 32768 and value - 65536 or value end
local function fixed(value) return value % 4294967296 end

local function facing(angle)
  if angle > 0x2000 and angle < 0x6000 then return "left" end
  if angle >= 0x6000 and angle <= 0xA000 then return "down" end
  if angle > 0xA000 and angle < 0xE000 then return "right" end
  return "up"
end

local function height(ctx, p, upper)
  return Elevation.height(ctx.field, p, p.x, p.y, upper)
end

local function layer(ctx, p, level)
  p.upper = true
  local tile = ctx.field:tile(p, p.x, p.y)
  local up = height(ctx, p, true)
  p.upper = nil
  if tile ~= "floor" and tile ~= "grass" then return end
  if math.abs(up - level) < math.abs(height(ctx, p) - level) then p.upper = true end
end

-- ARM9 0x02014110 and 0x020141a8: a place on the grid, or one on a path.
local function located(v, at)
  local to = { zone = v:u16(at + 4), dir = DIRS[v:u16(at + 8)] or "down" }
  if v:u32(at + 12) == 1 then
    to.rail, to.x, to.y = v:u16(at + 16), v:u16(at + 22), short(v:u16(at + 20))
  else
    to.x, to.y = floor(signed(v:u32(at + 16)) / 65536), floor(signed(v:u32(at + 24)) / 65536)
    to.level = signed(v:u32(at + 20)) / 4096
  end
  return to
end

local function current(image)
  local v = image:chunk("PLACE")
  if image:chunk("EVENTS"):flag(EVENTS, CONTINUE) then
    local to = located(v, NEXT)
    to.mode = v:u8(0x9B)
    return to, true
  end
  local to = { zone = v:u16(0x80), dir = facing(v:u16(0x98)), mode = v:u8(0x9B) }
  if v:u8(0x92) == 1 then
    to.rail, to.x, to.y = v:u16(0x90), v:u16(0x96), short(v:u16(0x94))
  else
    to.x, to.y = floor(signed(v:u32(0x84)) / 65536), floor(signed(v:u32(0x8C)) / 65536)
    to.level = signed(v:u32(0x88)) / 4096
  end
  return to
end

local function put(v, at, zone, to, ctx, p)
  v:fill(at, 0x1C)
  v:put32(at, 1)
  v:put16(at + 4, zone)
  v:put16(at + 6, 0xFFFF)
  v:put16(at + 8, HEADING[to.dir])
  if to.rail then
    v:put32(at + 12, 1)
    v:put16(at + 16, to.rail)
    v:put8(at + 18, 1)
    v:put8(at + 19, TURN[to.dir])
    v:put16(at + 20, to.y % 65536)
    v:put16(at + 22, to.x)
  else
    v:put32(at + 16, to.x * 65536)
    v:put32(at + 20, fixed(floor(height(ctx, p, p.upper) * 4096 + 0.5)))
    v:put32(at + 24, to.y * 65536)
  end
end
local function escape(v, p, ctx)
  local zone = ctx.field:zone(p.map)
  local to = located(v, ESCAPE)
  local outside = zone and (zone.escape or zone.encounter) and not zone.matrix.owners
    and ctx.field:zone(ctx.field:mapName(to.zone))
  if not outside or to.rail then return end
  local best, near
  for i = 0, outside.warpCount - 1 do
    local warp = outside.warps[i]
    local far = math.abs(warp.x - to.x) + math.abs(warp.y - to.y)
    if not warp.rail and (not near or far < near) then best, near = i, far end
  end
  if best then ctx.services.escape = { zone = to.zone, anchor = best } end
end

function BlackPlaces.read(v, p, ctx)
  local to = current(ctx.image)
  p.map = ctx.field:mapName(to.zone)
  if not p.map then ctx.stop("PLACE", "map", to.zone) end
  p.x, p.y, p.dir, p.rail = to.x, to.y, to.dir, to.rail
  local season = v:u8(0x73)
  p.season = season < 4 and season + 1 or nil
  local point = v:u16(0x70)
  p.returnPoint = point >= 1 and point <= 17 and point or nil
  p.cycling = to.mode == BIKE or nil
  if to.mode == SURF then ctx.services.surf = p.map end
  if not p.rail and p.x >= 0 and p.y >= 0 then layer(ctx, p, to.level) end
  escape(v, p, ctx)
end

local function here(p, ctx)
  local id = ctx.field.ids[p.map]
  if not id or LOOSE[id] or p.liftHeight or ctx.services.dive or id == 137 and p.rail then ctx.stop("FIELD", "place", id) end
  return id
end

function BlackPlaces.still(image, p, ctx)
  local to, waiting = current(image)
  if waiting or ctx.field.ids[p.map] ~= to.zone or p.x ~= to.x or p.y ~= to.y or p.dir ~= to.dir or p.rail ~= to.rail
      or p.season ~= image:chunk("PLACE"):u8(0x73) + 1 then return false end
  local mode = p.cycling and BIKE or ctx.services.surf and SURF or WALK
  return mode == to.mode or mode == WALK and to.mode > SURF
end

function BlackPlaces.write(v, p, ctx)
  v:put16(0x70, p.returnPoint or 1)
  if ctx.still then return end
  local id = here(p, ctx)
  put(v, NEXT, id, p, ctx, p)
  put(v, 0, id, p, ctx, p)
  v:put8(0x73, (p.season or 1) - 1)
  v:put16(0x80, id)
  if p.rail then
    v:put16(0x90, p.rail)
    v:put8(0x92, 1)
    v:put8(0x93, TURN[p.dir])
    v:put16(0x94, p.y % 65536)
    v:put16(0x96, p.x)
  else
    v:put32(0x84, p.x * 65536 + 0x8000)
    v:put32(0x88, v:u32(NEXT + 20))
    v:put32(0x8C, p.y * 65536 + 0x8000)
    v:fill(0x90, 8)
  end
  v:put16(0x98, ANGLES[p.dir])
  v:put8(0x9B, p.cycling and BIKE or ctx.services.surf and SURF or WALK)
  local exit = ctx.services.escape
  local target = exit and ctx.field:warp(p, exit.zone, exit.anchor)
  if target and target.rail == nil then
    local there = setmetatable({ map = target.map, x = target.x, y = target.y }, { __index = { season = p.season,
      vars = p.vars, flags = p.flags, stage = p.stage } })
    put(v, ESCAPE, exit.zone, target, ctx, there)
  end
  ctx.image:chunk("ACTORS"):fill(0, 0x1400)
  ctx.image:chunk("SUBWAYRUN"):fill(0, 0x3C)
end

return BlackPlaces
