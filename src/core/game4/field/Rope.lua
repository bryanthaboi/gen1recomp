-- Escape Rope. Every step from the open world into a building or cave
-- records where it was taken (FieldSystem_SetMapConnection), and the Rope
-- leads back there. Ilex Forest therefore has two exits, one per gate.
local Maps = require("src.core.game4.Maps")
local Rope = {}

local function outdoors(map)
  local row = Maps[map]
  return row ~= nil and row.matrix == 0
end

function Rope.set(p, map, x, z)
  p.ropeExit = {map=map, x=x, z=z}
end

-- dest is a warp from World:step, taken in the direction the player faces.
function Rope.mark(game, dest)
  local p = game.player
  if not outdoors(p.map) or outdoors(dest.map) then return end
  local x, z = dest.fromX, dest.fromZ + (p.dir == "up" and 1 or 0)
  if not game.world:canStand(p.map, x, z) then x, z = p.x, p.z end
  Rope.set(p, p.map, x, z)
end

-- Saves from before Azalea kept the inside of the Union Cave mouth only,
-- and nothing at all for Sprout Tower.
local towers = {[110]=true, [155]=true, [156]=true}
local function legacy(p)
  local entry = p.map == 99 and p.caveEntrance
  if type(entry) ~= "table" or (entry.map ~= 36 and entry.map ~= 37)
      or type(entry.x) ~= "number" or type(entry.z) ~= "number" then return end
  return entry
end

function Rope.allowed(p)
  local row = Maps[p.map]
  if not row or not row.escapeRope or outdoors(p.map) then return false end
  return type(p.ropeExit) == "table" or towers[p.map] == true or legacy(p) ~= nil
end

-- Where the Rope ends, or nil if that spot can't be used.
function Rope.target(world, p)
  local exit = p.ropeExit
  if type(exit) == "table" then
    if outdoors(exit.map) and world:canStand(exit.map, exit.x, exit.z) then
      return {map=exit.map, x=exit.x, z=exit.z, dir="down"}
    end
  elseif towers[p.map] then return {map=73, x=487, z=229, dir="down"}
  else
    local entry = legacy(p)
    local dest = entry and world:warp(p.map, entry.x, entry.z)
    if dest and dest.map == entry.map then return dest end
  end
end

return Rope
