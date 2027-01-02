-- Real launcher, main.lua, cache, Game5.new and Game5:load. Replace only
-- scene construction with a read from a tiny synthetic cartridge.
love = require("tests.love_stub")
local T = require("tests.harness").suite("Black session launch")
local env = { POKEPORT_BLACK_RUNTIME = "/unused", POKEPORT_REDUCE_MOTION = "1" }
local getenv, originalRequire = os.getenv, require
os.getenv = function(key)
  if key:match("^POKEPORT_") then return env[key] end
  return getenv(key)
end
local probes = {}
require = function(name)
  local caller = debug.getinfo(2, "S").source
  if name:match("^src%.core%.game5%.native%.") or
      (name == "ffi" and caller:lower():find("game5", 1, true)) then
    probes[#probes+1] = name
    error("unexpected Black dependency " .. name)
  end
  return originalRequire(name)
end
local fs = love.filesystem
local exitCode
love.event = { quit = function(code) exitCode = code or 0 end }
love.graphics.getDimensions = function() return 1024, 768 end
love.graphics.getPixelDimensions = love.graphics.getDimensions
love.graphics.setLineJoin = function() end
love.graphics.newShader = function() return {} end
local Importer = require("src.import.RomImporter")
local Launch = require("src.core.LaunchOptions")
local Version = require("src.core.GameVersion")
local Cache = require("src.import.CacheFs")
local Contract = require("src.import.CacheContract")
local Cart = require("src.import.gen5.Cart")
local Fixture = require("tests.gen5._black_cache_fixture")
local Game5 = require("src.core.Game5")
local launcher, game, fail, loads = nil, nil, false, 0
local new = Importer.new
Importer.new = function(...)
  launcher = new(...)
  return launcher
end
function Game5:init(cart, options)
  game, loads = self, loads + 1
  T.eq(Version.get(), "black", "active version before init")
  T.eq(Cache.prefix, "black/", "active cache before init")
  T.eq(cart:member("a/0/0/2", 0), "test", "reads verified prefixed cache")
  T.check(type(self.returnToLauncher) == "function", "return hook installed")
  if fail then error("synthetic scene failure") end
  self.host, self.field, self.mode = options, {}, "opening"
end
local function boot(...)
  arg = { "--no-sync", ... }
  launcher, exitCode, game = nil, nil, nil
  dofile("main.lua")
  love.load(arg)
  -- a shortcut starts its game from the first update
  if not (env.POKEPORT_DRIVER or env.POKEPORT_IMPORT_ONLY) then love.update(0) end
end
local function stop()
  T.check(game and game.canvas and not game.done, "Game5.load completed")
  local lifecycle = require("src.core.SessionLifecycle")
  lifecycle.endGameSession(game)
  lifecycle.endMountedSession("black")
  Version.set("red")
  Cache.prefix = ""
end
local legacy = "saves/black/full/saves/pokeblack.sav"
local slot = "saves/black/slot1.lua"
fs.write(legacy, "private save")
fs.write(slot, "game save")
boot("--game=black")
T.check(launcher.tab == "black" and not launcher.ready.black, "missing cache opens Black")
env.POKEPORT_DRIVER = "unused.lua"
boot("--game=black")
T.check(exitCode == 1 and not launcher, "no cache cannot strand a driver")
boot("--game=black", "--rom=unavailable.nds")
T.check(exitCode == 1 and launcher.errorVersion == "black", "failed import stops a driver")
env.POKEPORT_DRIVER = nil
for _, path in ipairs(Cart.files) do fs.write("black/" .. path, Fixture.bytes(path)) end
assert(Contract.publish("black", Cache, Version.info("black").sha1))
local file = "black/" .. Cart.fileFor("a/0/0/2")
fs.write(file, "bad")
boot("--game=black")
T.check(launcher.returning.black and not launcher.ready.black, "damaged cache asks for re-import")
T.eq(loads, 0, "no load before cache validation")
fs.write(file, Fixture.bytes(file))
env.POKEPORT_IMPORT_ONLY = "1"
boot("--game=black")
T.check(exitCode == 0 and not game, "complete cache satisfies an import-only request")
env.POKEPORT_IMPORT_ONLY = nil
boot("--game=black", "--launcher")
T.check(launcher.ready.black, "Play is available")
require("src.import.LauncherView").draw(launcher)
T.eq(Launch.selectSlot("black","2"),nil,"Black keeps its in-game slot")
launcher:_importSave("black", "unused.sav")
T.check(launcher.saveNotice.black and not launcher.saveNotice.black.ok, "explains why a missing save cannot be imported")
fs.remove(file)
launcher:play("black")
T.check(not launcher.ready.black and not game, "cache lost after drawing Play is rejected")
fs.write(file, Fixture.bytes(file))
launcher.romSha1 = Version.info("black").sha1
launcher:_completeImport("black", "black/", "test.nds")
T.check(launcher.ready.black and not launcher.saveNotice.black and not game,
  "successful re-import clears the error and waits for Play")
fail = true
boot("--game=black")
T.check(game.done and not exitCode and launcher.tab == "black" and launcher.saveNotice.black,
  "failed load closes the partial game and returns to Black")
T.check(Version.get() == "red" and Cache.prefix == "" and #fs._mounts == 0, "failed session released")
fail = false
launcher:gamepadpressed(nil, "start")
stop()
boot(Launch.commandFor("black"), "--slot=2", "--black-compat", "--rom=unused.nds")
local _, export = love.keypressed("f3", "f3", false)
T.eq(export, "this game has no save to export yet", "F3 in Black explains that there is nothing to export")
local _, import = love.filedropped({ getFilename = function() return "test.SAV" end })
T.eq(import, "unsupported", "Black handles raw saves without opening a native client")
stop()
love.system.getLaunchURI = function() return Launch.uriFor("black") .. "&black-compat=1" end
boot()
stop()
love.system.getLaunchURI = nil
env.POKEPORT_GAME = "black"
boot()
T.check(game and game.canvas, "environment shortcut reached opening")
love.quit()
T.check(game.done and not game.canvas, "direct quit releases the session")
T.eq(loads, 5, "failure, retry, direct, URL and environment use Game5.load")
T.eq(fs.read(legacy), "private save", "private save unchanged")
T.eq(fs.read(slot), "game save", "Game save unchanged")
T.eq(#probes, 0, "no Black runtime or FFI probes")
T.finish()
