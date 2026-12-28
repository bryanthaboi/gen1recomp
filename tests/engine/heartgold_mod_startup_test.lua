-- Launcher -> native Game4 -> real loader. The cartridge, mods and saves are
-- provided by the in-memory session. Eligibility changes only in this test.
package.path = "./?.lua;./?/init.lua;" .. package.path
local T = require("tests.harness")
local Session = require("tests.support.heartgold_session")
local c = Session.start({ canRestart = false })
local SaveData = c.SaveData
local Targets = require("src.mods.ModTargets")
local Runtime = require("src.mods.Runtime")
local Assets = require("src.render.Assets")
local Actors = require("src.core.game4.Actors")
local schema = "mod_option_schemas.json"
local focus = love.focus

-- Exercise the legacy strings registry. API 3 content has its own generation
-- checks and is outside this host test.
c.files["mods/startup/manifest.json"] = [[
  {"id":"startup","name":"Startup","version":"1.0.0","api":2,"games":["all"],"entry":"main.lua"}
]]
c.files["mods/startup/main.lua"] = [[
  local m = ...
  local e = m.exports
  e.ended = 0
  local ok, err = pcall(m.job.run, m.job, "worker.lua")
  e.denied = not ok and tostring(err):find('"background" permission', 1, true)
  m.save:set("seed", 7)
  m.options:define({ { key = "flag", default = "ok" } })
  m.content.strings:override("BACK", "MOD BACK")
  m.events:on("mods.loaded", function() e.loaded = true end)
  m.events:on("save.created", function() m.save:set("seed", m.save:get("seed") + 1) end)
  m.events:on("session.ending", function() e.ended = e.ended + 1 end)
  local prev = love.focus
  love.focus = function(...) return prev(...) end
]]
local options = SaveData.loadOptions()
SaveData.setModEnabled(options, "startup", true, "heartgold")
SaveData.setModForced(options, "startup", true, "heartgold")
assert(SaveData.saveOptions(options))

local function newGame(game, name)
  game.title = nil
  game:newGame(Actors.male, name)
  return game.player.meta and game.player.meta.playthroughId
end

local function vanilla(game)
  T.check(game.title and game.hasSave, "native title with Continue")
  T.eq(game.mods, nil, "no loader")
  T.eq(game.modStatus, nil, "no mod status")
  T.eq(Assets.loader, nil, "native assets")
  T.eq(Runtime.wants("save.created"), false, "no mod listener")
  T.eq(c.Strings.lookup("BACK"), "BACK", "native strings")
  T.eq(love.focus, focus, "host focus handler")
end

-- A saved override cannot open the production gate.
local locked = c.play("heartgold")
vanilla(locked)
T.eq(c.files[schema], nil, "no settings export on locked boot")
T.eq(newGame(locked, "LOCKED"), nil, "locked New Game unchanged")
T.check(love.quit(), "return from ordinary HeartGold")

-- Keep standardOrder and the preview flag untouched. The fixture's saved
-- override now has an eligible host, so normal discovery can select it.
local eligible = Targets.eligible
Targets.eligible = function(version, generation)
  if version == "heartgold" then return generation == nil or generation == 4 end
  return eligible(version, generation)
end
local game = c.play("heartgold")
local loader = assert(game.mods, "eligible Game4 did not start its loader")
local entry = assert(loader.exports.startup, table.concat(loader.errors, " / "))
T.eq(loader.game, game, "native game bound")
T.eq(loader.generation, 4, "native generation")
T.eq(loader.version, "heartgold", "native version")
T.eq(Runtime.events, loader.events, "events installed")
T.eq(Runtime.hooks, loader.hooks, "hooks installed")
T.check(entry.loaded and loader.initialized, "entry ran through mods.loaded")
T.check(entry.denied, "ordinary background permission required")
T.check(c.files[schema] and c.files[schema]:find("startup"), "options exported")
T.eq(c.Strings.lookup("BACK"), "MOD BACK", "merged strings")
T.neq(love.focus, focus, "legacy wrapper installed")
local first = assert(newGame(game, "FIRST"))
T.eq(loader.modSave, game.player.modData, "storage follows adoption")
T.eq(game.player.modData.startup.seed, 8, "startup default and save.created")
assert(game:save())
local path, slot = SaveData.saveFilename("heartgold"), SaveData.activeSlot("heartgold")
local function selected()
  SaveData.invalidateOptionsCache()
  return SaveData.loadOptions().playthroughIds.heartgold[slot]
end
local bytes = c.files[path]
T.eq(selected(), first, "first game selected")
T.eq(SaveData.load("heartgold").meta.mods[1].id, "startup", "active mod stamp")
T.check(love.quit(), "return from modded game")
T.eq(entry.ended, 1, "one session.ending before reset")
T.eq(loader.game, nil, "loader detached")
T.eq(game.adopted, nil, "adventure closed")
T.eq(game.player.modData.startup.seed, 8, "teardown preserved saved data")
T.eq(love.focus, focus, "normal return restored focus")

-- A deliberate safe boot has an empty loader, unlike a startup failure.
options = SaveData.loadOptions()
SaveData.setSafeMode(options, true)
assert(SaveData.saveOptions(options))
local safe = c.play("heartgold")
T.check(safe.mods and safe.mods.safeMode, "safe mode binds the loader")
T.eq(#safe.modStatus.loaded, 0, "safe mode skips the entry")
T.eq(love.focus, focus, "no legacy wrapper in safe mode")
T.check(love.quit(), "return from safe mode")
T.eq(Runtime.safeMode, false, "session safe mode cleared")
options = SaveData.loadOptions()
SaveData.setSafeMode(options, false)
assert(SaveData.saveOptions(options))

-- Fail after discovery, entry execution, bus and asset installation.
local write, reached = c.fs.write, false
c.fs.write = function(name, body)
  if name == schema then
    reached = Runtime.wants("save.created") and Assets.loader ~= nil and love.focus ~= focus
    error("simulated failure exporting options")
  end
  return write(name, body)
end
local fallback = c.play("heartgold")
c.fs.write = write
T.check(reached, "failure followed a live entry")
vanilla(fallback)
local abandoned = assert(newGame(fallback, "CANCEL"))
T.neq(abandoned, first, "fallback starts with a fresh identity")
T.eq(fallback.player.modData, nil, "no inherited mod data")
fallback:openSlot()
T.eq(selected(), first, "abandoning does not replace the first selection")
local replacement = assert(newGame(fallback, "SECOND"))
T.neq(replacement, first, "replacement independent of old slot")
T.neq(replacement, abandoned, "abandoned identity discarded")
c.fs.write = function() return false, "disk full" end
T.eq(fallback:save(), false, "failed first save")
c.fs.write = write
T.check(c.files[path] == bytes, "previous file unchanged")
T.eq(selected(), first, "previous identity still selected")
T.check(fallback:save(), "retry saved without a loader")
T.eq(selected(), replacement, "successful save publishes replacement")
T.eq(SaveData.load("heartgold").meta.playthroughId, replacement, "durable identity matches")
T.check(love.quit(), "return after failed startup")
T.eq(fallback.adopted, nil, "fallback adventure closed")
Targets.eligible = eligible
Session.restore()
T.finish("heartgold_mod_startup")
