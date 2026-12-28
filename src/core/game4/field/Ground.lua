-- What steps stir up: rings in puddles, dust after a jump and the foam around
-- whoever stands in shallow water. Rings and dust belong to their tile, like
-- grass, and so does the sparkle of an Apricorn that grows back. After pokeheartgold's map_object_update.c, field_puddle_splash.c,
-- field_ground_dust.c and field_shallow_water_ripple.c.
-- The cartridge also makes footprints and bicycle tracks in sand and snow
-- (field_footprints.c), but so far down that the ground hides every one of them.
local Movement = require("src.core.game4.field.Movement")
local Props = require("src.core.game4.Props")
local Ground = {}
Ground.__index = Ground
local archive = "a/1/0/3"

local puddles = {[22]=true, [29]=true}
-- Nothing whirls up from water, ice, mud or snow.
local dustless = {}
for _, tile in ipairs({16,17,18,19,20,21,23,25,32,42,80,81,82,83,120,124,164,168}) do dustless[tile] = true end
local shallow = 23
local rings, spread = 0x1d, {0x86}

function Ground.new(cart, world)
  return setmetatable({cart=cart, world=world, list={}, count=0,
    trees=setmetatable({},{__mode="k"})}, Ground)
end

local function kind(self, map, x, z)
  if x % 1 ~= 0 or z % 1 ~= 0 then return end
  return (self.world:tile(map, x, z) or 0) % 256
end

local function splash(self, map, x, z, y, time)
  if not puddles[kind(self, map, x, z)] then return end
  if not self.length then
    local cart = self.cart
    self.length = Props.load({member=function(_, _, id) return cart:member(archive, id) end}, spread[1]).frames
  end
  -- Several can spread at once, each with a copy of the model.
  self.count = self.count % 6 + 1
  -- They lie below the puddle, which lets them shine through.
  local level = math.floor(self.world:height(map, x, z, y) / 8) * 8
  self.list[#self.list+1] = {map=map, x=x*16+8, y=level-8, z=z*16+9, start=time, life=self.length,
    archive=archive, model=rings, clips=spread, tag="rings"..self.count}
end

-- Somebody starts a step from one tile to the next that takes so many ticks.
function Ground:step(from, to, time, ticks)
  splash(self, from.map, from.x, from.z, from.y, time)
  splash(self, to.map or from.map, to.x, to.z, to.y, time + ticks/Movement.rate)
end

-- A jump ends here at that time.
function Ground:land(map, x, z, y, time)
  splash(self, map, x, z, y, time)
  local tile = kind(self, map, x, z)
  if not tile or dustless[tile] then return end
  self.list[#self.list+1] = {map=map, x=x*16+8, y=self.world:height(map, x, z, y), z=z*16+16,
    start=time, life=9, sheet="dust"}
end

-- Movement commands, once at the start of each.
function Ground:script(map, tracks, time)
  for _, t in ipairs(tracks) do
    local a = t.actor
    if t.time == 0 and not a.hidden and not a.unseen then
      local ends = time + t.duration/Movement.rate
      local x, z, y = t.x+t.dx, t.z+t.dz, a.floor or a.y
      if t.jump then self:land(map, x, z, y, ends)
      elseif t.dx ~= 0 or t.dz ~= 0 then self:step({map=map, x=t.x, z=t.z, y=y}, {x=x, z=z, y=y}, time, t.duration) end
    end
  end
end

-- An Apricorn that grows back in sight sparkles (field_apricorn_regrowth.c):
-- nine ticks of pictures, five times over at these speeds.
local speeds, twinkle = {1,1,2,2,1}, {}
for _, speed in ipairs(speeds) do for at = 1, 9, speed do twinkle[#twinkle+1] = math.min(9, at + speed - 1) end end
function Ground:tree(map, tree, bare, time)
  local was = self.trees[tree]
  self.trees[tree] = bare
  if not was or bare then return end
  self.list[#self.list+1] = {map=map, x=tree.x*16+8, y=self.world:height(map, tree.x, tree.z, tree.floor),
    z=tree.z*16+16, start=time, life=#twinkle, sheet="bud", frames=twinkle}
end

-- draw(what, tick) for everything there is on this map now.
function Ground:each(map, time, draw)
  for i = #self.list, 1, -1 do
    local m = self.list[i]
    local tick = math.floor((time-m.start)*Movement.rate+1e-6)
    if m.map ~= map or tick >= m.life then table.remove(self.list, i)
    elseif tick >= 0 then draw(m, m.frames and m.frames[tick+1] or tick) end
  end
end

-- The foam goes along with whoever walks into shallow water, but not in the air.
function Ground:foam(map, a)
  if a.y or (a.jump or 0) ~= 0 then return false end
  local to = a.target or a
  return kind(self, to.map or map, math.floor(to.x+0.5), math.floor(to.z+0.5)) == shallow
end

-- gSpriteEffectFlags: things and some of the large Pokémon cast no shadow, or
-- have no mirror image either.
local bare = {{210,210},{234,234},{251,257},{288,292},{350,350},{376,376},{379,379},{396,404},{415,420},{425,426}}
local shadeless = {{270,276},{287,287},{395,395},{406,406},{479,480},{1007,1007}}
local function within(list, id)
  for _, r in ipairs(list) do if id >= r[1] and id <= r[2] then return true end end
  return false
end
function Ground.shade(sprite) return not within(bare, sprite) and not within(shadeless, sprite) end
function Ground.mirrored(sprite) return sprite ~= 183 and not within(bare, sprite) end

-- Tiles without a shadow: grass, water, puddles, shallow water, mud, snow and
-- mirrors.
local covered = {}
for _, tile in ipairs({2,3,16,17,18,19,20,21,22,23,25,29,42,45,80,81,82,83,120,124,164,168}) do covered[tile] = true end
function Ground:dark(map, a)
  local to = a.target or a
  if covered[kind(self, to.map or map, math.floor(to.x+0.5), math.floor(to.z+0.5))] then return true end
  -- It comes back only when the step out of there has ended.
  local from = a.from
  return from ~= nil and covered[kind(self, from.map or map, from.x, from.z)] or false
end

return Ground
