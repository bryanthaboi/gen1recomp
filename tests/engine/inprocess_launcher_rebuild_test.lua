package.path = "./?.lua;./?/init.lua;" .. package.path

local T = require("tests.harness")
local check, eq = T.check, T.eq

local file = assert(io.open("main.lua", "rb"))
local main = file:read("*a")
file:close()

local rebuildSource = assert(main:match("local function rebuildLauncherInProcess%([^)]*%).-\nend\n"))

local calls = {}
local function note(name) calls[#calls + 1] = name end

local env = setmetatable({}, { __index = _G })
env.Game = { reset = function() end }
env.applySavedOrientation = function() note("orientation") end
env.applySavedAudioMode = function() note("audio") end
env.makeLauncher = function(opts)
  note("launcher")
  return { opts = opts, ignoreReturningPointer = function() note("pointer") end }
end
env.SessionLifecycle = {
  endGameSession = function() note("endGame") end,
  endMountedSession = function() note("endMounted") end,
}
env.os = setmetatable({ getenv = function(name)
  if name == "POKEPORT_DRIVER" then return "driver.lua" end
  return nil
end }, { __index = os })
env.loadfile = function(path)
  note("driver:" .. path)
  return function() return function() end end
end
local title
env.love = { window = { setTitle = function(t) title = t end } }
local strings
env.require = function(name)
  if name == "src.core.RequireGuard" then return { repair = function() return false end } end
  if name == "src.core.GameVersion" then return { get = function() return "red" end } end
  if name == "src.mods.ModThreads" then return { settle = function() note("settle") return true end } end
  if name == "src.online.Trade" then return {} end
  if name == "src.core.SaveData" then
    return { getCart = function() return nil end, setCart = function() end,
             refreshSlotResolution = function() end }
  end
  if name == "src.core.GameSpeed" then return { setAllowed = function() end } end
  if name == "src.mods.LauncherMods" then return { translationStrings = function() return { HELLO = "hi" } end } end
  if name == "src.core.Strings" then return { load = function(t) strings = t end } end
  if name == "src.core.Version" then return { title = function(t) return t end } end
  error("unexpected module " .. name)
end

local chunk = assert(loadstring(rebuildSource .. "\nreturn rebuildLauncherInProcess, function() return Importer, driverCo, Game end",
  "@main.lua:rebuild"))
setfenv(chunk, env)
local rebuild, state = chunk()
rebuild({ tab = "red" })
local importer, driver, game = state()

local seen = {}
for i, name in ipairs(calls) do seen[name] = seen[name] or i end
check(seen.endGame ~= nil and seen.settle ~= nil and seen.endGame < seen.settle,
  "the game session ends before mod threads are waited on")
check(seen.endMounted ~= nil, "the mounted version session is released")
check(seen.orientation ~= nil, "the saved orientation is applied again")
check(seen.audio ~= nil, "the saved audio mode is applied again, as love.load does")
check(strings and strings.strings and strings.strings.HELLO == "hi", "the launcher strings are preloaded again")
eq(title, "Gen 1 Recompilation Project", "the window title goes back to the launcher's")
check(importer and importer.opts.initialTab == "red", "the launcher is built on the requested tab")
check(seen.pointer ~= nil, "the launcher ignores the pointer that pressed EXIT GAME")
eq(game, nil, "the game handle is dropped")
check(seen["driver:driver.lua"] ~= nil and type(driver) == "thread",
  "a frame driver resumes on the rebuilt launcher, as it does after a restart")

calls = {}
rebuild({}, true)
seen = {}
for i, name in ipairs(calls) do seen[name] = seen[name] or i end
check(seen.endGame == nil and seen.settle == nil, "a session already ended is not ended twice")

T.finish("inprocess launcher rebuild")
