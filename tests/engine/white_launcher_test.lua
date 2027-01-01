-- Keep both editions installed while exercising the importer and Game5 host.
-- Only the digest, archive contents and scene construction are synthetic.
love = require("tests.love_stub")
local T = require("tests.harness").suite("White launcher")
local env = { POKEPORT_REDUCE_MOTION = "1" }
local getenv = os.getenv
os.getenv = function(key)
  if key:match("^POKEPORT_") then return env[key] end
  return getenv(key)
end
local Version = require("src.core.GameVersion")
local white, black = Version.info("white"), Version.info("black")
local fs = love.filesystem
local raw = ("x"):rep(12) .. "IRAO" .. ("x"):rep(112)
local other = raw:gsub("IRAO", "IRBO")
T.eq(white.romSize, 256 * 1024 * 1024, "untrimmed White cartridge")
T.check(white.inGameSaves and not Version.isStandard("white"), "in-game save handling")
white.romSize, black.romSize = #raw, #other
local file = assert(io.open(white.manifest, "rb"))
fs.write(white.manifest, file:read("*a"))
file:close()
love.data = {
  hash = function(_, bytes)
    if bytes == raw then return white.sha1 end
    if bytes == other then return black.sha1 end
    return ("0"):rep(40)
  end,
  encode = function(_, _, hash) return hash end,
}
local w, h = 1024, 768
love.graphics.getDimensions = function() return w, h end
love.graphics.getPixelDimensions = love.graphics.getDimensions
love.graphics.setLineJoin = function() end
love.graphics.newShader = function() return {} end
local Importer = require("src.import.RomImporter")
local Launch = require("src.core.LaunchOptions")
local View = require("src.import.LauncherView")
local Kit = require("src.ui.kit.Kit")
local Cache = require("src.import.CacheFs")
local Contract = require("src.import.CacheContract")
local Cart = require("src.import.gen5.Cart")
local Fixture = require("tests.gen5._black_cache_fixture")
local slot = "saves/black/slot1.lua"
fs.write(slot, "Black save")
for _, path in ipairs(Cart.files) do fs.write(black.cachePrefix .. path, Fixture.bytes(path)) end
assert(Contract.publish("black", Cache, black.sha1))
local launched
local imp = Importer.new(function(id) launched = id end, { launcher = true, initialTab = "white" })
T.check(imp.ready.black and not imp.ready.white, "Black alone cannot make White playable")
T.eq(imp.romName.white, "pokemon_white.nds", "default DS filename")
T.eq(imp.modScope, "white", "White has its own mod picker")
T.eq(Launch.commandFor("white"), "--game=white", "desktop shortcut")
T.eq(Launch.resolve({"--game=pokemon_white"}), "white", "White alias")
T.eq(Launch.selectSlot("white", "2"), nil, "shortcut cannot override the in-game save")
imp:_switchTab("black")
imp:startData(raw:sub(1, 16), "damaged.NDS")
T.eq(imp.errorVersion, "white", "IRAO routes a truncated drop to White")
T.eq(imp.tab, "white", "failed drop is visible")
T.check(imp.detail:find("White needs a 256 MiB", 1, true), "right file size hint")
imp:startData(raw:sub(1, -2) .. "!", "bad.nds")
T.check(imp.detail:find("English copy of White") and imp.detail:find("SHA%-1"), "White rejects a bad digest")
imp.startPath = function(self, path) self:startData(other, path) end
imp:startLaunchRom("wrong.nds", "white")
T.check(imp.errorVersion == "white" and imp.detail:find("Black, not White"),
  "White shortcut rejects a verified Black cartridge")
T.check(Importer.isReady("black"), "mismatch did not clear Black")
imp.startPath = nil
imp:_importSave("white", "cart.sav")
T.check(imp.saveNotice.white.text:find("Import the White ROM"), "save import requires a cache")
fs.write("baseroms/mislabelled.NDS", raw)
imp:_queueBaseRomScan()
imp:_stepBaseRomScan()
T.check(imp.baseRoms.white, "scanner finds White even when Black is ready")
imp._startExtractThread = function() return false end
package.loaded["src.import.RomExtractorGen5"] = {
  new = function(data, manifest, progress, hash, version)
    T.check(data == raw and manifest.gameCode == "IRAO" and hash == white.sha1, "verified White manifest")
    T.eq(version, "white", "coroutine dispatch preserves edition")
    T.eq(Cache.prefix, "white/", "writes into White cache")
    return { run = function()
      for _, path in ipairs(Cart.filesFor("white")) do
        local bytes = Fixture.bytes(path)
        if path == Cart.fileFor("a/0/0/2") then bytes = bytes:gsub("test", "WHTE") end
        assert(Cache.write(path, bytes))
      end
      progress(1, 1, "White", 1, 1)
    end }
  end,
}
imp:choose("white")
while coroutine.status(imp.worker) ~= "dead" do assert(coroutine.resume(imp.worker)) end
T.check(Importer.isReady("white") and Importer.isReady("black"), "both caches published")
T.check(not launched and not imp.saveNotice.white, "import clears the notice and waits for Play")
for _, size in ipairs({ {1024, 768}, {360, 640} }) do
  w, h = size[1], size[2]
  View.draw(imp)
  local buttons = {}
  for i = 1, Kit._navPrevN do buttons[Kit._nav[i].id] = true end
  T.check(buttons["play-white"] and buttons["carts-white"] and buttons["idsync-white"],
    "White play, custom cart and ID Sync controls at width " .. w)
  T.check(buttons["slot-new-white"] and buttons["sav-import-white"] and not buttons["mods-white"],
    "White launcher slot controls at width " .. w)
end
local Save = require("src.core.SaveData")
local Profile = require("src.core.game5.Profile")
local Serializer = require("src.core.SaveSerializer")
local id = assert(Save.createSlot("white", true))
local player = Profile.new("white")
player.name = "Hilda"
assert(Save.writeSlot("white", id, player))
imp:savesChanged("white")
local original = assert(Save.readSlotSource("white", id))
imp:exportSave("white", "lua", "white", id)
local backup = "exports/white/gen1recomp-white-" .. id .. ".lua"
T.eq(fs.read(backup), original, "backup preserves the original slot")
fs.write("cart.sav", ("x"):rep(524288))
imp:_importSave("white", "cart.sav")
T.check(not imp.saveNotice.white.ok and imp.saveNotice.white.text:find("not a White cartridge save", 1, true),
  "White rejects a file that is no cartridge save")
fs.write("foreign.lua", Serializer.encode(Profile.new("black")))
imp:_importSave("white", "foreign.lua")
T.check(not imp.saveNotice.white.ok and imp.saveNotice.white.text:find("Black"), "White rejects Black backups")
T.check(Save.activeSlot("white") == id and #Save.listSlots("white") == 1, "refused imports leave slots unchanged")
imp:_importSave("white", backup)
local restored = Save.activeSlot("white")
T.check(imp.saveNotice.white.ok and restored ~= id and imp.activeSlot.white == restored, "restored in a new slot")
T.eq(Save.load("white").name, "Hilda", "restored White profile")
T.eq(Save.readSlotSource("white", id), original, "original playthrough unchanged")
imp:gamepadpressed(nil, "start")
T.eq(launched, "white", "gamepad starts White")

local Game5 = require("src.core.Game5")
local launcher, game, fail, exitCode
love.event = { quit = function(code) exitCode = code or 0 end }
local new = Importer.new
Importer.new = function(...) launcher = new(...) return launcher end
function Game5:init(cart, options)
  game = self
  T.check(self.version == "white" and Version.get() == "white", "White session")
  T.check(cart.gameCode == "IRAO" and Cache.prefix == "white/", "White cartridge mounted")
  T.eq(cart:member("a/0/0/2", 0), "WHTE", "reads the White copy of a shared archive")
  if fail then error("synthetic scene failure") end
  self.host, self.field, self.mode = options, {}, "opening"
end
local function boot()
  launcher, game, exitCode = nil, nil, nil
  arg = { "--game=white", "--no-sync" }
  dofile("main.lua")
  love.load(arg)
  -- a shortcut starts its game from the first update
  if not (env.POKEPORT_DRIVER or env.POKEPORT_IMPORT_ONLY) then love.update(0) end
end
local path = white.cachePrefix .. Cart.fileFor("a/0/0/2")
local saved = fs.read(path)
fs.remove(path)
boot()
T.check(not game and launcher.tab == "white" and launcher.returning.white and launcher.ready.black,
  "damaged White prompts for re-import even with a complete Black cache")
env.POKEPORT_DRIVER = "unused.lua"
boot()
T.check(exitCode == 1 and not game, "no verified cache stops an unattended White launch")
env.POKEPORT_DRIVER = nil
fs.write(path, saved)
env.POKEPORT_IMPORT_ONLY = "1"
boot()
T.check(exitCode == 0 and not game, "ready White cache satisfies import-only requests")
env.POKEPORT_IMPORT_ONLY = nil
fail = true
boot()
T.check(game.done and launcher.tab == "white" and launcher.saveNotice.white,
  "failed session returns to White")
T.check(Version.get() == "red" and Cache.prefix == "", "failed session releases the mount")
fail = false
boot()
T.check(game and game.canvas and not exitCode, "direct launch uses Game5")
love.quit()
T.check(game.done and not game.canvas, "quit releases White")
T.eq(fs.read(slot), "Black save", "Black save unchanged")
T.finish()
