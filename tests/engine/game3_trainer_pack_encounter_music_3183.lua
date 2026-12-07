#!/usr/bin/env luajit
package.path = "./?.lua;./?/init.lua;" .. package.path

local TrainerExtract = require("src.import.gba.trainer_extract")

local function upvalue(fn, wanted)
  for i = 1, 100 do
    local name, value = debug.getupvalue(fn, i)
    if not name then return nil end
    if name == wanted then return value end
  end
end

local packToLua = assert(upvalue(TrainerExtract.run, "pack_to_lua"), "pack_to_lua upvalue")

local pack = {
  version = TrainerExtract.FORMAT_VERSION, trainerCount = 3, classCount = 1,
  classNames = { [0] = "LASS" },
  trainers = {
    [0] = { class = 0, encounterMusic = 0, party = {}, dialogs = {} },
    [1] = { class = 0, encounterMusic = 1, gender = 1, party = {}, dialogs = {} },
    [2] = { class = 0, encounterMusic = 6, party = {}, dialogs = {} },
  },
}

local src = packToLua(pack)
local out = assert(load(src, "@trainers.lua", "t", {}))()

local failed = 0
local function eq(a, b, msg)
  if a == b then print("[ok] " .. msg) else
    failed = failed + 1
    print(string.format("[FAIL] %s (%s ~= %s)", msg, tostring(a), tostring(b)))
  end
end

eq(out.trainers[0].encounterMusic, 0, "FRLG pack keeps TRAINER_ENCOUNTER_MUSIC_MALE")
eq(out.trainers[1].encounterMusic, 1, "FRLG pack keeps TRAINER_ENCOUNTER_MUSIC_FEMALE")
eq(out.trainers[2].encounterMusic, 6, "FRLG pack keeps TRAINER_ENCOUNTER_MUSIC_AQUA")
if failed > 0 then os.exit(1) end
