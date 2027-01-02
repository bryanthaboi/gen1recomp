-- Main-thread state of the self-updater: the saved "needs a full package"
-- notice, and whether leaving a game may wait for the worker.
--   luajit tests/engine/update_check_state.lua

package.path = "./?.lua;./?/init.lua;" .. package.path

local T = require("tests.harness")
local check, eq = T.check, T.eq
_G.love = require("tests.love_stub")

local Json = require("src.link.Json")
local HostShell = require("src.core.HostShell")
local Version = require("src.core.Version")
local RECORD = "updates/full-update.json"

local osName = "Windows"
love.system.getOS = function() return osName end
love.system.installApk = nil

local states, commands, waited
love.thread = {
  newThread = function()
    return { start = function() end, getError = function() end,
      wait = function() waited = waited + 1 end }
  end,
  getChannel = function(name)
    if name == "update_check_state" then
      return { pop = function() return table.remove(states, 1) end }
    end
    return { push = function(_, cmd) commands[#commands + 1] = cmd end }
  end,
}

local function session(record)
  states, commands, waited = {}, {}, 0
  HostShell.restarting = false
  love.filesystem.remove(RECORD)
  if record then love.filesystem.write(RECORD, Json.encode(record)) end
  package.loaded["src.update.Check"] = nil
  return require("src.update.Check")
end

local realEngine = Version.engine
Version.engine = "0.8.0"
local FULL = { name = "gen1recomp-0.9.0-windows.zip", url = "https://example.invalid/full" }
local RECORDED = { version = "0.9.0", reason = "min_shell", full = FULL }

do
  local Check = session(RECORDED)
  Check.start()
  eq(Check.state().status, "checking", "a launch checks even with a saved notice")
  states = { { status = "checking" }, { status = "error", error = "release check failed" } }
  local st = Check.state()
  eq(st.status, "needs_full", "an offline check keeps the saved notice")
  eq(st.latest, "0.9.0", "with its version")
  eq(st.full and st.full.url, FULL.url, "and its package")
  eq((Check.fullUpdateAction() or {}).url, FULL.url, "so the button still works")
end

do
  local Check = session(nil)
  Check.start()
  states = { { status = "checking" }, { status = "error", error = "release check failed" } }
  eq(Check.state().status, "error", "with no saved notice an offline check is an error")
end

do
  Version.engine = "0.9.0"
  local Check = session(RECORDED)
  Check.start()
  states = { { status = "checking" }, { status = "error", error = "release check failed" } }
  eq(Check.state().status, "error", "the notice goes once that version is installed")
  Version.engine = "0.8.0"
end

do
  osName = "Android"
  local record = { version = "0.8.0", reason = "native_installer_missing", full = FULL }
  local Check = session(record)
  eq(Check.state().status, "needs_full", "a package without the installer bridge keeps its notice")
  love.system.installApk = function() end
  Check = session(record)
  eq(Check.state().status, "idle", "one with it does not")
  love.system.installApk = nil
end

do
  love.system.installApk = function() end
  local curl = false
  HostShell.haveCurl = function() return curl end
  local function downloading(status)
    local Check = session(nil)
    Check.start()
    states = { { status = status, latest = "0.9.0" } }
    return Check
  end

  local Check = downloading("downloading")
  eq(Check.blocksExit and Check.blocksExit(), true, "a bridge download cannot be interrupted")
  Check.shutdown()
  eq(commands[#commands].cmd, "quit", "closing the app still tells the worker to quit")
  eq(waited, 0, "but does not wait for the transfer on Android")

  Check = downloading("full_downloading")
  eq(Check.blocksExit and Check.blocksExit(), true, "nor can a bridge download of the app package")
  HostShell.restarting = true
  Check.shutdown()
  eq(waited, 1, "a restart inside the process still joins the worker")

  Check = downloading("uptodate")
  eq(Check.blocksExit and Check.blocksExit(), false, "an idle worker never blocks")
  Check.shutdown()
  eq(waited, 1, "and is joined")

  curl = true
  Check = downloading("downloading")
  eq(Check.blocksExit and Check.blocksExit(), false, "a curl download stops on quit")
  Check.shutdown()
  eq(waited, 1, "so it is joined")
end

Version.engine = realEngine
T.finish("update_check_state")
