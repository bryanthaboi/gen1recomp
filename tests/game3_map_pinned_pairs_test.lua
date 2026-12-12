package.path = "./?.lua;./?/init.lua;" .. package.path

local failures = 0
local function check(ok, label)
  print((ok and "PASS " or "FAIL ") .. label)
  if not ok then failures = failures + 1 end
end

local clock = 100
local savedLove = love
love = { timer = { getTime = function() return clock end, getDelta = function() return 0 end } }

local prefetched, retained = {}, nil
local Native = { _pairs = {} }
function Native.ready() return true end
function Native.get() return nil end
function Native.prefetch(pair, priority) prefetched[pair] = priority end
Native._stream = { retain = function(_, wanted)
  retained = {}
  for k in pairs(wanted) do retained[k] = true end
end }
package.loaded["src.core.game3.tileset_native"] = Native
package.loaded["src.core.game3.player"] = { cellX = 10, cellY = 10 }

local Map = require("src.core.game3.map")
check(type(Map.pinnedPairs) == "table" and type(Map.PIN_SECONDS) == "number", "Map exposes pinnedPairs and PIN_SECONDS")
Map.pinnedPairs = Map.pinnedPairs or {}
Map.PIN_SECONDS = Map.PIN_SECONDS or 0.5

local function def(pair, w, h) return { pair = pair, midLayout = { pair = pair, width = w, height = h } } end
Map.computeWorld = function()
  return { { id = "NEAR", def = def("pnear", 20, 20), ox = 20, oy = 0 } }
end
Map.ensureMidLayout = function() end
Map._def = def("proot", 20, 20)

Map.pinnedPairs.x__y = clock
Map._worldRoot = nil
Map.refreshWorld({ data = { maps = {} } }, 10, 10, "ROOT")
check(retained and retained.x__y, "refreshWorld keeps a pinned pair in the stream")

prefetched, retained = {}, nil
Map._warmScanWorld = nil
Map.stepWarm()
check(retained and retained.x__y, "stepWarm keeps a pinned pair in the stream")
check(prefetched.x__y == 10, "stepWarm prefetches a pinned pair at priority 10")
check(prefetched.proot == 0 and prefetched.pnear, "engine pairs still prefetched")

Native._pairs.x__y = {}
prefetched = {}
Map._warmScanWorld = nil
Map.stepWarm()
check(prefetched.x__y == nil, "a loaded pinned pair is not prefetched again")
Native._pairs.x__y = nil

Map.pinnedPairs.x__y = clock - 1
prefetched, retained = {}, nil
Map._warmScanWorld = nil
Map.stepWarm()
check(Map.pinnedPairs.x__y == nil, "an expired pin is dropped")
check(retained and not retained.x__y and prefetched.x__y == nil, "an expired pin is not kept or prefetched")

prefetched, retained = {}, nil
Map._warmScanWorld = nil
Map.stepWarm()
local only = {}
for k in pairs(retained or {}) do only[#only + 1] = k end
table.sort(only)
check(table.concat(only, ",") == "pnear,proot", "with no pins the wanted set is the engine's own")

do
  local ok, FieldView = pcall(require, "src.core.game3.field_view")
  if ok and FieldView and FieldView.trimNative then
    local kept
    local Fake = { RESIDENT_MAX = 4, trim = function(keep) kept = keep; return {} end }
    Map.pinnedPairs.x__y = clock
    FieldView.trimNative(Fake, Map, "proot", {})
    check(kept and kept.x__y, "trimNative keeps a pinned pair resident")
    Map.pinnedPairs.x__y = clock - 1
    FieldView.trimNative(Fake, Map, "proot", {})
    check(kept and not kept.x__y, "trimNative lets an expired pin go")
    local stubMap = { world = {} }
    FieldView.trimNative(Fake, stubMap, "proot", {})
    check(kept and kept.proot, "trimNative works with a Map that has no pins")
  else
    print("[skip] field_view needs love: " .. tostring(FieldView))
  end
end

love = savedLove
package.loaded["src.core.game3.tileset_native"] = nil
package.loaded["src.core.game3.player"] = nil

print(failures == 0 and "PASS game3_map_pinned_pairs_test"
  or ("FAIL game3_map_pinned_pairs_test failures=" .. failures))
os.exit(failures == 0 and 0 or 1)
