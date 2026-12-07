#!/usr/bin/env luajit
package.path = "./?.lua;./?/init.lua;" .. package.path

local Cache = require("tests.game3_cache")
local failed = 0
local function eq(a, b, msg)
  if a == b then print("[ok] " .. msg) else
    failed = failed + 1
    print(string.format("[FAIL] %s (%s ~= %s)", msg, tostring(a), tostring(b)))
  end
end

local CASES = {
  { "TRAINER_LASS_JANICE", "MUS_ENCOUNTER_GIRL" },
  { "TRAINER_BEAUTY_BRIDGET", "MUS_ENCOUNTER_GIRL" },
  { "TRAINER_SCIENTIST_TED", "MUS_ENCOUNTER_ROCKET" },
  { "TRAINER_TEAM_ROCKET_GRUNT", "MUS_ENCOUNTER_ROCKET" },
  { "TRAINER_YOUNGSTER_BEN", "MUS_ENCOUNTER_BOY" },
}

local ran = 0
for _, version in ipairs({ "firered", "leafgreen" }) do
  Cache.use(version)
  if Cache.mount("trainers.lua") then
    ran = ran + 1
    local Trainers = require("src.core.game3.scripting.trainers")
    Trainers._pack = nil
    local C = require("src.core.game3.constants").of(version)
    for _, c in ipairs(CASES) do
      local tid = assert(C:id("trainers", c[1]), c[1])
      eq(Trainers.getEncounterMusic(tid), C:song(c[2]), version .. " " .. c[1] .. " plays " .. c[2])
    end
  else
    print("[skip] " .. version .. ": " .. tostring(Cache.reason))
  end
end
if ran == 0 then print("[skip] no FRLG cache") os.exit(0) end
if failed > 0 then os.exit(1) end
