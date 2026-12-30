local DSHooks = require("src.mods.DSHooks")
local DSHost = require("src.mods.DSHost")
local DSRecords = require("src.mods.DSRecords")
local Logger = require("src.core.Logger")
local Runtime = require("src.mods.Runtime")
local DSMechanics = {}
local host, live = DSHooks.host, DSHooks.live

local function registry(game, name)
  local rows = game and game.data and game.data[name]
  return type(rows) == "table" and next(rows) ~= nil and rows or nil
end
local function named(game, kind, number)
  return number and DSRecords.id(number, kind, game.mods.generation, game.data) or nil
end
local function word(game, group, number)
  local words = game and game.cart and game.cart.words
  return words and words[group] and words[group][number]
end
DSMechanics.registry, DSMechanics.word = registry, word

function DSMechanics.ball(b, id)
  local game = host(b)
  local balls = registry(game, "balls")
  return balls and balls[named(game, "item", id)]
end

local levels = { level = "levelup" }
local seeded = { [4] = {}, [5] = {} }
local natives = { [4] = "src.core.game4.Evolution", [5] = "src.core.game5.Progression" }
function DSMechanics.seedEvolution(generation)
  return function(target, _, owner)
    for number, id in ipairs(DSRecords.rules(generation).evolutions) do
      local function check(game, mon, row, trigger)
        return require(natives[generation]).check(game, mon, number, row.param, trigger or {}) == true
      end
      seeded[generation][id] = check
      target:register(id, { check = check }, owner)
    end
  end
end
DSMechanics.seedEvolution4, DSMechanics.seedEvolution5 = DSMechanics.seedEvolution(4), DSMechanics.seedEvolution(5)

local matched = {}
function DSMechanics.via(method) return matched[method] end

function DSMechanics.evolves(game, mon, method, param, target, via, item, check, kept)
  if not live(game) then return check() end
  local generation = game.mods.generation
  local rules, own = DSRecords.rules(generation), word(game, "evolutionMethods", method)
  local name = own and own.id or rules.evolutions[method] or method
  local row = { method = name, methodId = method, param = param,
    species = named(game, "species", target), speciesId = target }
  if own then row[own.kind] = own.kind == "item" and named(game, "item", param) or param
  elseif rules.evolutionItems[name] then row.item = named(game, "item", param)
  elseif type(name) == "string" and name:find("^EVO_LEVEL") then row.level = param end
  local trigger = { kind = levels[via] or via, item = item and named(game, "item", item) or nil }
  local records = registry(game, "evolution_methods")
  local record = records and records[name]
  local run = check
  if record and record.check ~= seeded[generation][name] then
    run = function()
      if kept then return false end
      local ok, result = pcall(record.check, game, mon, row, trigger)
      if not ok then Logger.error("evolution method %s failed: %s", tostring(name), tostring(result)) end
      return ok and result and true or false
    end
  end
  local out
  if Runtime.wantsHook("evolution.check") then
    out = Runtime.call("evolution.check", function() return run() end, game, mon, row, trigger) == true
  else out = run() end
  if out and own then matched[method] = via end
  return out
end

function DSMechanics.itemEffect(id)
  local game = DSHost.game()
  local name = word(game, "itemEffects", id)
  local effects = name and registry(game, "item_effects")
  return effects and effects[name], game
end

function DSMechanics.listed(id, list, native)
  local record = DSMechanics.itemEffect(id)
  if not record then return nil end
  if record.battle == false then return false end
  if not record.needsTarget then return list == 4 end
  return list == ((native(3) and not native(1)) and 3 or 1)
end

function DSMechanics.battleItems(cart, count)
  local out, words = {}, cart and cart.words and cart.words.itemEffects or {}
  for id in pairs(words) do
    local record = DSMechanics.itemEffect(id)
    if record and record.battle ~= false and count(id) > 0 then out[#out + 1] = id end
  end
  table.sort(out)
  return out
end

function DSMechanics.useItem(id, use)
  local record, game = DSMechanics.itemEffect(id)
  if not record then return nil end
  local item = game.mods.content.items
  local ok, result, messages = pcall(record.use, { data = game.data, save = DSMechanics.save(game), game = game,
    itemId = named(game, "item", id), item = item and item:get(named(game, "item", id)),
    target = use.target, partySlot = use.slot, battle = use.battle, moveIndex = use.move })
  if not ok then
    Logger.error("item_effects use failed: %s", tostring(result))
    return false, {}
  end
  local texts = {}
  for i, text in ipairs(type(messages) == "table" and messages or {}) do texts[i] = tostring(text) end
  return (result == "consumed" or result == "kept") and result or false, texts
end

function DSMechanics.save(game)
  return require(game.mods.generation == 4 and "src.core.game4.Lifecycle" or "src.core.game5.Lifecycle").saveView(game)
end

return DSMechanics
