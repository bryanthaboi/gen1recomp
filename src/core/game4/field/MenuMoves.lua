-- Moves that work outside a battle, from the party menu (field_move.c).
-- Each has
--   check(game)   why it can't be used here: a message in bank 300, or nil
--   script        the shared script that uses it, or
--   use(game,i)   what starts it for the Pokémon in place i of the party. The
--                 menu closes first unless it stays
local BugContest = require("src.core.game4.field.BugContest")
local Maps = require("src.core.game4.Maps")
local Rope = require("src.core.game4.field.Rope")
local Script = require("src.core.game4.field.Script")
local MenuMoves = {}
local notHere, needBadge, company, surfing, notNow = 101, 77, 180, 100, 181
local offsets = {up={0,-1},down={0,1},left={-1,0},right={1,0}}
-- SPRITE_ROCK, SPRITE_BREAKROCK and SPRITE_TREE.
local boulder, rock, tree = 84, 85, 86

local function badge(game, id)
  local set = game.player.badgeSet
  if not (set and set[tostring(id)]) then return needBadge end
end
-- Someone walks along, or the player is dressed up as a Rocket.
local function alone(game)
  local flags = game.player.flags
  return flags["2401"] and company or flags["2409"] and notNow or nil
end
-- The Safari Zone, the Pal Park and the Bug-Catching Contest.
local function park(game, only)
  local flags = game.player.flags
  if flags["2417"] or not only and (flags["2407"] or BugContest.active(game.player)) then return notHere end
end

local function front(game)
  local p = game.player
  local d = offsets[p.dir]
  return p.x + d[1], p.z + d[2]
end
local function tile(game)
  local x, z = front(game)
  return (game.world:tile(game.player.map, x, z) or 0) % 256
end
local function facing(game, sprite)
  local p, x, z = game.player, front(game)
  for _, o in ipairs(game.world:objects(p.map)) do
    if o.x == x and o.z == z and game.world:level(p.map, o, p.y) then
      return (not sprite or o.sprite == sprite) and o or nil
    end
  end
end
local function here(yes) if not yes then return notHere end end

local function alph(game)
  local p = game.player
  return p.map == 314 and p.x == 6 and p.z == 3 and p.dir == "up"
end

local list = {
  {move=15, script=10007, object=true, check=function(game)
    return badge(game, 1) or here(facing(game, tree))
  end},
  {move=19, stays=true, check=function(game)
    return badge(game, 4) or here(Maps[game.player.map].fly) or alone(game) or park(game)
  end, use=function(game, slot, menu)
    local panel = game.fieldPanel
    game.menu = require("src.core.game4.FlyMap").new(game, function(map)
      -- Nowhere to go: back to the Pokémon.
      if not map then game.menu, game.fieldPanel = menu, panel; return end
      game.menu = nil
      require("src.core.game4.field.Fly").start(game, slot, map)
    end)
    game.fieldPanel = true
  end},
  {move=57, script=10011, check=function(game)
    local p = game.player
    return badge(game, 3) or p.travel == "surf" and surfing
      or here(game.world:canSurf(p.map, p.x, p.z, p.dir, p.y)) or alone(game)
  end},
  {move=70, script=10009, object=true, check=function(game)
    return badge(game, 2) or here(game.player.map ~= 238 and facing(game, boulder))
  end},
  {move=249, script=10008, object=true, check=function(game)
    return badge(game, 0) or here(facing(game, rock))
  end},
  {move=127, script=10012, check=function(game)
    return here(game.player.travel == "surf") or badge(game, 7) or here(tile(game) == 19)
  end},
  {move=431, script=10010, check=function(game)
    local dir = game.player.dir
    local wall = (dir == "up" or dir == "down") and 75 or 76
    return badge(game, 15) or here(tile(game) == wall) or alone(game)
  end},
  {move=250, script=10017, check=function(game)
    return here(game.player.travel == "surf") or badge(game, 6) or here(tile(game) == 17)
  end},
  -- In the Ruins of Alph a dark chamber has a script of its own.
  {move=148, script=function(game) return alph(game) and 3 or 10013 end, check=function(game)
    local p = game.player
    return here(alph(game) or game.world:weather(p.map) == 11 and not p.flags["2419"])
  end},
  {move=100, check=function(game)
    local row = Maps[game.player.map]
    return here(row.fly and row.kind ~= 1) or alone(game) or park(game)
  end, use=function(game, slot) return require("src.core.game4.field.Escape").teleport(game, slot) end},
  {move=91, check=function(game)
    local p = game.player
    local row = Maps[p.map]
    return here(row.kind == 3 and row.escapeRope and Rope.allowed(p) and Rope.target(game.world, p)) or alone(game)
  end, use=function(game, slot)
    return require("src.core.game4.field.Escape").dig(game, slot, Rope.target(game.world, game.player))
  end},
  {move=230, check=function(game) return park(game, true) end,
    use=function(game, slot) return require("src.core.game4.field.SweetScent").start(game, slot) end},
  {move=448, script=8900, check=function() end},
  {move=29, script=10018, object=true, check=function(game)
    local x, z = front(game)
    return here(game.world:headbuttTree(game.player.map, x, z))
  end},
  {move=208, heals=true},
  {move=135, heals=true},
}
local byMove = {}
for _, field in ipairs(list) do byMove[field.move] = field end

function MenuMoves.field(move) return byMove[move] end

-- The field moves of a party record, in the order it knows them.
function MenuMoves.of(record)
  local found = {}
  for _, move in ipairs(not record.egg and record.moves or {}) do
    found[#found+1] = byMove[move]
  end
  return found
end

local function script(game, field)
  return type(field.script) == "function" and field.script(game) or field.script
end

-- A script can still need commands of the port that aren't there yet, for
-- places that aren't either.
local function ready(game, field)
  if not field.script then return true end
  local missing = Script.missing(game.cart, game.player.map, script(game, field))
  return missing ~= nil and not missing[1]
end

function MenuMoves.refusal(game, field)
  return field.check(game) or not ready(game, field) and notHere or nil
end

-- menu is what to come back to if the player thinks better of it.
function MenuMoves.use(game, field, slot, menu)
  if field.use then return field.use(game, slot, menu) end
  -- The script gets the Pokémon's place from zero and what it is used on.
  game.events:begin(script(game, field), field.object and facing(game) or nil, {[0x8000]=slot - 1})
end

return MenuMoves
