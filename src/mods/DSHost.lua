-- The two DS hosts use the normal loader and sandbox. Neither imports a
-- Gen 1 dataset. Cartridge state belongs to the individual game adapter.
local GameSpeed = require("src.core.GameSpeed")
local GameVersion = require("src.core.GameVersion")
local Logger = require("src.core.Logger")
local ModTargets = require("src.mods.ModTargets")
local Runtime = require("src.mods.Runtime")
local Strings = require("src.core.Strings")
local DSHost = {}
local opened

-- A callback queued by the previous game must never reach this session.
function DSHost.active(game)
  local loader = game.mods
  if loader and loader.game == game and loader.events == Runtime.events
      and loader.hooks == Runtime.hooks then return loader end
end

function DSHost.game() return opened and DSHost.active(opened) and opened or nil end

local function release(loader, abort)
  loader.game = nil
  if Runtime.events == loader.events and Runtime.hooks == loader.hooks then
    Runtime.reset()
    Runtime.safeMode = false
    Strings.load(nil)
    require("src.mods.Gen2Compat").bind(nil)
    require("src.mods.Gen3Compat").bind(nil)
    -- On startup failure or a vanilla boot there is no immediate unmount.
    -- Undo the loader's global installations before presenting the title.
    if abort then
      require("src.mods.LegacyCompat").reset()
      require("src.render.Assets").installLoader(nil)
      require("src.mods.Loader").endSession()
    end
  end
  loader:releaseModInput()
  -- Entry rollback would also delete each mod's saved data. Retire only
  -- work and listeners that can outlive the session.
  for id in pairs(loader.mods) do
    loader.events:removeOwner(id)
    loader.hooks:removeOwner(id)
    require("src.mods.Job").releaseAll(loader, id)
    require("src.mods.Net").releaseAll(loader, id)
  end
end

function DSHost.start(game, version)
  local generation = GameVersion.generation(version)
  if game.mods then return end
  local Pipelines = package.loaded["src.render.Pipelines"]
  if Pipelines then Pipelines.install({}, generation) end
  if not ModTargets.eligible(version, generation) then return end
  local safeMode = Runtime.safeMode
  local loader
  local ok, err = pcall(function()
    loader = require("src.mods.Loader").new({ version = version, generation = generation })
    loader.game = game
    local data = {}
    require("src.mods.DSRecords").bind(data, game)
    local content = require("src.mods.DSContent").bind(data, game, generation)
    local _, reason = loader:load(data)
    if #require("src.core.game4.TypeList").list() > 0 then
      content:codec().type_chart.drop(content, nil, loader.content.type_chart.ops)
    end
    -- a mod whose entry failed leaves its species and moves without a record
    if #require("src.core.game" .. generation .. ".Species").list(game.cart) > 0 then
      content:codec().pokemon.drop(content, nil, loader.content.pokemon.ops)
    end
    if #require("src.core.game4.MoveList").list() > 0 then
      content:codec().moves.drop(content, nil, loader.content.moves.ops)
    end
    if #require("src.core.game4.ItemList").list() > 0 then
      content:codec().items.drop(content, nil, loader.content.items.ops)
    end
    -- One bad entry can return false with healthy siblings still running.
    if not loader.initialized then error(reason or "incomplete mod load") end
    local status = loader:status()
    -- The unmodded path must not attach metadata or gate ordinary saves.
    if #status.loaded == 0 then return end
    Strings.load(data)
    game.data, game.modStatus, game.mods = data, status, loader
    opened = game
    if game.editor then return end
    require("src.mods.DSScreens").start(game)
    require("src.mods.DSPipelines").start(game)
    require("src.mods.DSFont").install(data.font)
  end)
  if ok and game.mods then return end
  if loader then
    local cleaned, why = pcall(release, loader, true)
    if not cleaned then Logger.warn("%s mod cleanup failed: %s", version, tostring(why)) end
  end
  Runtime.safeMode = safeMode
  if not ok then
    Logger.error("%s mods failed to load, continuing without them: %s", version, tostring(err))
  end
end

function DSHost.ready(game)
  if DSHost.active(game) and Runtime.wants("game.ready") then
    Runtime.emit("game.ready", { game = game })
  end
end

local function noop() end

function DSHost.step(game, dt)
  if game.data and game.data.map_scripts then require("src.mods.DSMapScripts").update(game) end
  if DSHost.active(game) and Runtime.wantsHook("input.step") then
    Runtime.call("input.step", noop, game, dt)
  end
end

function DSHost.speed(game, vanilla)
  if DSHost.active(game) and Runtime.wantsHook("core.logic_speed") then
    return GameSpeed.clamp(Runtime.call("core.logic_speed", vanilla, game))
  end
  return vanilla(game)
end

function DSHost.hud(game, viewport)
  if DSHost.active(game) and Runtime.wantsHook("render.hud") then
    local fence = require("src.render.GraphicsFence")
    fence.call(Runtime.call, "render.hud", noop, game, viewport(game))
  end
end

-- SessionLifecycle emits session.ending before reset and owns the unmount.
function DSHost.close(game)
  local loader = game.mods
  if not loader or loader.game ~= game then return end
  require("src.mods.DSFont").install()
  require("src.mods.DSPipelines").stop(game)
  require("src.mods.DSScreens").stop(game)
  game.mods, game.modStatus, game.data = nil, nil, nil
  if opened == game then opened = nil end
  release(loader)
  -- The launcher reads saves after this without the mod.
  require("src.core.game" .. loader.generation .. ".Species").reset()
  if loader.generation == 4 then
    for _, list in ipairs({ "MoveList", "ItemList", "TypeList" }) do require("src.core.game4." .. list).reset() end
  end
end

return DSHost
