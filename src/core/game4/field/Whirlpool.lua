-- Crossing a whirlpool with the field move (Task_Whirlpool in
-- player_avatar_actions.c): the banner, then slow steps with foam around the
-- player until the ground is no whirlpool any more. Nobody can stop inside.
local Whirlpool = {}

local pool, sound = 17, 1612
local slower = {up=4,down=5,left=6,right=7}

function Whirlpool.at(world, map, x, z)
  return (world:tile(map, x, z) or 0) % 256 == pool
end

-- slot counts from zero. Returns a task for the script.
function Whirlpool.cross(game, slot)
  local p, world = game.player, game.world
  return require("src.core.game4.field.Show").start(game, function(show)
    require("src.core.game4.field.CutIn").banner(show, p.party[slot + 1])
    show:wait(1)
    game:effect(sound)
    -- What the Scene draws, turned like the Pokémon under the player.
    local foam = {archive="a/1/3/4", model=16, clips={15}, dir=p.dir, tick=0}
    local function follow()
      foam.tick = foam.tick + 1
      foam.x, foam.y, foam.z = p.x*16+8, world:height(p.map, p.x, p.z, p.y), p.z*16+8
    end
    follow()
    world.effect = foam
    -- One step at a time, whatever the length of the pool.
    repeat
      show:play({p}, {{slower[p.dir],1}}, follow)
      p.y = world:height(p.map, p.x, p.z, p.y)
    until not Whirlpool.at(world, p.map, p.x, p.z)
    show:wait(1)
    world.effect = nil
  end)
end

-- Its script command, which ops/FieldMoves.lua lists.
Whirlpool.command = {"Whirlpool","h",run=function(s, slot)
  slot = s:get(slot)
  if not s.p.party[slot + 1] then return end
  s:flush()
  coroutine.yield("task", Whirlpool.cross(s.game, slot))
end}

return Whirlpool
