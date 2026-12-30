local D = require("DSOps")
local DS = require("src.box.DS")
local DSSave = require("src.save_convert.ds.DSSave")
local Copy = require("src.mods.Merge").deepCopy
local Ops = require("Ops")

local M = {}
local CELL = 16
local COLOR = {
  wall = { 33, 38, 56 }, floor = { 140, 133, 112 }, grass = { 64, 140, 77 },
  water = { 51, 107, 184 }, person = { 191, 128, 217 },
}
M.legend = { { COLOR.floor, "floor", true }, { COLOR.grass, "tall grass", true }, { COLOR.water, "water", true },
  { COLOR.person, "someone there", true } }

local Four, Five = {}, {}
local function rules(S) return D.gen4(S) and Four or Five end

function Four.world(S)
  if not S._dsMapWorld then S._dsMapWorld = require("src.core.game4.World").new(D.game(S).cart) end
  if S._dsMapRevision ~= S.revision then
    S._dsMapRevision = S.revision
    local save = Copy(S.save)
    S._dsMapWorld:setPlayer(save)
    S._dsMapWorld:reshape("saved")
  end
  return S._dsMapWorld
end

function Four.list(S)
  local out, times, maps = {}, {}, require("src.core.game4.Maps")
  for id, row in pairs(maps) do
    if type(id) == "number" then times[row.name] = (times[row.name] or 0) + 1 end
  end
  for id, row in pairs(maps) do
    if type(id) == "number" and Four.world(S):bounds(id) then
      local place = DS.plain(DS.place(S.version, row.section) or "")
      local inside = times[row.name] > 1 and place:find("%w") and not row.name:find(place, 1, true)
      out[#out + 1] = { id = id, name = inside and place .. ", " .. row.name or row.name, outdoor = not row.indoors }
    end
  end
  return out
end

function Four.bounds(S, id) return Four.world(S):bounds(id) end

function Four.tiles(S, id)
  local world = Four.world(S)
  local people = {}
  for _, object in ipairs(world:objects(id)) do people[object.x .. ":" .. object.z] = true end
  return function(x, z)
    local cell = world:cell(id, x, z)
    local tile = cell and cell.map == id and world:tile(id, x, z)
    if not tile or tile >= 0x8000 then return "wall" end
    if people[x .. ":" .. z] then return "person" end
    local kind = tile % 256
    if world.water[kind] then return "water" end
    return (kind == 2 or kind == 3) and "grass" or "floor"
  end
end

function Four.warps(S, id)
  local out = {}
  for i, warp in ipairs(Four.world(S):warps(id)) do
    out[i] = { x = warp.x, y = warp.z, to = warp.map, anchor = warp.anchor + 1 }
  end
  return out
end

function Four.player(S) return S.save.map, S.save.x, S.save.z end

function Four.place(S, save, id, x, z)
  local world = Four.world(S)
  local up = nil
  if id == 135 then up = z <= 18 end
  local y = id ~= 135 and world:height(id, x, z) or nil
  if not world:canStand(id, x, z, up, { y = y }) then return nil, "Nobody can stand there." end
  if save.map ~= id then save.previousMap = save.map end
  save.map, save.x, save.z, save.y, save.dir = id, x, z, y, "down"
  save.liftUp, save.travel, save.actors = up, nil, nil
  return true
end

function Four.healAt(S, id)
  for number, spawn in ipairs(require("src.core.game4.field.Spawns")) do
    if spawn.blackout and (spawn.center.map == id or spawn.land.map == id) then return number end
  end
end

function Four.heal(S)
  local spawn = require("src.core.game4.field.Spawns")[S.save.spawn or 1]
  return spawn and spawn.center.map
end

function Four.setHeal(save, number) save.spawn = number end

local function field(S) return D.game(S).field end

local function visit(save, map, x, y)
  local at = { map = map, x = x, y = y, dir = "down" }
  for _, key in ipairs({ "stage", "flags", "vars", "season", "postgame", "townMap", "potionGift" }) do at[key] = save[key] end
  at.services = save.services and setmetatable({ surf = false, dive = false }, { __index = save.services }) or nil
  return at
end

function Five.list(S)
  local out, f = {}, field(S)
  for id = 0, f.zoneCount - 1 do
    local map = f:mapName(id)
    local ok, zone = pcall(f.zone, f, map)
    if ok and zone and not f:isRailMap(map) and Five.floor(S, id) then
      local outdoor = zone.matrix.owners ~= nil
      local name = DS.plain(DS.place(S.version, zone.place) or "")
      out[#out + 1] = { id = id, name = name, tail = outdoor and "" or ", inside", outdoor = outdoor }
    end
  end
  return out
end

function Five.bounds(S, id)
  local f = field(S)
  local map = f:mapName(id)
  local zone, at = f:zone(map), visit(S.save, map)
  local room = f:room(at)
  local block = room and f:block(room)
  if block then
    if block.grid then return 0, 0, block.width, block.height end
    return
  end
  local left, top, right, bottom
  for cy = 0, zone.matrix.height - 1 do
    for cx = 0, zone.matrix.width - 1 do
      local index, owner = f:cell(at, cx, cy)
      local part = index and owner == id and f:block(index)
      if part and part.grid then
        left, right = math.min(left or cx, cx), math.max(right or cx, cx)
        top, bottom = math.min(top or cy, cy), math.max(bottom or cy, cy)
      end
    end
  end
  if left then return left * 32, top * 32, (right + 1) * 32, (bottom + 1) * 32 end
end

function Five.tiles(S, id)
  local f = field(S)
  local at = visit(S.save, f:mapName(id))
  return function(x, y)
    local attr, flags = f:surface(at, x, y)
    if not flags then return "wall" end
    if flags % 4 == 2 and attr ~= 64 then return "water" end
    if flags % 2 == 1 or attr >= 61 and attr <= 68 then return "wall" end
    if f:objectAt(at, x, y) then return "person" end
    return (attr == 4 or attr == 6) and "grass" or "floor"
  end
end

function Five.floor(S, id)
  local left, top, right, bottom = Five.bounds(S, id)
  if not left then return false end
  local kind = Five.tiles(S, id)
  for y = top, bottom - 1 do
    for x = left, right - 1 do
      local here = kind(x, y)
      if here == "floor" or here == "grass" then return true end
    end
  end
  return false
end

function Five.warps(S, id)
  local zone, out = field(S):zone(field(S):mapName(id)), {}
  for i = 0, zone.warpCount - 1 do
    local warp = zone.warps[i]
    if not warp.rail then
      for y = warp.y, warp.y + math.max(1, warp.height) - 1 do
        for x = warp.x, warp.x + math.max(1, warp.width) - 1 do
          out[#out + 1] = { x = x, y = y, to = warp.zone, anchor = warp.anchor }
        end
      end
    end
  end
  return out
end

function Five.player(S)
  if S.save.rail then return nil end
  return field(S).ids[S.save.map], S.save.x, S.save.y
end

function Five.place(S, save, id, x, y)
  local f = field(S)
  if (save.stage or 0) < 5 then return nil, "Finish the start of the story first." end
  local map = f:mapName(id)
  local tile = f:tile(visit(save, map, x, y), x, y)
  if tile ~= "floor" and tile ~= "grass" then return nil, "Nobody can stand there." end
  if save.map ~= map then require("src.core.game5.script.Script").resetLocal(save, f:zone(map)) end
  save.map, save.x, save.y, save.dir = map, x, y, "down"
  save.rail, save.upper, save.liftHeight = nil, nil, nil
  if save.services then save.services.surf, save.services.dive = nil, nil end
  return true
end

function Five.healAt(S, id)
  local Points = require("src.core.game5.field.ReturnPoints")
  local inside = Points.forZone(id)
  if inside then return inside end
  for number = 1, 17 do
    if Points.exterior({ returnPoint = number }) == id then
      for zone = 0, field(S).zoneCount - 1 do if Points.forZone(zone) == number then return number end end
    end
  end
end

function Five.heal(S)
  local spot = require("src.core.game5.field.ReturnPoints").blackout(field(S), S.save)
  return spot and field(S).ids[spot.map]
end

function Five.setHeal(save, number) save.returnPoint = number end

function M.list(S)
  if S._dsMaps then return S._dsMaps end
  local rows = rules(S).list(S)
  for _, row in ipairs(rows) do row.label = (row.name:find("^%w") and row.name or "Map") .. " (" .. row.id .. ")" .. (row.tail or "") end
  table.sort(rows, function(a, b)
    if a.name ~= b.name then return a.name < b.name end
    return a.id < b.id
  end)
  rows.byLabel, rows.byId, rows.labels = {}, {}, {}
  for i, row in ipairs(rows) do rows.byLabel[row.label], rows.byId[row.id], rows.labels[i] = row, row, row.label end
  S._dsMaps = rows
  return rows
end

function M.ids(S) return M.list(S).labels end

local function corner(S, id)
  local left, top = rules(S).bounds(S, id)
  return left or 0, top or 0
end

function M.player(S)
  local id, x, y = rules(S).player(S)
  local row = id and M.list(S).byId[id]
  if not row then return nil end
  local left, top = corner(S, id)
  return row.label, x - left, y - top
end

function M.ready(S)
  if not (S.mapId and M.list(S).byLabel[S.mapId]) then S.mapId = M.player(S) or M.ids(S)[1] end
end

local STEPS = { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }

local function empties(map, kinds)
  local w, h, seen = map.widthCells, map.heightCells, {}
  local used = {}
  for _, warp in ipairs(map.def.warps) do
    used[warp.y * w + warp.x] = true
    for _, step in ipairs(STEPS) do used[(warp.y + step[2]) * w + warp.x + step[1]] = true end
  end
  for start = 0, w * h - 1 do
    if kinds[start] ~= "wall" and not seen[start] then
      local region, edge, kept = { start }, false, false
      seen[start] = true
      local at = 1
      while region[at] do
        local cell = region[at]
        local x, y = cell % w, math.floor(cell / w)
        edge = edge or x == 0 or y == 0 or x == w - 1 or y == h - 1
        kept = kept or used[cell] or kinds[cell] == "person"
        for _, step in ipairs(STEPS) do
          local nx, ny = x + step[1], y + step[2]
          local near = ny * w + nx
          if nx >= 0 and ny >= 0 and nx < w and ny < h and kinds[near] ~= "wall" and not seen[near] then
            seen[near] = true
            region[#region + 1] = near
          end
        end
        at = at + 1
      end
      if edge and not kept then for _, cell in ipairs(region) do kinds[cell] = "wall" end end
    end
  end
end

local function picture(map, tileAt)
  local data = love.image.newImageData(map.widthCells, map.heightCells)
  for y = 0, map.heightCells - 1 do
    for x = 0, map.widthCells - 1 do
      local color, shade = COLOR[tileAt(x, y)], (x + y) % 2 == 0 and 1 or 0.93
      shade = shade / 255
      data:setPixel(x, y, color[1] * shade, color[2] * shade, color[3] * shade, 1)
    end
  end
  local image = love.graphics.newImage(data)
  image:setFilter("nearest", "nearest")
  return image
end

function M.preview(S)
  local row = M.list(S).byLabel[S.mapId]
  if not row then return false, "unknown map" end
  local seen = S._dsMapView
  if seen and seen.label == S.mapId and seen.revision == S.revision then return true, seen.map end
  local set = rules(S)
  local left, top, right, bottom = set.bounds(S, row.id)
  if not left then return false, "no walking grid" end
  local tiles = set.tiles(S, row.id)
  local map = { id = S.mapId, outdoor = row.outdoor, widthCells = right - left, heightCells = bottom - top }
  function map:inBounds(x, y) return x >= 0 and y >= 0 and x < self.widthCells and y < self.heightCells end
  local warps, byCell = set.warps(S, row.id), {}
  for _, warp in ipairs(warps) do
    warp.x, warp.y = warp.x - left, warp.y - top
    byCell[warp.x .. ":" .. warp.y] = { def = warp }
  end
  function map.warpAtCell(_, x, y) return byCell[x .. ":" .. y] end
  map.def = { warps = warps }
  local kinds = {}
  for y = 0, map.heightCells - 1 do
    for x = 0, map.widthCells - 1 do kinds[y * map.widthCells + x] = tiles(x + left, y + top) end
  end
  if D.gen4(S) and not row.outdoor then empties(map, kinds) end
  local l, t, r, b = map.widthCells, map.heightCells, 0, 0
  for y = 0, map.heightCells - 1 do
    for x = 0, map.widthCells - 1 do
      if kinds[y * map.widthCells + x] ~= "wall" then
        l, t, r, b = math.min(l, x), math.min(t, y), math.max(r, x + 1), math.max(b, y + 1)
      end
    end
  end
  if r > l then map.midX, map.midY = (l + r) / 2, (t + b) / 2 end
  function map:kindAt(x, y) return kinds[y * self.widthCells + x] end
  map.renderer = { draw = function(_, camX, camY)
    map.image = map.image or picture(map, function(x, y) return map:kindAt(x, y) end)
    love.graphics.draw(map.image, -camX, -camY, 0, CELL, CELL)
  end }
  S._dsMapView = { label = S.mapId, revision = S.revision, map = map }
  return true, map
end

function M.follow(S, warp)
  local to = M.list(S).byId[warp.def.to]
  if not to then return nil end
  local left, top = corner(S, to.id)
  if D.gen4(S) then
    local anchor = Four.world(S):warps(to.id)[warp.def.anchor]
    return to.label, anchor and anchor.x - left, anchor and anchor.z - top
  end
  local anchor = field(S):zone(field(S):mapName(to.id)).warps[warp.def.anchor]
  if anchor and anchor.rail then anchor = nil end
  return to.label, anchor and anchor.x - left, anchor and anchor.y - top
end

local function exports(S, save) return (DSSave.export(Copy(save), S.version)) ~= nil end

function M.setPlayer(S)
  local cell, row = S.mapClickCell, M.list(S).byLabel[S.mapId]
  if not cell then return Ops.say(S, "Click a cell first") end
  local left, top = corner(S, row.id)
  local shown, map = M.preview(S)
  if not shown or map:kindAt(cell.cx, cell.cy) == "wall" then return Ops.say(S, "Nobody can stand there.") end
  local could = exports(S, S.save)
  return D.change(S, ("Player set to %s (%d,%d)"):format(row.label, cell.cx, cell.cy), function(save)
    local ok, why = rules(S).place(S, save, row.id, cell.cx + left, cell.cy + top)
    if not ok then return nil, why end
    ok, why = DS.check(S.version, Copy(save))
    if not ok then return nil, why end
    if could and not exports(S, save) then return nil, "A cartridge save can't start on this map." end
    return true
  end)
end

function M.setHeal(S)
  local row = M.list(S).byLabel[S.mapId]
  local number = row and rules(S).healAt(S, row.id)
  if not number then return Ops.say(S, "Open a Pokémon Center or its town first", "info") end
  return D.change(S, "Heal spot set to " .. row.name, function(save)
    rules(S).setHeal(save, number)
    return true
  end)
end

function M.actions(S)
  local label, x, y = M.player(S)
  local row, heal = M.list(S).byLabel[S.mapId], M.list(S).byId[rules(S).heal(S)]
  local actions = {
    { id = "player", label = "Player", what = "Player", icon = "user-round", run = M.setPlayer,
      value = label and ("%s (%d,%d)"):format(label, x, y) or "unset", enabled = S.mapClickCell ~= nil },
    { id = "heal", label = "Heal", what = "Last heal", icon = "heart", run = M.setHeal,
      value = heal and heal.label or "unset", enabled = row ~= nil and rules(S).healAt(S, row.id) ~= nil },
  }
  actions[1].reason = ("Player: %s. Tap a cell first"):format(actions[1].value)
  actions[2].reason = ("Last heal: %s. Open a Pokémon Center or its town to change it"):format(actions[2].value)
  return actions
end

return M
