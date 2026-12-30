-- Fly from the party menu and for scripts (field_warp_state.c FieldTask_Fly and
-- field_warp_tasks.c Task_FlyWarp).
local CutIn = require("src.core.game4.field.CutIn")
local Effect = require("src.core.game4.field.Effect")
local Roamer = require("src.core.game4.field.Roamer")
local Rope = require("src.core.game4.field.Rope")
local Show = require("src.core.game4.field.Show")
local Spawns = require("src.core.game4.field.Spawns")
local Fly = {}
local flying = 2

-- Away behind a white screen and down again on dest, facing south.
local function arrive(show, dest)
  show:leave(dest.map)
  show:fadeOut(true)
  repeat show:wait(1) until show:faded()
  if not show:warp({map=dest.map, x=dest.x, z=dest.z}) then return end
  local game = show.game
  Roamer.move(game.player, game.player.map, "fly", game.world.random)
  CutIn.landing(show)
end

-- slot is the place in the party of the Pokémon that flies, map a town from
-- the Fly map. The way out of a building leads to that town from now on.
function Fly.start(game, slot, map)
  local spawn = Spawns[Spawns.town(map)]
  return Show.start(game, function(show)
    local p = game.player
    local mon, partner = p.party[slot], Show.partner(game, slot)
    if partner then
      show:hop(partner, mon, flying)
      show:cry(mon)
      show:waitCry()
    elseif not p.travel then show:recall() end
    -- The player turns to the camera.
    show:play({p}, {{73,1},{33,1},{74,1}})
    if partner then
      -- It leaves a flash on its tile.
      game.follower = nil
      Effect.play(show, partner, "a/1/0/3", 0x83, {0xA7,0xA5}, 15)
      CutIn.partnerFlight(show)
    else CutIn.flight(show, mon) end
    local special = spawn.special
    Rope.set(p, special.map, special.x, special.z)
    arrive(show, spawn.land)
  end)
end

-- FlyWarp: a script sends the player off, without the flight.
function Fly.warp(game, map, x, z)
  return Show.start(game, function(show) arrive(show, {map=map, x=x, z=z}) end)
end

return Fly
