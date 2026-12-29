-- A ready --game shortcut bypasses RomImporter:play. Exercise the real
-- main.lua entry point without opening a window, cart or native worker.
love = require("tests.love_stub")
local T = require("tests.harness").suite("Black direct launch")
local env = {}
local getenv = os.getenv
os.getenv = function(key)
  if key:match("^POKEPORT_") then return env[key] end
  return getenv(key)
end
arg = { "--game=black", "--black-compat", "--rom=Black.nds", "--no-sync" }
dofile("main.lua")
local Importer = require("src.import.RomImporter")
local Client = require("src.core.game5.native.Client")
local tab, runtime, loaded, exitCode
Importer.isReady = function(version) return version == "black" end
Importer.new = function(_, opts) tab = opts.initialTab return {} end
Client.locate = function() return runtime, "Missing test runtime" end
love.event = { quit = function(code) exitCode = code end }
package.loaded["src.core.game5.native.Game"] = {
  new = function(paths, rom)
    T.check(paths == runtime and paths ~= nil, "pass the located worker to the native host")
    T.eq(rom, "Black.nds", "forward the selected cartridge")
    return { load = function() loaded = true end }
  end,
}

love.load(arg)
T.eq(tab, "black", "missing runtime keeps a direct launch on the Black tab")
T.check(not loaded and not exitCode, "interactive launch stays open without starting a game")
tab, env.POKEPORT_DRIVER = nil, "driver.lua"
love.load(arg)
T.eq(exitCode, 1, "a scripted launch without the worker cannot hang at the launcher")
T.check(not tab and not loaded, "no handoff when the worker is missing")

env.POKEPORT_DRIVER, exitCode = nil, nil
runtime = { core = "/worker/black-core", lib = "/worker/libblack.dylib" }
love.load(arg)
T.check(loaded and not tab and not exitCode, "the native game starts directly")
T.finish()
