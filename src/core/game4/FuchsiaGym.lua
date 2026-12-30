-- Fuchsia Gym: walls nobody can see stand between Janine and her pupils. The
-- ground itself bars the way. All that is added here is the flash of a wall
-- when the player walks into it, with a sound of its own.
-- The rules follow pokeheartgold's field/gymmick/fuchsia.c.
local Binary = require("src.import.gen5.Binary")
local Movement = require("src.core.game4.field.Movement")
local Gym = {map = 480, archive = "a/2/4/6", hit = 2307, slots = 3}

-- The archive has twelve shapes of wall, then four clips for each: how it
-- grows, its colour, how its picture slides, and which picture it is. The clip
-- that slides the first shape is empty. They all have fifteen pictures.
local shapes, pictures = 12, 15
local clips = {}
for shape = 0, shapes-1 do
  local list = {}
  for kind = 1, 4 do
    if shape > 0 or kind ~= 3 then list[#list+1] = shapes*kind+shape end
  end
  clips[shape] = list
end
Gym.clips = clips

-- sWallData: a tile, the shape that is shown there and how far beside the tile,
-- and up to six walls that lie close enough to be in the way of its flash.
function Gym.walls(cart)
  if cart.fuchsiaWalls then return cart.fuchsiaWalls end
  local r, list = Binary.reader(cart:table("field.fuchsiaWalls")), {}
  local function small(at) local n = r.u8(at) return n < 128 and n or n-256 end
  for i = 0, r.size/20-1 do
    local at = i*20
    local wall = {x=r.u32(at), z=r.u32(at+4), model=r.u16(at+8), near={}}
    wall.px, wall.pz = wall.x+small(at+10), wall.z+small(at+11)
    for n = 12, 17 do
      local other = small(at+n)
      if other < 0 then break end
      wall.near[other] = true
    end
    list[i], list[wall.x..","..wall.z] = wall, i
  end
  cart.fuchsiaWalls = list
  return list
end

local delta = {up={0,-1}, down={0,1}, left={-1,0}, right={1,0}}

-- The picture a flash has come to, one for each field update, or nil when it is
-- over. The clips move on before the first one is drawn, so number 0 is never
-- seen.
local function picture(flash, time)
  local n = math.floor((time-flash.time)*Movement.rate+1e-6)+1
  return n > 0 and n < pictures and n or nil
end

-- The player walked into something. True if that was an unseen wall, which has
-- its own sound, or none while it is still lit.
function Gym.bump(game, dir)
  local p, world = game.player, game.world
  if p.map ~= Gym.map then return end
  local walls, d = Gym.walls(game.cart), delta[dir]
  local id = walls[(p.x+d[1])..","..(p.z+d[2])]
  if not id then return end
  local lit = world.walls or {next=1}
  world.walls = lit
  for slot = 1, Gym.slots do
    local flash = lit[slot]
    if flash and not picture(flash, game.time) then lit[slot], flash = nil, nil end
    if flash and flash.id == id then return true end
  end
  game:effect(Gym.hit)
  if lit[lit.next] then return true end
  for slot = 1, Gym.slots do
    if lit[slot] and walls[id].near[lit[slot].id] then lit[slot] = nil end
  end
  lit[lit.next] = {id=id, time=game.time, y=p.y or world:height(p.map, p.x, p.z)}
  lit.next = lit.next%Gym.slots+1
  return true
end

-- What the Scene draws: calls draw(slot, model, clips, picture, x, y, z) for
-- each wall that is lit, in model units.
function Gym.each(world, map, time, draw)
  local lit = map == Gym.map and world.walls
  if not lit then return end
  local walls = Gym.walls(world.cart)
  for slot = 1, Gym.slots do
    local flash = lit[slot]
    local n = flash and picture(flash, time)
    if n then
      local wall = walls[flash.id]
      draw(slot, wall.model, clips[wall.model], n, wall.px*16+8, flash.y, wall.pz*16+8)
    end
  end
end

return Gym
