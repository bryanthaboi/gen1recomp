-- mod.world on HeartGold, the same for every mod API version. It has the
-- methods below so far; the others say that they are missing. Answers are
-- copies, and changes go through State, which keeps or refuses them whole.
local UnifiedWorld = require("src.mods.UnifiedWorld")
local activeSave = require("src.mods.ActiveSave")
local DSHost = require("src.mods.DSHost")
local Runtime = require("src.mods.Runtime")
local State = require("src.core.game4.State")
local Ids = require("src.mods.gen4.Ids")
local Records = require("src.mods.gen4.Records")
local WorldAPI = {}

local methods = {}

-- x and y are tiles, as mods know them. The engine calls y z, because its own
-- y is the height. All outdoor maps share one grid, so Route 33 is near
-- 448,470. Every interior starts at 0,0. elevation tells floors above each
-- other apart, with 16 to a tile.
function methods.current(game, p)
  return { mapId = Ids.map(p.map), x = p.x, y = p.z, facing = p.dir,
    elevation = game.scene:height(p.map, p.x, p.z, p.y),
    block = { tileSize = 16, cellSize = 16, coordinateBase = 0, kind = "tile" } }
end

function methods.party(game, p)
  local out = {}
  for slot, record in ipairs(p.party) do out[slot] = Records.mon(game.cart, record, p) end
  return out
end

-- The player could open the menu now and do it there.
local function idle(game)
  return State.open(game) and game:roaming() and not game.motion and not game.saving
end

function methods.canReorderParty(game, p)
  return #p.party > 1 and idle(game) and true or false
end

function methods.reorderParty(game, p, _, from, to)
  if not idle(game) then return nil, "world is busy" end
  if not p.party[from] or not p.party[to] then return nil, "invalid party slot" end
  if from == to then return true end
  local ok, why = State.swapParty(game, from, to)
  if ok then game:effect(1695) end -- as in the party menu
  return ok, why
end

-- A native flag is its number in the original, 1 to 2911. From 1360 on they
-- say which Trainers were beaten. A mod's own flags can change at any time,
-- like the rest of what it saves; native ones not during a battle or script.
function methods.getFlag(_, p, modId, name)
  local key, problem = UnifiedWorld.modFlagKey(name, modId)
  if problem then return nil, problem end
  if key then return UnifiedWorld.modFlag(p, modId, key) end
  local on = State.flag(p, name)
  if on == nil then return nil, "invalid or unknown flag" end
  return on
end

function methods.setFlag(game, p, modId, name, value)
  if type(value) ~= "boolean" then return nil, "flag value must be boolean" end
  local key, problem = UnifiedWorld.modFlagKey(name, modId)
  if problem then return nil, problem end
  if key then
    local open, why = State.open(game)
    if not open then return nil, why end
    local emit = DSHost.active(game) and Runtime.wants("flag.changed") and Runtime.emit
    return UnifiedWorld.modFlag(p, modId, key, value, emit)
  end
  if State.flag(p, name) == nil then return nil, "invalid or unknown flag" end
  return State.setFlag(game, name, value)
end

function WorldAPI.supports(name)
  if methods[name] then return true end
  return false, "not available on HeartGold yet"
end

-- source is the game or a function that returns it.
function WorldAPI.new(source, modId)
  local facade = {}
  for _, name in ipairs(UnifiedWorld.METHODS) do
    facade[name] = function(_, ...)
      local supported, reason = WorldAPI.supports(name)
      if not supported then return nil, name .. " is " .. reason end
      local game = source
      if type(source) == "function" then game = source() end
      if not game then return nil, "no game" end
      local save = activeSave(game)
      if not save then
        if name == "canReorderParty" then return false end
        return nil, "no adventure is open"
      end
      local ok, result, why = pcall(methods[name], game, save, modId, ...)
      if not ok then return nil, "world operation failed: " .. tostring(result) end
      return result, why
    end
  end
  return facade
end

return WorldAPI
