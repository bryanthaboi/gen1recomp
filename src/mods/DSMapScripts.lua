local DSHost = require("src.mods.DSHost")
local Logger = require("src.core.Logger")
local Runtime = require("src.mods.Runtime")
local DSMapScripts = {}

local worlds = { [4] = "src.world.game4.WorldAPI", [5] = "src.world.game5.WorldAPI" }
local views = setmetatable({}, { __mode = "k" })
local won = setmetatable({}, { __mode = "k" })

local function world(game) return require(worlds[game.mods.generation]).world end

DSMapScripts.world = world

function DSMapScripts.active(game)
  local chains = game.data and game.data.map_scripts
  return chains and next(chains) ~= nil and game.player and DSHost.active(game) and true or false
end

local function view(game, map)
  if not DSMapScripts.active(game) then return nil end
  local chain = game.data.map_scripts[map or world(game).name(game, game.player.map)]
  if not chain or #chain == 0 then return nil end
  if not views[chain] then
    local value, sources = require("src.script.MapScripts").compose(map or world(game).name(game, game.player.map), chain)
    views[chain] = { value = value, sources = sources }
  end
  return views[chain]
end

local function call(game, hook, ...)
  local found = view(game)
  local handler = found and found.value[hook]
  return handler and handler(game, world(game).overworld(game), ...)
end

function DSMapScripts.handles(game, map, hook)
  local found = view(game, map)
  return found and found.value[hook] ~= nil or false
end

local function answer(game, key, target)
  local found = view(game)
  local script = found and found.value.talk[key]
  if not script then return false end
  local source = found.sources.talk[key]
  local owner = source and source.modId
  local previous, view = Runtime.currentMod, world(game).overworld(game)
  local ok, why
  if type(script) == "function" then
    Runtime.currentMod = owner
    ok, why = pcall(script, game, view, target, function() end)
    Runtime.currentMod = previous
  else
    ok, why = require("src.mods.DSScripts").queue(world(game), game, owner, script, nil, target ~= nil)
  end
  if ok then return true end
  Logger.error("map script talk.%s [%s]: %s", key, tostring(owner), tostring(why))
  Runtime.reportError(owner, tostring(why))
  return false
end

local function keys(game, map, id) 
  return tostring(id), tostring(world(game).name(game, map)) .. "_obj_" .. tostring(id)
end

function DSMapScripts.talk(game, target)
  local id, ref = keys(game, game.player.map, target.id)
  return answer(game, id, target) or answer(game, ref, target)
end

function DSMapScripts.speaks(game, map, target)
  local found = game.player.map == map and view(game)
  if not found then return false end
  local id, ref = keys(game, map, target.id)
  return (found.value.talk[id] or found.value.talk[ref]) ~= nil
end

function DSMapScripts.reads(game, map, x, y)
  local found = game.player.map == map and view(game)
  return found and found.value.talk[("sign:%d,%d"):format(x, y)] ~= nil or false
end

function DSMapScripts.sign(game, x, y) return answer(game, ("sign:%d,%d"):format(x, y)) end
function DSMapScripts.entered(game, from) call(game, "onEnter", from) end
function DSMapScripts.boulder(game, object) call(game, "onBoulderMoved", object) end

function DSMapScripts.stepped(game)
  local p = game.player
  return call(game, "onStep", p.x, p.z or p.y) and true or false
end

function DSMapScripts.interact(game, x, y) return call(game, "onInteract", x, y) and true or false end

function DSMapScripts.won(game)
  if DSMapScripts.handles(game, nil, "onVictory") then won[game] = game.player.map end
end

function DSMapScripts.update(game)
  if not won[game] or not world(game).idle(game) then return end
  local here = won[game] == game.player.map
  won[game] = nil
  if here then call(game, "onVictory") end
end

return DSMapScripts
