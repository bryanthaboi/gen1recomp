-- The native cartridge stays independent of the loader's registry merge.
-- Boot after Cart.cached(), before openSlot captures the mod save defaults.
local ModTargets = require("src.mods.ModTargets")
local Runtime = require("src.mods.Runtime")
local State = require("src.core.game4.State")
local Strings = require("src.core.Strings")
local Logger = require("src.core.Logger")
local ModHost = {}

local function release(loader, failed)
  loader.game = nil
  if Runtime.events == loader.events and Runtime.hooks == loader.hooks then
    Runtime.reset()
    Runtime.safeMode = false
    Strings.load(nil)
    require("src.mods.Gen2Compat").bind(nil)
    require("src.mods.Gen3Compat").bind(nil)
    -- A failed boot continues on the same cartridge. There will be no
    -- endMountedSession to retire these installs before the title opens.
    if failed then
      require("src.mods.LegacyCompat").reset()
      require("src.render.Assets").installLoader(nil)
      require("src.mods.Loader").endSession()
    end
  end
  loader:releaseModInput()
  -- Entry rollback would also delete each mod's saved data. Retire only
  -- the work and listeners that can outlive the session.
  for id in pairs(loader.mods) do
    loader.events:removeOwner(id)
    loader.hooks:removeOwner(id)
    require("src.mods.Job").releaseAll(loader, id)
    require("src.mods.Net").releaseAll(loader, id)
  end
end

function ModHost.start(game)
  if game.mods or not ModTargets.eligible("heartgold", 4) then return end
  local safeMode = Runtime.safeMode
  local loader
  local ok, err = pcall(function()
    loader = require("src.mods.Loader").new({ version = "heartgold", generation = 4 })
    loader.game = game
    local data = {}
    local _, reason = loader:load(data)
    -- One bad entry can return false with a healthy, initialized loader.
    if not loader.initialized then error(reason or "incomplete mod load") end
    local status = loader:status()
    Strings.load(data)
    game.data, game.modStatus, game.mods = data, status, loader
  end)
  if ok then return end

  if loader then
    local cleaned, why = pcall(release, loader, true)
    if not cleaned then Logger.warn("HeartGold mod cleanup failed: %s", tostring(why)) end
  end
  Runtime.safeMode = safeMode -- discovery can fail before the buses install
  Logger.error("HeartGold mods failed to load, continuing without them: %s", tostring(err))
end

-- SessionLifecycle delivers session.ending before reset, and owns unmount.
function ModHost.close(game)
  local loader = game.mods
  if loader and loader.game ~= game then return end
  if loader or game.adopted then State.close(game) end
  if not loader then return end
  game.mods, game.modStatus, game.data = nil, nil, nil
  release(loader)
end

return ModHost
