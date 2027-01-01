-- Exercise the launcher, cache publication, scoped settings and main.lua's
-- handoff to Game4 with a synthetic ROM and cartridge save.
love = require("tests.love_stub")
local T = require("tests.harness").suite("SoulSilver launcher")
local Version = require("src.core.GameVersion")
local Launch = require("src.core.LaunchOptions")
local fs = love.filesystem
local ss, hg = Version.info("soulsilver"), Version.info("heartgold")
local function bytes(code) return ("x"):rep(12) .. code .. ("x"):rep(112) end
local silver, gold = bytes("IPGE"), bytes("IPKE")
ss.romSize, hg.romSize = #silver, #gold
local f = assert(io.open(ss.manifest, "rb"))
fs.write(ss.manifest, f:read("*a"))
f:close()
love.data = {
  hash = function(_, data) return data == silver and ss.sha1 or data == gold and hg.sha1 or ("0"):rep(40) end,
  encode = function(_, _, digest) return digest end,
}
love.graphics.getDimensions = function() return 1024, 768 end
love.graphics.getPixelDimensions = love.graphics.getDimensions
love.graphics.setLineJoin = function() end
love.graphics.newShader = function() return {} end

local Importer = require("src.import.RomImporter")
local Contract = require("src.import.CacheContract")
local Cache = require("src.import.CacheFs")
local View = require("src.import.LauncherView")
local Kit = require("src.ui.kit.Kit")
local Settings = require("src.import.LauncherSettings")
local files = require("tests.gen4.support.heartgold_tables")()
local osName = love.system.getOS
for _, platform in ipairs({"Android", "iOS"}) do
  love.system.getOS = function() return platform end
  fs.write("picked_rom.gb", silver:sub(1,16))
  local resumed = Importer.new(nil, {launcher=true, initialTab="red", reduceMotion=true})
  T.eq(resumed.tab, "soulsilver", platform .. " reports a rejected pick on the right panel after restart")
  T.check(resumed.detail:find("SoulSilver needs a 128 MiB", 1, true), platform .. " error uses the cartridge header")
  T.eq(fs.getInfo("picked_rom.gb"), nil, platform .. " drops the rejected pick")
end
love.system.getOS = osName
local launched
local imp = Importer.new(function(id) launched = id end, {launcher=true, initialTab="red", reduceMotion=true})
T.eq(imp.romName.soulsilver, "pokemon_soulsilver.nds", "default filename")
imp:startData(silver:sub(1,16), "mislabeled.nds")
T.eq(imp.errorVersion, "soulsilver", "a truncated IPGE header selects the right error panel")
T.check(imp.detail:find("SoulSilver needs a 128 MiB", 1, true), "right file size hint")
imp:startData(bytes("IPGE"):sub(1,-2) .. "!", "cart.nds")
T.check(imp.detail:find("US or European English copy of SoulSilver", 1, true), "reject incorrect digest")
imp.chooseVersion = "black"
imp:startData("truncated", "no-header.nds")
T.eq(imp.errorVersion, "soulsilver", "unknown header uses the current DS tab over a stale picker")
imp._launchRom = { version = "soulsilver" }
imp:startData(gold, "SoulSilver.nds")
T.check(imp.workState == "error" and imp.detail:find("HeartGold"), "explicit game rejects a different ROM")

package.loaded["src.import.RomExtractorGen4"] = {
  new = function(data, manifest, progress, hash, version)
    T.eq(version, "soulsilver", "version forwarded to worker")
    T.eq(manifest.gameCode, "IPGE", "SoulSilver manifest")
    T.check(hash == ss.sha1 and data == silver, "verified payload")
    return { run = function()
      for _, path in ipairs(Contract.requiredFilesFor(version)) do
        assert(Cache.write(path, files[path] or "synthetic cache entry"))
      end
      progress(1, 1, "Importing SoulSilver", 1, 1)
    end }
  end,
}
imp._startExtractThread = function() return false end
imp:startData(silver, "HeartGold.NDS")
while coroutine.status(imp.worker) ~= "dead" do assert(coroutine.resume(imp.worker)) end
T.check(Importer.isReady("soulsilver") and not Importer.isReady("heartgold"), "independent caches")
T.eq(View.currentGame(imp).id, "soulsilver", "selected by digest")
T.eq(imp.modScope, "soulsilver", "Mods follows SoulSilver")
View.draw(imp)
local controls = {}
for i=1,Kit._navPrevN do controls[Kit._nav[i].id] = true end
for _,action in ipairs({"play", "manage", "carts", "idsync", "slot-new"}) do
  T.check(controls[action.."-soulsilver"], action.." action available")
end
T.check(controls["sav-import-soulsilver"], "SoulSilver offers cartridge save import")
T.check(not controls["mods-soulsilver"] and not controls["settings-soulsilver"], "Mods and Settings stay in the top bar")
imp:gamepadpressed(nil, "start")
T.eq(launched, "soulsilver", "Play starts SoulSilver")
local opts = Settings.open(nil, "soulsilver")
local volume = Settings.audioRows(opts.opts, 4, "soulsilver").musicVol
local before = opts.opts.musicVol
volume.step(before == 0 and 1 or -1)
assert(opts.save())
local saved = Settings.open(nil, "heartgold").opts
T.check(saved.soulsilverMusicVol ~= nil and saved.soulsilverMusicVol ~= before, "volume persisted")
T.check(saved.musicVol == before and not saved.heartgoldMusicVol, "other volume settings untouched")

local Save = require("src.core.SaveData")
local WebClip = require("src.core.WebClip")
for _, info in ipairs({hg, ss}) do
  local art = assert(io.open(info.cartLabel, "rb"))
  local bytes = art:read("*a")
  art:close()
  fs.write(info.cartLabel, bytes)
  love.system.installWebClip = function(title, url, icon)
    T.eq(title, "Pokémon " .. info.label, "iOS Home Screen label")
    T.eq(Launch.parseURI(url).game, info.id, "iOS shortcut launches the right edition")
    T.check(icon == bytes, "iOS shortcut uses the launcher's cartridge art")
    return true
  end
  T.check(WebClip.install(info.id), "iOS shortcut installed")
  love.system.installWebClip = nil
  assert(Save.createSlot(info.id, true))
  assert(Save.createSlot(info.id))
  T.eq(Launch.commandFor(info.id, "slot2"), "--game=" .. info.id .. " --slot=slot2", "slot shortcut")
  T.eq(Launch.selectSlot(info.id, "2"), "slot2", "select by slot number")
  T.eq(Launch.selectSlot(info.id, "slot9"), nil, "missing slot ignored")
  T.eq(Save.activeSlot(info.id), "slot2", "missing slot preserves the prior selection")
  T.eq(Launch.selectSlot(info.id, "slot1"), "slot1", "select by slot ID")
end

assert(Save.writeSlot("soulsilver", "slot1",
  { engine="game4", version="soulsilver", name="LYRA", party={}, playtime=120, caught={["1"]=true} }))
imp:savesChanged("soulsilver")
View.draw(imp)
require("tests.engine._johto_launcher_saves")(T, imp, "soulsilver")

local game
package.loaded["src.core.Game4"] = { new = function(version)
  T.eq(version, "soulsilver", "explicit Game4 variant")
  return { load = function(self)
    game = self
    T.eq(Version.get(), "soulsilver", "selected before load")
    T.eq(Cache.prefix, "soulsilver/", "mounted before load")
    T.eq(Save.activeSlot("soulsilver"), "slot2", "slot selected before Continue")
    T.eq(Save.activeSlot("heartgold"), "slot1", "HeartGold slot selection left alone")
  end }
end }
T.eq(Launch.commandFor("soulsilver"), "--game=soulsilver", "shortcut")
T.eq(Launch.resolveRequest({"--game=soul_silver"}).game, "soulsilver", "alias")
arg = {"--game=ss", "--slot=slot2", "--no-sync"}
dofile("main.lua")
love.load(arg)
T.check(not game, "love.load only queues the shortcut")
love.update(0)
T.check(game and type(game.returnToLauncher) == "function", "shortcut reached Game4")
-- An explicit import path takes the scripted boot path even with a warm cache.
-- Continue should still see the shortcut's slot before Game4:load.
Save.setActiveSlot("soulsilver", "slot1")
local getenv = os.getenv
os.getenv = function(key)
  if key == "POKEPORT_IMPORT_ROM" then return "SoulSilver.nds" end
  return getenv(key)
end
game = nil
arg = {"--game=ss", "--slot=2", "--no-sync"}
dofile("main.lua")
love.load(arg)
os.getenv = getenv
T.check(game ~= nil, "scripted shortcut reached Game4")
T.finish()
