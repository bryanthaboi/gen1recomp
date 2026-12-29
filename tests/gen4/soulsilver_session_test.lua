-- Launcher, title, mods and saves for both cartridges in the same process.
-- The fixture keeps every file, including the seeded HeartGold slot, in memory.
local T = require("tests.harness").suite("SoulSilver session")
local Session = require("tests.support.heartgold_session")
local c = Session.start({canRestart=false})
local SaveData = c.SaveData
local Actors = require("src.core.game4.Actors")
local Profile = require("src.core.game4.Profile")
local SaveCheck = require("src.core.game4.SaveCheck")
local gold, silver = "heartgold", "soulsilver"
local goldPath = SaveData.saveFilename(gold)
local original = assert(c.files[goldPath])

for _, version in ipairs({gold, silver, "gen4"}) do
  local root = "mods/probe_" .. version .. "/"
  c.files[root .. "manifest.json"] = ([[
    {"id":"probe_%s","name":"Probe","version":"1.0.0","api":3,"games":["%s"],"entry":"main.lua"}
  ]]):format(version, version)
  c.files[root .. "main.lua"] = [[
    local mod = ...
    mod.exports.write = function(tag) return mod.storage:write(mod.game, "test", {tag=tag}) end
    mod.exports.read = function() return mod.storage:read(mod.game, "test") end
  ]]
end

local function play(version, other)
  local game = c.play(version)
  T.eq(c.GameVersion.get(), version, "active cartridge")
  T.eq(game.version, version, "Game4 version")
  T.eq(game.cart.version, version, "cartridge reader")
  local mods = assert(game.mods)
  T.eq(mods.version, version, "mod host version")
  T.check(mods.exports["probe_" .. version], "mod for this cartridge")
  T.eq(mods.exports["probe_" .. other], nil, "mod for the other cartridge skipped")
  return game, assert(mods.exports.probe_gen4)
end

local game, probe = play(silver, gold)
T.eq(game.title.save, nil, "no Continue from HeartGold")
game.title = nil
game:newGame(Actors.female, "Lyra")
T.eq(game.player.version, silver, "New Game tags the correct edition")
T.check(SaveCheck.check(game.cart, game.player, game.world), "save can be continued on this cart")
local old = assert(SaveData.load(gold))
T.eq(Profile.refusal(game.world, old, silver), "content", "wrong edition cannot Continue")
T.eq(Profile.refusal(game.world, game.player, gold), "content", "reverse mismatch cannot Continue")
T.check(not SaveCheck.check(game.cart, old, game.world), "wrong edition cannot be written")
T.check(not SaveCheck.check({version=gold}, game.player, game.world), "reverse mismatch cannot be written")
game.player.version = gold
T.check(not game:write(), "a mistagged player cannot overwrite the other edition")
game.player.version = silver
T.check(probe.write("Lyra"), "independent SoulSilver mod storage")
T.check(game:write(), "first save")
local first = assert(c.files[SaveData.saveFilename(silver)])
T.eq(c.files[goldPath], original, "HeartGold slot preserved")
T.check(love.quit(), "return to the launcher")

local hg, hgProbe = play(gold, silver)
T.eq(hg.title.save.name, "Test", "original HeartGold save")
hg.title.mode = "menu"
hg.title:action(hg, "z")
T.eq(hgProbe.read(), nil, "same mod cannot read SoulSilver through HeartGold")
T.check(love.quit(), "return after HeartGold")

game, probe = play(silver, gold)
T.eq(game.title.save.name, "Lyra", "SoulSilver Continue")
local silverPath = SaveData.saveFilename(silver)
T.eq(silverPath, "saves/soulsilver/slot1.lua", "first save promoted to a separate slot")
game.title.mode = "menu"
game.title:action(game, "z")
T.eq(assert(probe.read()).tag, "Lyra", "mod data follows the playthrough")
T.check(love.quit(), "return before the next slot")

-- A foreign save must survive even a New Game in its place.
c.files[silverPath] = original
game = play(silver, gold)
T.eq(game.refused, "content", "wrong edition refused before adoption")
game.title = nil
game:newGame(Actors.male, "Ethan")
T.check(game:write(), "New Game can save elsewhere")
T.eq(SaveData.activeSlot(silver), "slot2", "new SoulSilver slot")
T.eq(SaveData.activeSlot(gold), "slot1", "HeartGold slot selection preserved")
T.eq(c.files[silverPath], original, "refused slot untouched")
c.files[silverPath] = first
T.eq(game:openSlot().name, "Ethan", "new slot on Continue")
T.eq(game.nextSlot, "slot1", "only SoulSilver slots listed")
T.eq(game:changeSlot().name, "Lyra", "change to the previous slot")
T.eq(c.files[goldPath], original, "no HeartGold writes")
T.check(love.quit(), "final return")
Session.restore()
T.finish()
