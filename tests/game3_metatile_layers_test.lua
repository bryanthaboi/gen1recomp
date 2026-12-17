#!/usr/bin/env luajit
-- pokefirered/src/fieldmap.c:70, include/global.fieldmap.h:17

package.path = "./?.lua;./?/init.lua;" .. package.path

local failed = 0
local function check(cond, msg)
  if cond then
    print("[ok] " .. msg)
  else
    failed = failed + 1
    print("[FAIL] " .. msg)
  end
end

local Cache = require("tests.game3_cache")

local function loadPack(version)
  Cache.use(version)
  local root = Cache.root("objects/pack.lua", { native = true })
  if not root then
    print("[skip] game3_metatile_layers_test " .. version .. ": " .. tostring(Cache.reason))
    return nil
  end
  local f = assert(io.open(root .. "/objects/pack.lua", "rb"))
  local src = f:read("*a")
  f:close()
  return assert(load(src, "@objects/pack.lua", "t", {}))()
end

local function layerChecks(version, pack, minPairs)
  check(type(pack.layers) == "table", version .. ": objects/pack.lua carries metatile layer types")
  local pairsSeen, missing, bad = 0, 0, 0
  for pair, behaviors in pairs(pack.behaviors or {}) do
    pairsSeen = pairsSeen + 1
    local layers = pack.layers and pack.layers[pair]
    for mid in pairs(behaviors) do
      local l = layers and layers[mid]
      if l == nil then
        missing = missing + 1
      elseif l < 0 or l > 2 then
        bad = bad + 1
      end
    end
  end
  check(pairsSeen > minPairs and missing == 0, ("%s: every metatile of every tileset pair has a layer type (%d pairs, %d missing)")
    :format(version, pairsSeen, missing))
  check(bad == 0, version .. ": layer types are METATILE_LAYER_TYPE_NORMAL, COVERED or SPLIT")
end

local frlg = loadPack("firered")
if frlg then
  layerChecks("firered", frlg, 20)
  local cave = frlg.layers and frlg.layers.general__digletts_cave
  local beh = frlg.behaviors.general__digletts_cave
  check(beh and beh[0x297] == 0x61 and cave and cave[0x297] == 1,
    "the Diglett's Cave wall ladder metatile is MB_LADDER on the covered layer")
  check(beh and beh[0x2AF] == 0x61 and cave and cave[0x2AF] == 0,
    "the Diglett's Cave entrance ladder hole is MB_LADDER on the normal layer")
  local Interaction = require("src.core.game3.scripting.interaction_scripts")
  Interaction.install(frlg)
  check(Interaction.layers == frlg.layers, "the interaction module exposes the cached layer types")
end

-- pokeemerald/include/global.fieldmap.h:40, pokeruby/include/global.fieldmap.h:20
for _, version in ipairs({ "emerald", "ruby", "sapphire" }) do
  local pack = loadPack(version)
  if pack then
    layerChecks(version, pack, 40)
    local MB = require("src.core.game3.mb")
    local cave = pack.layers and pack.layers.general__cave
    local beh = pack.behaviors.general__cave
    check(beh and MB.nameOf(beh[0x217]) == "LADDER" and cave and cave[0x217] == 1,
      version .. ": the cave wall ladder metatile 0x217 is a ladder on the covered layer")
    check(beh and MB.nameOf(beh[0x23F]) == "LADDER" and cave and cave[0x23F] == 0,
      version .. ": the cave ladder hole 0x23F is a ladder on the normal layer")
  end
end

if failed > 0 then
  print("[test] FAILED " .. failed)
  os.exit(1)
end
print("[test] all passed")
os.exit(0)
