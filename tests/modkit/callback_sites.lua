local FsIo = require("tests.fs_io")

local Sites = {}

local GEN1_DIRS = { "src/battle/", "src/world/", "src/ui/", "src/pokemon/", "src/script/" }

local function isAdapter(path)
  return path:match("^src/mods/Unified") ~= nil
end

-- Only these shared dispatchers are used by both DS hosts. The older
-- engines also use shared modules that the DS games do not call.
local ALL = { [1] = true, [2] = true, [3] = true, [4] = true, [5] = true }
local PATH_GENERATIONS = {
  ["src/core/PlatformHooks.lua"] = ALL,
  ["src/core/SessionLifecycle.lua"] = ALL,
  ["src/mods/AssetTransform.lua"] = ALL,
  ["src/mods/Loader.lua"] = ALL,
  ["src/mods/ManagerState.lua"] = ALL,
  ["src/mods/DSHost.lua"] = { [4] = true, [5] = true },
  ["src/mods/DSScreens.lua"] = { [4] = true, [5] = true },
  ["src/mods/DSMenus.lua"] = { [4] = true, [5] = true },
  ["src/mods/DSArt.lua"] = { [4] = true, [5] = true },
  ["src/mods/DSInput.lua"] = { [4] = true, [5] = true },
  ["src/mods/DSAudio.lua"] = { [4] = true, [5] = true },
  ["src/mods/DSRender.lua"] = { [4] = true, [5] = true },
  ["src/render/GameViewport.lua"] = ALL,
  ["src/render/Zoom.lua"] = ALL,
  ["src/mods/DSFishing.lua"] = { [4] = true, [5] = true },
  ["src/mods/DSWorld.lua"] = { [4] = true, [5] = true },
  ["src/mods/DSScripts.lua"] = { [4] = true, [5] = true },
  ["src/mods/DSSpeech.lua"] = { [4] = true, [5] = true },
  ["src/mods/DSHooks.lua"] = { [4] = true, [5] = true },
  ["src/mods/DSBattle.lua"] = { [4] = true, [5] = true },
  ["src/mods/DSMechanics.lua"] = { [4] = true, [5] = true },
  ["src/ui/ListMenu.lua"] = { [1] = true, [4] = true, [5] = true },
  ["src/ui/NamingScreen.lua"] = { [1] = true, [4] = true, [5] = true },
  ["src/ui/LevelDisplay.lua"] = { [1] = true, [2] = true, [3] = true },
  ["src/pokemon/Sprites.lua"] = { [1] = true, [2] = true },
  ["src/core/Game.lua"] = { [1] = true },
  ["src/link/LinkState.lua"] = { [1] = true },
  ["src/link/Protocol.lua"] = { [1] = true },
}

function Sites.generations(path)
  if PATH_GENERATIONS[path] then return PATH_GENERATIONS[path] end
  if path:find("/gen2/", 1, true) or path:find("Game2", 1, true)
      or path == "src/link/LinkBattle2.lua" or path == "src/mods/Gen2Compat.lua" then
    return { [2] = true }
  end
  if path:find("game3", 1, true) or path:find("Game3", 1, true)
      or path == "src/mods/Gen3Compat.lua" then return { [3] = true } end
  if path:find("game4", 1, true) or path:find("Game4", 1, true)
      or path:find("/gen4/", 1, true) or path == "src/mods/Gen4Compat.lua" then
    return { [4] = true }
  end
  if path:find("game5", 1, true) or path:find("/gen5/", 1, true) then
    return { [5] = true }
  end
  if path == "src/link/LinkBattle.lua" or path == "src/render/BattleTransition.lua" then
    return { [1] = true }
  end
  for _, dir in ipairs(GEN1_DIRS) do
    if path:sub(1, #dir) == dir then return { [1] = true } end
  end
  return { [1] = true, [2] = true, [3] = true }
end

function Sites.collect(path, text, found)
  found = found or { events = {}, hooks = {}, files = { events = {}, hooks = {} } }
  found.files = found.files or { events = {}, hooks = {} }
  found.files.events = found.files.events or {}
  found.files.hooks = found.files.hooks or {}
  if isAdapter(path) then return found end
  text = tostring(text or ""):gsub("%-%-[^\n]*", "")
  for fn, name in text:gmatch("[%w_]+[.:](%a+)%(%s*\"([%l][%l%d_]*%.[%l%d_.]+)\"") do
    local surface = (fn == "call" or fn == "wantsHook") and "hooks"
      or (fn == "emit" or fn == "wants") and "events" or nil
    if surface then
      local set = found[surface][name] or {}
      found[surface][name] = set
      local byPath = found.files[surface][name] or {}
      found.files[surface][name] = byPath
      byPath[path] = true
      for gen in pairs(Sites.generations(path)) do set[gen] = true end
    end
  end
  return found
end

function Sites.scan(root)
  local found = { events = {}, hooks = {}, files = { events = {}, hooks = {} } }
  for _, path in ipairs(FsIo.luaFilesUnder(root or "src")) do
    if not isAdapter(path) then
      local file = io.open(path, "rb")
      local text = file:read("*a")
      file:close()
      Sites.collect(path, text, found)
    end
  end
  return found
end

return Sites
