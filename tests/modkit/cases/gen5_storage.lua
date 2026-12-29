-- Two local consoles and two trainers reuse the same numbered Black slot.
-- Only this suite's virtual LÖVE filesystem ever sees a write.
package.path = "./?.lua;./?/init.lua;" .. package.path
local ffi = require("ffi")
local C = require("src.core.game5.native.Client").bind()
local T = require("tests.modkit")
local GameVersion = require("src.core.GameVersion")
local DSHost = require("src.mods.DSHost")
local ModSave = require("src.core.game5.ModSave")
local Lifecycle = require("src.core.game5.Lifecycle")
local fs = love.filesystem
local previous = GameVersion.get()
T.sdk.captureRuntime()
GameVersion.set("black")

fs.write("mods/probe/manifest.json", [[{"id":"probe","name":"Storage probe",
  "version":"2.0.0","entry":"main.lua","api":3,"games":["black"]}]])
fs.write("mods/probe/main.lua", [[
  local mod = ...
  local out = mod.exports
  mod.save:set("value", 1)
  out.get = function() return mod.save:get("value") end
  out.set = function(v) mod.save:set("value", v) end
  out.context = function() return mod.storage:context(mod.game) end
  out.runs = 0
  mod.migrations:add("2.0.0", function(bucket, draft)
    out.runs = out.runs + 1
    bucket.value = bucket.value + 1
    if out.bad then draft.meta.playthroughId = "wrong" end
  end)
  mod.events:on("save.created", function() out.created = out.context().playthroughId end)
  mod.events:on("save.loaded", function() out.loaded = out.get() end)
]])

local one, two = { frame = ffi.new("BlackFrame") }, { frame = ffi.new("BlackFrame") }
local game = { native = one, modSaveContext = ModSave.current }
function game:notice(text) self.warning = text end
DSHost.start(game, "black")
local probe = assert(game.mods.exports.probe)
local function reply(events, trainer, status)
  local f = game.native.frame
  f.flags, f.mod_events, f.save_status = 0, events, status or 0
  game.loading = status == 3
  if trainer then
    f.flags, f.mod_events = C.BLACK_IN_GAME, events + C.BLACK_MOD_PROFILE
    f.mod_trainer, f.slot = trainer, 1
  end
  Lifecycle.received(game)
end
local function switch(core, player)
  game.native, game.player = core, player
  ModSave.switch(game)
end

reply(C.BLACK_MOD_NEW)
T.eq(probe.context(), nil, "no storage during the introduction")
reply(0, 0)
T.eq(probe.created, "bw1_1_00000000", "new game before a valid zero trainer ID")
T.eq(probe.loaded, nil, "no spurious Continue")
probe.set(7)
local path = "saves/black/mods/" .. probe.created .. "/data.lua"
reply(C.BLACK_MOD_SAVING, 0, 1)
T.eq(fs.getInfo(path), nil, "no write on save request")
reply(C.BLACK_MOD_SAVED, 0, -1)
T.eq(fs.getInfo(path), nil, "failed save does not publish mod data")
reply(C.BLACK_MOD_SAVED, 0, 2)
local body = assert(fs.read(path))
T.eq(fs.read(path .. ".bak"), body, "verified backup")
probe.set(9)
switch(two, 2)
T.eq(probe.get(), 1, "no old bucket between F8 and the next reply")
T.eq(probe.context(), nil, "no stale player storage")
reply(C.BLACK_MOD_CONTINUE, 0)
T.eq(probe.context().playthroughId, "bw2_1_00000000", "same trainer on another console")
T.eq(probe.get(), 1, "partner starts with defaults")
probe.set(3)
switch(one, 1)
T.eq(probe.get(), 9, "unsaved data follows its console")
switch(two, 2)
T.eq(probe.get(), 3, "partner data restored synchronously")
switch(one, 1)
reply(0, 0, 3)
T.eq(probe.context(), nil, "F2 hides the superseded worker")
fs.write(path, "truncated")
reply(C.BLACK_MOD_CONTINUE, 0)
T.eq(probe.loaded, 7, "load recovers the checkpoint, discarding unsaved changes")
T.eq(fs.read(path), body, "backup promotes to primary")
reply(C.BLACK_MOD_CONTINUE, 0x80000000)
T.eq(probe.get(), 1, "replacement trainer with matching low bits has separate data")
T.eq(probe.context().playthroughId, "bw1_1_80000000", "full-width identity")
local serializer = require("src.core.SaveSerializer")
local saved = assert(serializer.decode(body))
saved.meta.mods[1].version = "1.0.0"
fs.write(path, serializer.encode(saved))
probe.bad = true
reply(C.BLACK_MOD_CONTINUE, 0)
T.eq(probe.loaded, 7, "failed upgrade rolls back its edits")
reply(C.BLACK_MOD_SAVED, 0, 2)
T.eq(serializer.decode(fs.read(path)).meta.mods[1].version, "1.0.0", "save allows retry")
probe.bad = false
reply(C.BLACK_MOD_CONTINUE, 0)
T.eq(probe.loaded, 8, "successful upgrade precedes save.loaded")
reply(C.BLACK_MOD_SAVED, 0, 2)
reply(C.BLACK_MOD_CONTINUE, 0)
T.eq(probe.runs, 2, "committed version is not migrated again")
reply(C.BLACK_MOD_NEW, 0)
T.eq(probe.get(), 1, "new adventure never reads the old companion")
reply(0)
T.eq(probe.context(), nil, "closed slot no longer has storage")
DSHost.close(game)
require("src.mods.Loader").endSession()
T.sdk.restoreRuntime()
GameVersion.set(previous)
T.finish("gen5_storage")
