-- Dig, Teleport and the Escape Rope: the player spins away and comes down
-- spinning somewhere else (field_move_warp_tasks.c). Movement commands 0 to 3
-- turn north, south, west and east, and 60 waits.
local CutIn = require("src.core.game4.field.CutIn")
local Glow = require("src.core.game4.field.Glow")
local Roamer = require("src.core.game4.field.Roamer")
local Rope = require("src.core.game4.field.Rope")
local Show = require("src.core.game4.field.Show")
local Spawns = require("src.core.game4.field.Spawns")
local Debris = require("src.core.game4.field.Debris")
local Escape = {}
local ground, psychic = 4, 14
local round = {1,2,0,3}

local function moves(...)
  local list = {}
  for _, id in ipairs({...}) do list[#list+1] = {id,1} end
  return list
end
-- Slower turns: each direction is held for so many ticks.
local function turns(list, waits)
  for i, wait in ipairs(waits) do
    list[#list+1] = {round[(i-1) % 4 + 1], 1}
    list[#list+1] = {60, wait}
  end
  return list
end
local spin = moves(0,3,1,2,0,3,1,2)
local hole = moves(1,2,0,3,1,2,0,3)
local call = turns({}, {2,2,2,2})
local sink = turns({}, {2,2,2,2,1,1,1,1})
local start = turns({}, {2,2,2,2,1,1,1,1})
for _, step in ipairs(hole) do start[#start+1] = step end
local land = turns(moves(1,2,0,3,1,2,0,3), {1,1,1,1,2,3,4,5})
land[#land+1] = {1,1}

-- Eight times around, and on until nothing can be seen any more.
local function away(show, actors, bright)
  for i = 1, 8 do
    if i == 8 then show:fadeOut(bright) end
    show:play(actors, spin, function() return i == 8 and show:faded() end)
  end
  while not show:faded() do show:play(actors, spin, function() return show:faded() end) end
end

local function arrive(show, bright)
  local p = show.game.player
  show:fadeIn(bright)
  show:move(-150, 1)
  local seen, spins = false, 0
  while spins < 4 do
    show:play({p}, spin, function()
      if not seen and show:faded() then
        seen = true
        show:move(0, 60)
      end
    end)
    if seen then spins = spins + 1 end
  end
  show:play({p}, land)
  while show.camera do show:wait(1) end
end

-- The partner makes the hole itself if it knows the move. Otherwise the banner
-- shows who does.
local function announce(show, slot, kind)
  local game = show.game
  local mon, partner = game.player.party[slot], Show.partner(game, slot)
  if partner then
    show:hop(partner, mon, kind)
    show:cry(mon)
    show:waitCry()
  else
    CutIn.banner(show, mon)
    show:recall()
  end
  return partner
end

function Escape.dig(game, slot, dest)
  return Show.start(game, function(show)
    local p = game.player
    local partner = announce(show, slot, ground)
    local actors = {p, partner}
    show:move(-150, 15)
    game:effect(1538)
    show:play(actors, sink)
    if p.travel ~= "surf" then show.pictures = {Debris.new(game, actors)} end
    show:play(actors, hole)
    show:leave(dest.map)
    away(show, actors, true)
    if show:warp(dest) then arrive(show, true) end
  end)
end

-- To the last Pokémon Center.
function Escape.teleport(game, slot)
  return Show.start(game, function(show)
    local p = game.player
    local spawn = Spawns[p.spawn] or Spawns[1]
    local partner = announce(show, slot, psychic)
    local actors = {p, partner}
    if partner then
      show.pictures = {Glow.new(2, 1)}
      show:wait(32)
      show.pictures = {}
    end
    show:move(-150, 15)
    game:effect(1613)
    if partner then show:play({partner}, call) end
    show:play(actors, start)
    local special, land = spawn.special, spawn.land
    show:leave(land.map)
    away(show, actors, false)
    Rope.set(p, special.map, special.x, special.z)
    if not show:warp({map=land.map, x=land.x, z=land.z}) then return end
    Roamer.move(p, p.map, "fly", game.world.random)
    arrive(show, false)
  end)
end

function Escape.warp(game, dest)
  return Show.start(game, function(show)
    show:leave(dest.map)
    show:fadeOut(false)
    repeat show:wait(1) until show:faded()
    if show:warp(dest) then arrive(show, false) end
  end)
end

-- dest comes from Rope.target.
function Escape.rope(game, dest)
  return Show.start(game, function(show)
    local p = game.player
    local actors = {p, not p.travel and game:followerVisible() and game.follower or nil}
    show:move(-150, 15)
    game:effect(1538)
    show:play(actors, start)
    show:leave(dest.map)
    away(show, actors, true)
    if show:warp(dest) then arrive(show, true) end
  end)
end

return Escape
