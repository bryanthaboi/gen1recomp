-- When main.lua starts, keeps and hands over a launch request.  Runs the real
-- main.lua callbacks; only the game boot, the launcher and the pre-boot stage's
-- collaborators are stubbed.
--   luajit tests/engine/launch_request_lifecycle.lua

package.path = "./?.lua;./?/init.lua;" .. package.path

local T = require("tests.harness")
local check, eq = T.check, T.eq
_G.love = require("tests.love_stub")

local osName = "Windows"
love.system.getOS = function() return osName end
love.event = love.event or {}
love.event.quit = function() end

local HostShell = require("src.core.HostShell")
local RomImporter = require("src.import.RomImporter")
local SaveSerializer = require("src.core.SaveSerializer")
local LaunchOptions = require("src.core.LaunchOptions")
RomImporter.isReady = function() return true end
package.loaded["src.update.Boot"] = { run = function() return false end }
package.loaded["src.core.G1RFolder"] = { ensure = function() return false end }
LaunchOptions.pollURI = function() return nil end

local MARKER = "relaunch_to_launcher.txt"

-- main.lua keeps its state in locals, reached through its callbacks' upvalues.
local function findUpvalue(fn, name, seen)
  seen = seen or {}
  if seen[fn] then return nil end
  seen[fn] = true
  local nested = {}
  for i = 1, 200 do
    local n, value = debug.getupvalue(fn, i)
    if n == nil then break end
    if n == name then return fn, i, value end
    if type(value) == "function" and debug.getinfo(value, "S").source == "@main.lua" then
      nested[#nested + 1] = value
    end
  end
  for _, inner in ipairs(nested) do
    local owner, i, value = findUpvalue(inner, name, seen)
    if owner then return owner, i, value end
  end
end

local function locate(name)
  for _, fn in ipairs({ love.load, love.update, love.quit, love.handlers.intent_game }) do
    local owner, i, value = findUpvalue(fn, name)
    if owner then return owner, i, value end
  end
  error("main.lua has no reachable local " .. name)
end
local function getLocal(name) local _, _, value = locate(name) return value end
local function setLocal(name, value)
  local owner, i = locate(name)
  debug.setupvalue(owner, i, value)
end

local booted, bootError
local function fresh(argv)
  love.filesystem.remove(MARKER)
  love.filesystem.remove("launch_update.txt")
  HostShell.restarting = false
  package.loaded["src.update.Check"] = nil
  _G.arg = argv or {}
  love.handlers = {}
  assert(loadfile("main.lua"))()
  booted, bootError = {}, nil
  setLocal("bootGame", function(version)
    if bootError then error(bootError, 0) end
    booted[#booted + 1] = version
  end)
  setLocal("makeLauncher", function() return { update = function() end } end)
end

-- One pre-boot stage that waits until the test moves it along.
local syncing = { state = { enabled = true }, linked = function() return true end,
  syncNow = function() end, update = function() end }
local SyncEngine = require("src.sync.SyncEngine")
SyncEngine.shared = function() return syncing end
HostShell.canHttpRequest = function() return true end

-- ------- a shortcut's game load stays out of the update handoff

do
  syncing.state.enabled = false
  fresh({ "--game=red" })
  bootError = "this game cannot load"
  local ok, err = pcall(love.load, {})
  check(ok, "love.load survives a game that cannot load: " .. tostring(err))
  ok, err = pcall(love.update, 0)
  check(not ok and tostring(err):find("this game cannot load", 1, true) ~= nil,
    "the load error surfaces from the first update instead")

  fresh({ "--game=red" })
  love.load({})
  eq(#booted, 0, "love.load starts no game")
  love.update(0)
  eq(booted[1], "red", "the first update does")
  love.update(0)
  eq(#booted, 1, "once")
end

do
  fresh({})
  love.filesystem.write(MARKER, SaveSerializer.encode({
    request = { game = "blue", tasks = {} } }))
  bootError = "this game cannot load"
  check((pcall(love.load, {})), "a request handed over by a restart waits too")
  bootError = nil
  love.update(0)
  eq(booted[1], "blue", "and starts from the first update")
end

-- ------- --update keeps the shortcut across a restart without arguments

do
  fresh({ "--game=blue", "--slot=2", "--update" })
  local restarts = 0
  local realRestart = HostShell.restart
  HostShell.restart = function() restarts = restarts + 1 end
  local Version = require("src.core.Version")
  local realDev = Version.isDev
  Version.isDev = function() return false end
  love.filesystem.isFused = function() return true end
  package.loaded["src.update.Check"] = {
    start = function() end, download = function() end,
    state = function() return { status = "ready" } end,
    blocksExit = function() return false end,
  }
  love.load({})
  love.update(0.1)
  love.update(0.1)
  Version.isDev = realDev
  HostShell.restart = realRestart
  eq(restarts, 1, "a downloaded update restarts")
  local handoff = SaveSerializer.decode(love.filesystem.read(MARKER) or "", { maxBytes = 65536 })
  local request = type(handoff) == "table" and handoff.request or {}
  eq(request.game, "blue", "the restart carries the game")
  eq(request.slot, "2", "and the slot")
  eq(request.tasks and request.tasks.update, false, "but does not update again")

  local body = love.filesystem.read(MARKER)
  fresh({})
  if body then love.filesystem.write(MARKER, body) end
  love.load({})
  love.update(0)
  eq(booted[1], "blue", "a new process with no arguments boots that game")
end

-- ------- requests that arrive while something else owns the window

do
  syncing.state.enabled = true
  syncing.phase = "checking"
  fresh({ "--game=red" })
  love.load({})
  love.update(0)
  check(getLocal("Prelaunch") ~= nil, "the shortcut waits in its save sync")
  love.handlers.intent_game("blue")
  syncing.phase = "idle"
  for _ = 1, 4 do love.update(0.1) end
  eq(#booted, 1, "one game boots")
  eq(booted[1], "blue", "the one asked for last")
  syncing.state.enabled = false
end

for _, overlay in ipairs({ "editorMode", "TouchEditor", "Studio" }) do
  fresh({})
  local stub = { update = function() end }
  setLocal(overlay, overlay == "editorMode" or stub)
  setLocal("EditorApp", stub)
  love.handlers.intent_game("red")
  love.update(0)
  eq(#booted, 0, "no game starts behind " .. overlay)
  setLocal(overlay, overlay ~= "editorMode" and nil)
  love.update(0)
  eq(booted[1], "red", "it starts once " .. overlay .. " is closed")
end

-- ------- leaving a game while the update worker cannot be interrupted

for _, blocked in ipairs({ true, false }) do
  fresh({})
  osName = "Android"
  _G.POKEPORT_LOOP_RESTART = true
  local realRestart = HostShell.restart
  local restarts, rebuilt, ended = 0, 0, 0
  HostShell.restart = function() restarts = restarts + 1 end
  package.loaded["src.update.Check"] = { blocksExit = function() return blocked end }
  setLocal("Game", {})
  setLocal("rebuildLauncherInProcess", function() rebuilt = rebuilt + 1 end)
  setLocal("endProcessOnce", function() ended = ended + 1 end)
  eq(love.quit(), true, "closing a game returns to the launcher")
  eq(rebuilt, blocked and 1 or 0, blocked and "in this process while a native download runs"
    or "not in this process when nothing blocks")
  eq(ended, blocked and 0 or 1, blocked and "without joining the worker" or "joining the worker")
  eq(restarts, blocked and 0 or 1, blocked and "or restarting" or "and restarting")
  HostShell.restart = realRestart
  _G.POKEPORT_LOOP_RESTART = nil
  osName = "Windows"
end

T.finish("launch_request_lifecycle")
