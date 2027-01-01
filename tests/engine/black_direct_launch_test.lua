-- Exercise shortcut, driver and failed-load dispatch through main.lua.
love = require("tests.love_stub")
local T = require("tests.harness").suite("Black direct launch")
local env = { POKEPORT_BLACK_RUNTIME = "/unused" }
local getenv = os.getenv
os.getenv = function(key)
  if key:match("^POKEPORT_") then return env[key] end
  return getenv(key)
end
local Importer = require("src.import.RomImporter")
local Version = require("src.core.GameVersion")
local Save = require("src.core.SaveData")
local cache = require("src.import.CacheFs")
local ready, fail, loaded, resets, exitCode, tab = false, false, 0, 0
Importer.isReady = function(version) return ready and version == "black" end
Importer.new = function(_, opts) tab = opts.initialTab return {saveNotice={},update=function() end} end
love.event = { quit = function(code) exitCode = code end }
local slots = 0
Save.setActiveSlot = function() slots = slots + 1 end
package.loaded["src.core.Game5"] = {
  new = function(...)
    T.eq(select("#", ...), 1, "Game5 takes only the version, no cartridge path")
    T.eq((...), "black", "Game5 receives the selected version")
    return {
      load = function(self)
        loaded = loaded + 1
        T.eq(Version.get(), "black", "Black selected before loading")
        T.eq(cache.prefix, "black/", "Black cache mounted before loading")
        T.check(type(self.returnToLauncher) == "function", "return hook installed")
        if fail then return false, "synthetic load failure" end
      end,
      reset = function() resets = resets + 1 end,
    }
  end,
}
local function boot(...)
  arg = { "--game=black", "--black-compat", "--slot=2", "--no-sync", ... }
  tab, exitCode = nil, nil
  dofile("main.lua")
  love.load(arg)
  -- a shortcut starts its game from the first update
  if not env.POKEPORT_AUTOPILOT then love.update(0) end
end
boot()
T.eq(tab, "black", "missing cache opens the Black tab")
T.check(loaded == 0 and not exitCode, "interactive launch stays open")
env.POKEPORT_AUTOPILOT = "1"
boot()
T.eq(exitCode, 1, "missing cache stops a scripted launch")
T.check(not tab and loaded == 0, "missing cache cannot hand off")
ready, fail = true, true
boot("--rom=unused.nds")
T.check(exitCode == 1 and not tab, "explicit load rejection stops a scripted launch")
T.check(loaded == 1 and resets == 1, "partial session closed once")
T.check(cache.prefix == "" and Version.get() == "red", "failed mount released")
fail, env.POKEPORT_AUTOPILOT = false, nil
boot("--rom=unused.nds")
T.check(loaded == 2 and not tab and not exitCode, "ready cache goes directly to Game5")
T.eq(slots, 0, "stale slot option cannot switch save scope")
T.finish()
