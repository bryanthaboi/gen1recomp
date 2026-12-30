-- Native field data for the playable maps. Maps.lua holds the header rows.
-- Coordinates, tile permissions, actors, warp links, levels and species come
-- from the imported archives.
local Binary = require("src.import.gen5.Binary")
local Maps = require("src.core.game4.Maps")
local Swarm = require("src.core.game4.field.Swarm")
local Terrain = require("src.core.game4.field.Terrain")
local Tiles = require("src.core.game4.field.tiles.Index")
local VoidFill = require("src.core.ds.VoidFill")
local World = {}
World.__index = World

local maps = {}
World.names = {}
for id, row in pairs(Maps) do
  if type(id) == "number" then maps[id], World.names[id] = row, row.name end
end

function World.new(cart, random)
  return setmetatable({
    cart = cart, random = random or require("src.core.game4.Rng").random,
    matrices = {}, permissions = {}, events = {}, encounters = {}, terrain = {},
  }, World)
end

-- Outdoor matrices include map IDs and elevation. Interiors omit those
-- arrays, and two different rooms can have the same floor plan.
local function readMatrix(cart, matrixId)
  local r = Binary.reader(cart:member("a/0/4/1", matrixId))
  local w, h = r.u8(0), r.u8(1)
  local hasMap, hasHeight = r.u8(2) == 1, r.u8(3) == 1
  local ids = 5 + r.u8(4)
  local heights = ids + (hasMap and w * h * 2 or 0)
  local models = heights + (hasHeight and w * h or 0)
  r.bounds(models, w * h * 2)
  return { reader = r, width = w, height = h, cells = {},
    ids = hasMap and ids, heights = hasHeight and heights, models = models }
end

-- The header's weather type. Zero is clear, including every interior.
function World:weather(mapId)
  local map, own = maps[mapId], self.cart and self.cart.words and self.cart.words.mapWeather
  return own and own[mapId] or map and map.weather or 0
end

-- The field_camera.c preset in Maps.cameras.
function World:camera(mapId)
  local map = maps[mapId]
  return map and map.camera or 4
end

function World:renderCell(mapId, x, z)
  local header = maps[mapId]
  if not header or type(x) ~= "number" or type(z) ~= "number"
      or x < 0 or z < 0 or x % 1 ~= 0 or z % 1 ~= 0 then return nil end
  local m = self.matrices[header.matrix]
  if not m then
    m = readMatrix(self.cart, header.matrix)
    self.matrices[header.matrix] = m
  end
  local cx, cz = math.floor(x / 32), math.floor(z / 32)
  if cx >= m.width or cz >= m.height then return nil end
  local i = cx + cz * m.width
  local key = m.ids and i or mapId * m.width * m.height + i
  if m.cells[key] then return m.cells[key] end
  local r = m.reader
  local id = m.ids and r.u16(m.ids + i * 2) or mapId
  -- The outdoor camera sees past the edge of the open maps, so closed maps
  -- are drawn too. Header 0 is the trees and water between routes.
  local row = Maps.all[id]
  local area = row and row.matrix == header.matrix and row.area
    or id == 0 and header.matrix == 0 and 0
  local model = r.u16(m.models + i * 2)
  if not area or model == 0xFFFF then return nil end
  local cell = { cx = cx, cz = cz, map = id, area = area, model = model,
    altitude = m.heights and r.u8(m.heights + i) or 0 }
  m.cells[key] = cell
  return cell
end

-- Land models 208 to 210 lie between the maps.
local fillers = {[208]="trees", [209]="water", [210]="rock"}
function World:surroundings(mapId)
  if not maps[mapId] or maps[mapId].matrix ~= 0 then return end
  if not self.void then
    self:renderCell(mapId, 0, 0)
    local m = self.matrices[0]
    self.void = VoidFill.new(fillers, m.width, m.height, function(x, z)
      local i = x + z * m.width
      local model = m.reader.u16(m.models + i * 2)
      if model ~= 0xFFFF then return model, m.reader.u16(m.ids + i * 2) end
    end)
    for _, cell in ipairs(self.void.models) do cell.altitude = m.reader.u8(m.heights + cell.x + cell.y * m.width) end
  end
  return self.void
end

function World:cell(mapId, x, z)
  local cell = self:renderCell(mapId, x, z)
  if cell and maps[cell.map] then return cell end
end

function World:tile(mapId, x, z)
  local cell = self:cell(mapId, x, z)
  if not cell then return nil end
  local data = self.permissions[cell.model]
  if not data then
    local r = Binary.reader(self.cart:member("a/0/6/5", cell.model))
    assert(r.u32(0) == 32 * 32 * 2, "Invalid land permissions")
    local size = r.u16(18)
    data = Binary.reader(r.sub(20 + size, 32 * 32 * 2))
    data.plates = r.sub(20,size)
    self.permissions[cell.model] = data
  end
  -- Below what the player has placed in the Safari Zone.
  local i = x % 32 + z % 32 * 32
  return cell.covered and cell.covered[i] or data.u16(i * 2)
end

-- The height of the ground in model units, sixteen to a tile. Where floors lie
-- over each other, as on a bridge, it is the one closest to y, the height the
-- walker is already at. Leaving y out starts from the bottom, like the original
-- does after a warp. x and z may lie between tiles.
function World:height(mapId, x, z, y)
  local cell = self:cell(mapId, math.floor(x + 0.5), math.floor(z + 0.5))
  if not cell then return 0 end
  local ground = self.terrain[cell.model]
  if not ground then
    ground = Terrain.new(Terrain.plates(Binary.reader(self.cart:member("a/0/6/5", cell.model))))
    self.terrain[cell.model] = ground
  end
  local base = (cell.altitude or 0) * 8
  return base + ground:height(x * 16 + 8 - cell.cx * 512 - 256,
    z * 16 + 8 - cell.cz * 512 - 256, (y or 0) - base)
end

-- FieldMove_InitCheckData: a tree marked on its own tile, or anywhere in the
-- solid forest that fills unused parts of the outdoor matrix (land model
-- 208). Whether anything lives in it is up to the map's tree table.
function World:headbuttTree(mapId, x, z)
  local tile = self:tile(mapId, x, z)
  if tile and tile % 256 == 6 then return true end
  local cell = self:renderCell(mapId, x, z)
  return cell ~= nil and cell.model == 208
end

-- Home, routes, towns and Sprout Tower store overlapping environmental
-- sound rectangles before the permission grid. As in GetLocalSoundplateID,
-- the last matching record wins, including both ends of each interval.
function World:soundplate(mapId,x,z)
  local cell=self:cell(mapId,x,z)
  if not cell then return end
  if not self.permissions[cell.model] then self:tile(mapId,x,z) end
  local plates=self.permissions[cell.model].plates
  x,z=x%32,z%32
  for i=#plates-7,1,-8 do
    local x0,z0,x1,z1=plates:byte(i+4,i+7)
    if x>=x0 and x<=x1 and z>=z0 and z<=z1 then return plates:byte(i,i+1) end
  end
end

-- The same mutable object records are used by the renderer, script engine
-- and collision. Test the live flags at each use, including a cleared hide
-- flag (false) which is distinct from an uninitialized flag (nil).
function World:setPlayer(player)
  self.player = player
end

-- Land that the story changes, such as a lake that drains. via tells how the
-- player got here, as for Events:enter, or "saved" to go by the save alone.
function World:reshape(via)
  for _, region in pairs(Maps.regions) do
    if region.edit and Maps[next(region.rows)] then region.edit(self, self.player, via) end
  end
end

local function visible(player, map, obj)
  if obj.hidden ~= nil then return not obj.hidden end
  local flag = obj.flag
  if obj.item and player and type(player.taken)=="table" and player.taken[map..":"..obj.id] then return false end
  if flag ~= 0 and player and type(player.flags)=="table" then
    local hidden = player.flags[tostring(flag)]
    if hidden ~= nil then return not hidden end
    if player.fieldVersion==2 then return true end
  end
  if obj.item then return true end
  if flag == 0 then
    -- Cutscene actors parked off the playable tiles until a script shows
    -- or moves them. Azalea keeps its rival on the corner of a land block.
    if obj.x % 32 == 0 and obj.z % 32 == 0 then return false end
    -- In the gate to Violet City the friend is only moved in from below.
    return not (map == 60 and obj.id == 5 or map == 97 and obj.z == 28)
  end
  if flag == 16 or flag == 17 then return true end -- Cut trees and rocks
  if flag == 400 then return not player or not player.dex end -- rival at the lab
  if flag == 401 or flag == 582 or flag == 408 then return true end -- Elm, aide, guide
  if flag == 405 then return not player or not player.dex end -- Oak
  if flag == 406 then return player and not player.eggReturned end -- staged battle
  if flag == 409 then return not player or player.eggReturned end -- Joey
  if flag == 410 then return true end -- Earl outside school
  if flag == 739 then return player and not player.towerCleared end -- blocking the lift
  if flag == 740 then return not player or player.towerCleared end -- beside the entrance
  if flag == 745 then return true end -- Falkner
  return false
end

local directions = { [0] = "up", "down", "left", "right" }
local delta = { up = {0,-1}, down = {0,1}, left = {-1,0}, right = {1,0} }

-- Script bank 141 holds one short script per item ball, numbered from 7000,
-- and last the one they all share. Each starts by putting the item in variable
-- 8008 and the amount in 8009.
local function itemBall(cart, script)
  if script < 7000 or script > 7254 then return end
  local r = Binary.reader(cart:member("a/0/1/2", 141))
  local at = (script - 7000) * 4
  at = at + 4 + r.u32(at)
  assert(r.u16(at) == 41 and r.u16(at + 2) == 0x8008
    and r.u16(at + 6) == 41 and r.u16(at + 8) == 0x8009, "Invalid item ball script")
  return r.u16(at + 4), r.u16(at + 10)
end

-- Trainers use script 3000 up. The second member of a pair repeats the
-- same trainer from 5000 up (ScriptNumToTrainerNum).
local function trainer(script)
  if script >= 3000 and script < 5000 then return script - 2999 end
  if script >= 5000 and script < 7000 then return script - 4999, true end
end

-- The zone_event records are a series of count-prefixed arrays. Warp anchor
-- indexes use the original order, including destinations outside the preview.
local function zone(self, mapId)
  local result = self.events[mapId]
  if result then return result end
  result = { objects = {}, byId = {}, warps = {} }
  local r = Binary.reader(self.cart:member("a/0/3/2", maps[mapId].events))
  local pos = 4 + r.u32(0) * 20 -- skip background events
  local count = r.u32(pos)
  pos = pos + 4
  r.bounds(pos, count * 32)
  for _ = 1, count do
    local script = r.u16(pos + 10)
    local item, quantity = itemBall(self.cart, script)
    local number, partner = trainer(script)
    local object = {
      id = r.u16(pos), sprite = r.u16(pos + 2), movement = r.u16(pos + 4),
      type = r.u16(pos + 6), flag = r.u16(pos + 8), script = script,
      dir = directions[r.s16(pos + 12)] or "down", range = r.u16(pos + 14),
      param0 = r.u16(pos + 14), param1 = r.u16(pos + 16), param2 = r.u16(pos + 18),
      x = r.u16(pos + 24), z = r.u16(pos + 26), floor = r.s32(pos + 28) / 4096,
      trainer = number, partner = partner, item = item, quantity = quantity,
    }
    -- Movement types 14 to 17 look one way, whatever the record says.
    object.dir = directions[object.movement - 14] or object.dir
    -- How far from here people walk by themselves, -1 for any distance.
    object.home = { x = object.x, z = object.z, dir = object.dir,
      rangeX = r.s16(pos + 20), rangeZ = r.s16(pos + 22) }
    -- Script 0xFFFF is a copy of somebody beyond the edge, whose map stands
    -- in place of the flag. The original only knows the people of the player's
    -- map. Here the next map shows its own, and the copy would only take the
    -- number of somebody else.
    if script ~= 0xFFFF then
      result.objects[#result.objects + 1] = object
      result.byId[object.id] = object
    end
    pos = pos + 32
  end
  count = r.u32(pos)
  pos = pos + 4
  r.bounds(pos, count * 12)
  for i = 1, count do
    result.warps[i] = { x = r.u16(pos), z = r.u16(pos + 2),
      map = r.u16(pos + 4), anchor = r.u16(pos + 6) }
    pos = pos + 12
  end
  for _, object in ipairs(self.extras and self.extras[mapId] or {}) do
    result.objects[#result.objects + 1] = object
    result.byId[object.id] = object
  end
  self.events[mapId] = result
  return result
end

function World:warps(mapId) return zone(self, mapId).warps end

function World:bounds(mapId)
  self:renderCell(mapId, 0, 0)
  local m = self.matrices[maps[mapId].matrix]
  local left, top, right, bottom
  for cz = 0, m.height - 1 do
    for cx = 0, m.width - 1 do
      local cell = self:cell(mapId, cx * 32, cz * 32)
      if cell and cell.map == mapId then
        left, right = math.min(left or cx, cx), math.max(right or cx, cx)
        top, bottom = math.min(top or cz, cz), math.max(bottom or cz, cz)
      end
    end
  end
  if left then return left * 32, top * 32, (right + 1) * 32, (bottom + 1) * 32 end
end

function World:allObjects(mapId)
  if not maps[mapId] then return {} end
  return zone(self, mapId).objects
end

function World:object(mapId, id)
  if maps[mapId] then return zone(self, mapId).byId[id] end
end

function World:resetObjects(mapId)
  self.events[mapId] = nil
end

-- Trainers walk up to the player, and scripts move actors, hide them or
-- change how they stand. Keep that for Continue only, never for a later
-- visit to the map.
function World:snapshot(map)
  local state={}
  for _,o in ipairs(self:allObjects(map)) do
    if not o.runtime then
      state[tostring(o.id)]={x=o.x,z=o.z,dir=o.dir,hidden=o.hidden,unseen=o.unseen,movement=o.movement,leg=o.leg}
    end
  end
  -- Continue skips the entry script that moved these doors. Keep only
  -- their positions by script index. Destinations still come from the map.
  local room=self.events[map]
  for i,w in ipairs(room and room.warps or {}) do
    if w.moved then
      state.warps=state.warps or {}
      state.warps[tostring(i-1)]={x=w.x,z=w.z}
    end
  end
  return state
end

local function tileNumber(n) return type(n)=="number" and n%1==0 and n>=0 and n<=65535 end
-- Scripts also park actors off the map, so any tile number is a position.
function World:restore(map,state)
  if type(state)~="table" then return end
  -- The winners in the Friendship Room aren't among the map's own people.
  if map==287 and state["246"] then require("src.core.game4.pokeathlon.Statues").add(self,self.player,map) end
  for _,o in ipairs(self:allObjects(map)) do
    local v=state[tostring(o.id)]
    if type(v)=="table" and delta[v.dir] and tileNumber(v.x) and tileNumber(v.z) then
      o.x,o.z,o.dir=v.x,v.z,v.dir
      if type(v.hidden)=="boolean" then o.hidden=v.hidden end
      if type(v.unseen)=="boolean" then o.unseen=v.unseen end
      if type(v.movement)=="number" then o.movement=v.movement end
      if v.leg==1 or v.leg==2 or v.leg==3 then o.leg=v.leg end
    end
  end
  if type(state.warps)=="table" and maps[map] then
    for i,w in ipairs(self:warps(map)) do
      local v=state.warps[tostring(i-1)]
      if type(v)=="table" and tileNumber(v.x) and tileNumber(v.z) then
        w.x,w.z,w.moved=v.x,v.z,true
      end
    end
  end
end

function World:objects(mapId)
  local objects = {}
  for _, obj in ipairs(self:allObjects(mapId)) do
    if visible(self.player, mapId, obj) then objects[#objects+1] = obj end
  end
  return objects
end

-- People on another floor are out of the way, and out of sight for a trainer
-- (MapObject_IsTileOccupied). y is the height of whoever is asking.
function World:level(mapId, obj, y)
  return y == nil or math.abs(self:height(mapId, obj.x, obj.z, obj.floor) - y) < 16
end

-- Someone who walks stands on both tiles until the step ends.
local function occupied(self, mapId, x, z, y)
  for _, obj in ipairs(self:allObjects(mapId)) do
    local from = obj.from
    if (obj.x == x and obj.z == z or from and from.x == x and from.z == z)
        and not obj.passable and visible(self.player, mapId, obj)
        and self:level(mapId, obj, y) then return obj end
  end
end

local function kinds(...)
  local set = {}
  for _, kind in ipairs({...}) do set[kind] = true end
  return set
end
-- MetatileBehavior_IsSurfableWater: river, whirlpool, waterfall, sea. Its one
-- other tile, 115, is a bridge with water below.
local water = kinds(16, 17, 18, 19, 20, 21, 25, 42, 80, 81, 82, 83, 120, 124)
-- Whirlpools take a field move of their own. Waterfalls too, but the tile of a
-- few open ones is water like that above them, up to the edge.
local rough = kinds(17)
World.water = water
local bridge = 115
-- Behind a waterfall a path runs under the water that comes over the edge.
local ledge = 34

-- Whether the ground can be walked on, or with surf the water swum on. y tells
-- the deck of a bridge from the water below it, and a path from the water above
-- it. Without y it counts as both.
local function open(self, mapId, x, z, surf, y)
  local attr = self:tile(mapId, x, z)
  if not attr or attr >= 0x8000 then return false end
  local kind = attr % 256
  if kind == bridge or kind == ledge then
    local low = y and self:height(mapId, x, z, y) == self:height(mapId, x, z, -0x10000)
    return not y or low == ((kind == bridge) == surf)
  end
  if surf then return water[kind] == true and not rough[kind] end
  return not water[kind]
end

-- PlayerAvatar_IsBikeBlockedInDirection: very tall grass, mud and snow.
local noBicycle = kinds(3, 164, 168)

-- Railings and the open sides of stairs close one or two edges of a tile, for
-- leaving over that edge as well as for coming in over it.
local north, south = kinds(50, 52, 53, 60, 73), kinds(51, 54, 55, 61, 73)
local west, east = kinds(49, 53, 55, 74), kinds(48, 52, 54, 74)
local leaving = {up = north, down = south, left = west, right = east}
local entering = {up = south, down = north, left = east, right = west}

-- FieldSystem_GetHeightStep: a drop or rise of this much is a cliff.
local cliff = 20

-- FieldSystem_CheckMapTransition tests the tile underfoot, not the tile
-- ahead, for directional stairs and ladders. It is legal to stand there.
local mats = {[98]="right", [99]="left", [100]="up", [101]="down"}
-- src/field/field_control.c:532. The mouth of a gate or cave at the side
-- (108, 109) and a cave mouth from inside (111) have no arrow.
local mouths = {[108]="right", [109]="left", [111]="down"}
local departure = {[94]="right", [95]="left", [60]="up", [61]="down"}
for tile,dir in pairs(mouths) do departure[tile]=dir end
for tile,dir in pairs(mats) do departure[tile]=dir end
local arrival = {
  [60] = "down", [61] = "up", [62] = "up",
  [94] = "left", [95] = "right", [98] = "left", [99] = "right", [100]="down", [101] = "up", [105] = "down",
  [106] = "left", [108] = "left", [109] = "right", [110] = "down",
  [111] = "up",
}

-- Doors, cave mouths, panels, escalators and holes act as soon as the player walks
-- into them. The value is the way they lead, for warps that arrive on a
-- plain tile. A warp record on any other tile is only an arrival point.
local entrance = {[62]="down", [103]="down", [105]="up", [106]="right", [107]="left", [110]="up"}

local panel, escalator = 103, 107
-- A lift has no fixed way out. Its door leads to p.dynamicWarp.
local anyWarp = 256

-- The warp record on a tile and its number, from zero.
local function warpAt(self, mapId, x, z)
  for i, w in ipairs(zone(self, mapId).warps) do
    if x == w.x and z == w.z then return w, i - 1 end
  end
end

-- A step looks for a trigger before a doorway (FieldSystem_ProcessStep). The
-- one at the Power Plant asks whether there is power, and its warp record is
-- only the way back out. The other like it, beside Elm's lab, leads where the
-- warp does.
local function scripted(mapId, x, z) return mapId == 18 and x == 1423 and z == 184 end

-- Whether someone can stop on a tile although a warp starts there.
local function restful(self, mapId, x, z, kind)
  return not entrance[kind] or kind == panel or scripted(mapId, x, z) or not warpAt(self, mapId, x, z)
end

-- The gym's movable plate occupies the same nine tiles at both heights.
-- The balcony ends at row 18, 464 model units above the entrance floor.
function World:onLift(x, z)
  return x >= 14 and x <= 16 and z >= 19 and z <= 21
end

local function gymFloor(self, x, z, liftUp)
  if x < 8 or x > 22 or z < 4 or z > 28 then return false end
  if self:onLift(x,z) or liftUp == nil then return true end
  return (z <= 18) == liftUp
end

-- state is how the player gets about: y is the height they stand at, travel is
-- "foot" when left out, "bike", or "surf" on the water. Without a state, or without its y, floors are ignored.
-- With them, the tile has to have a floor at that height. crowded lets others
-- stand there too.
function World:canStand(mapId, x, z, liftUp, state, crowded)
  local cell = self:cell(mapId, x, z)
  if cell and mapId == 135 and not gymFloor(self, x, z, liftUp) then return false end
  local y = mapId ~= 135 and state and state.y or nil
  if cell == nil or cell.map ~= mapId
      or not open(self, mapId, x, z, state ~= nil and state.travel == "surf", y) then return false end
  if y and math.abs(self:height(mapId, x, z, y) - y) >= cliff then return false end
  return (crowded or not occupied(self, mapId, x, z, y))
    and restful(self, mapId, x, z, self:tile(mapId, x, z) % 256)
end

-- MapObject_CheckCollision, for people who walk by themselves: whether a step
-- is barred, and how high it ends. Land and water are the same to them. They
-- stay on their own map.
function World:barred(mapId, obj, dir)
  local d = delta[dir]
  local x, z = obj.x + d[1], obj.z + d[2]
  local here, there = self:tile(mapId, obj.x, obj.z), self:tile(mapId, x, z)
  if not here or not there or there >= 0x8000 or self:cell(mapId, x, z).map ~= mapId
      or leaving[dir][here % 256] or entering[dir][there % 256] then return true end
  local y = self:height(mapId, obj.x, obj.z, obj.floor)
  local floor = self:height(mapId, x, z, y)
  return math.abs(floor - y) >= cliff or occupied(self, mapId, x, z, y) ~= nil, floor
end

function World:exitDirection(mapId,x,z)
  local tile=self:tile(mapId,x,z)
  return tile and mats[tile%256]
end

-- Exits facing the empty space outside a room. North gates use a doorway
-- (110) instead of an arrow mat. Stairs and interior warp panels stay separate.
function World:roomExits(mapId)
  if not maps[mapId].indoors then return end
  local room=zone(self,mapId)
  if room.exits then return room.exits end
  room.exits={}
  for _,w in ipairs(room.warps) do
    local kind=(self:tile(mapId,w.x,w.z) or 0)%256
    local dir=mats[kind] or kind==110 and entrance[kind]
    if dir then
      local d=delta[dir]
      local beyond=self:tile(mapId,w.x+d[1],w.z+d[2])
      if not beyond or beyond>=0x8000 then
        room.exits[#room.exits+1]={x=w.x,z=w.z,dir=dir}
      end
    end
  end
  return room.exits
end

-- A door, cave mouth or stairs, or a mat that leads out in one direction,
-- which is the second result.
function World:leadsOut(mapId, x, z)
  local tile=(self:tile(mapId,x,z) or 0)%256
  return (entrance[tile] or departure[tile])~=nil and not scripted(mapId,x,z) and warpAt(self,mapId,x,z)~=nil,
    departure[tile]
end

function World:warp(mapId, x, z, state)
  if not maps[mapId] then return nil end
  local w, number = warpAt(self, mapId, x, z)
  if not w then return nil end
  if w.anchor == anyWarp then
    local back = self.player and self.player.dynamicWarp
    if not back then return nil, "boundary" end
    w = {map = back.map, anchor = back.warp}
  end
  if not maps[w.map] then return nil, "boundary" end
  local anchor = zone(self, w.map).warps[w.anchor + 1]
  if not anchor then return nil, "boundary" end
  local attr = self:tile(w.map, anchor.x, anchor.z)
  if not attr then return nil, "boundary" end
  local kind = self:tile(mapId,x,z)%256
  local leads = departure[kind] or entrance[kind]
  local plain = not arrival[attr % 256]
  local dir = arrival[attr % 256] or leads
  -- This kind of escalator keeps the direction. It has only one open side.
  if attr % 256 == escalator then
    plain, dir = false, open(self, w.map, anchor.x + 1, anchor.z, false) and "right" or "left"
  end
  if not dir then return nil, "boundary" end
  -- PlaceOffWarpStairs starts one tile inside the stairwell. The first
  -- step ends on the paired landing itself, aligned with the map script.
  local side = attr%256==94 or attr%256==95
  -- Interior mats and plain tiles are themselves the destination. Only an exterior
  -- doorway (or stairs with a landing step) walks beyond its anchor.
  local mat = plain or mats[attr%256] or mouths[attr%256]
  local dx = (side or mat) and anchor.x or anchor.x + delta[dir][1]
  local dz = mat and anchor.z or anchor.z + delta[dir][2]
  -- Who stands behind a door is only settled on the way in: after the takeover
  -- the policeman on the Radio Tower's stairs steps aside then.
  if not self:canStand(w.map, dx, dz, nil, nil, true) then return nil, "boundary" end
  local stairs = side or kind>=60 and kind<=62 or kind==106 or kind==escalator
  return {map=w.map, x=dx, z=dz, dir=dir, warp=true, jump=false,
    y=state and w.map~=135 and self:height(w.map,dx,dz) or nil,
    stairs=stairs and kind or nil, panel=kind==panel or nil,
    fromX=x, fromZ=z, toX=anchor.x, toZ=anchor.z,
    -- FieldSystem_EnterLocation: a lift leads back here until a floor is chosen.
    back=anchor.anchor==anyWarp and {map=mapId, warp=number, x=x, z=z, dir=leads} or nil}
end

-- The tile rules get the place a step starts from in the shape of the player,
-- whose other fields, like the flags, show through it. It need not be where
-- the player is: Route tries out steps from anywhere.
local own = {map=true, x=true, z=true, y=true, dir=true, travel=true, liftUp=true}
local function place(self, mapId, x, z, dir, liftUp, state)
  self.places = self.places or {__index = function(_, key)
    if not own[key] and self.player then return self.player[key] end
  end}
  return setmetatable({map=mapId, x=x, z=z, dir=dir, liftUp=liftUp,
    y=state and state.y, travel=state and state.travel}, self.places)
end

local jumpDir = { [56] = "right", [57] = "left", [58] = "up", [59] = "down" }
-- With a state (see canStand) the step also knows about floors, and says in y
-- how high it ends. With travel "surf" it goes over water, and land tells
-- that the step leads ashore. Violet Gym's moving floor has liftUp for that instead.
-- Without a destination the second result is the reason, if there is one to
-- tell: "boundary" for a closed map, "object" with the person in the way.
function World:step(mapId, x, z, dir, hasStarter, liftUp, state)
  local d = delta[dir]
  if not d then return nil end
  local here = self:tile(mapId,x,z)
  local tx, tz = x + d[1], z + d[2]
  local attr = self:tile(mapId, tx, tz)
  local ruled, why
  if attr then ruled, why = Tiles.step(self, place(self, mapId, x, z, dir, liftUp, state), dir, attr, state) end
  if ruled == false then return nil, why end
  if ruled then
    ruled.map, ruled.dir, ruled.ruled = ruled.map or mapId, ruled.dir or dir, true
    if state and not ruled.y then ruled.y = self:height(ruled.map, ruled.x, ruled.z, state.y) end
    return ruled
  end
  local exit = here and departure[here%256]==dir
  if exit and warpAt(self,mapId,x,z) then return self:warp(mapId,x,z,state) end
  if not attr then
    -- The sea and forest between the maps are a wall, not a closed map.
    local cell = self:renderCell(mapId, tx, tz)
    return nil, not (cell and cell.map == 0) and "boundary" or nil
  end
  local surf = state ~= nil and state.travel == "surf"
  local jump = jumpDir[attr % 256] == dir
  -- Nobody climbs onto a ledge or into a door straight from the water.
  if surf and (jump or entrance[attr % 256]) then return nil end
  if jump then
    tx, tz = tx + d[1], tz + d[2]
    attr = self:tile(mapId, tx, tz)
    if not attr then return nil, "boundary" end
  end
  local dest = self:cell(mapId, tx, tz).map
  if mapId == 60 and dest == 33 and not hasStarter then return nil, "starter" end
  if mapId == 34 and dest == 35 and self.player and not self.player.eggReturned then
    return nil, "egg"
  end
  if mapId == 135 then
    if liftUp == nil then liftUp = self.player and self.player.liftUp or z <= 18 end
    if not gymFloor(self, tx, tz, liftUp) then return nil end
  end
  local y, floor
  if state and mapId ~= 135 and dest ~= 135 then
    y = self:height(mapId, x, z, state.y)
    floor = self:height(dest, tx, tz, y)
  end
  local other = occupied(self, dest, tx, tz, y)
  if other then return nil, "object", other end
  -- A tap onto a mat stops there. A held key or a second tap leaves
  -- via the underfoot test on the next step.
  -- Nobody walks into a cave mouth from the rock above it.
  local above = y and attr < 0x8000 and math.abs(floor - y) >= cliff
  if entrance[attr%256] and not above and not scripted(dest, tx, tz) then
    local warp, reason = self:warp(dest, tx, tz, state)
    if warp or reason then return warp, reason end
  end
  local land = surf and open(self, dest, tx, tz, false, floor)
  if not (land or open(self, dest, tx, tz, surf, floor)) then return nil end
  if not jump and state and state.travel == "bike" and noBicycle[attr % 256] then return nil end
  if not jump and (leaving[dir][here and here % 256] or entering[dir][attr % 256]
      or y and math.abs(floor - y) >= cliff) then return nil end
  local step = { map = dest, x = tx, z = tz, y = floor, dir = dir, jump = jump, warp = false,
    land = land or nil }
  if dest == 135 then
    if tx == 15 and tz == 20 then
      if self.player and not self.player.towerCleared then return nil, "tower" end
      step.lift, liftUp = true, not liftUp
    end
    step.liftUp = liftUp
  end
  return step
end

-- The water in front of someone on foot, where Surf can start, or nil.
function World:canSurf(mapId, x, z, dir, y)
  local d = delta[dir]
  if not d or not open(self, mapId, x + d[1], z + d[2], true, y) then return nil end
  -- Not from a waterfall's foot, nor from up on a bridge.
  local here = (self:tile(mapId, x, z) or 0) % 256
  if here == 34 or here >= 112 and here <= 115 then return nil end
  -- Moving on the water has the same floors, railings and people in the way.
  local dest = self:step(mapId, x, z, dir, true, nil, {y=y, travel="surf"})
  return dest and not dest.land and dest or nil
end

-- Tall grass and cave floor on a map with a land bank can start a battle.
-- context describes the step (running, about-faces, lead, Repel) and comes
-- from Wild.step. Leaving it out rolls for an ordinary walking step.
function World:encounter(mapId, x, z, hour, context)
  local Wild = require("src.core.game4.battle.Wild")
  if not Wild.eligible(self:tile(mapId, x, z), context and context.surf) then return nil end
  local bank = maps[self:cell(mapId, x, z).map].land
  if not bank then return nil end
  local r = self.encounters[bank]
  if not r then
    r = Wild.table(self.cart, bank)
    self.encounters[bank] = r
  end
  return Wild.roll(self.cart, Swarm.table(self.cart, self.player, mapId, r), self.random,
    hour or os.date("*t").hour, context)
end

return World
