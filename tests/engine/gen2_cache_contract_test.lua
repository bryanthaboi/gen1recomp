-- Gen 2 cache completion is semantic, not only a list of files.
--   luajit tests/engine/gen2_cache_contract_test.lua

package.path = "./?.lua;./?/init.lua;" .. package.path

local T = require("tests.harness")
local check, eq = T.check, T.eq

local CacheContract = require("src.import.CacheContract")

local ROM_TEXT = "data/generated/rom_text.lua"
local BOX_KEY = "SetDefaultBoxNames.Box"
local MENU_KEY = "_BillsPC.strings#1"

local function romTextLua(box, menu)
  return "return {\n"
    .. "  [\"" .. BOX_KEY .. "\"] = " .. (box and "\"BOX\"" or "nil") .. ",\n"
    .. "  [\"" .. MENU_KEY .. "\"] = " .. (menu and "\"WITHDRAW <PK><MN>\"" or "nil") .. ",\n"
    .. "}\n"
end

local function crystalFs(text)
  local present = {}
  for _, path in ipairs(CacheContract.requiredFilesFor("crystal")) do
    present[path] = true
  end
  local fs = {
    prefix = "",
    removed = {},
    writes = {},
  }
  function fs.exists(path) return present[path] == true end
  function fs.read(path)
    if path == ROM_TEXT then return text end
    if path == CacheContract.MARKER_PATH then
      return CacheContract.markerFor("crystal")
    end
    return nil
  end
  function fs.write(path, bytes)
    fs.writes[path] = bytes
    return true
  end
  function fs.remove(path)
    fs.removed[path] = true
    return true
  end
  return fs
end

-- 1. A complete cache whose generated text carries the runtime keys passes.
local fs = crystalFs(romTextLua(true, true))
local complete, missing = CacheContract.allRequiredFilesExist("crystal", fs)
check(complete == true,
  "a complete Crystal cache passes semantic validation (" .. tostring(missing) .. ")")

-- 2. The box-name canary is required: a cache without it predates the
-- extractor that writes it, so the launcher must re-import rather than
-- lean on the engine-literal fallback in Boxes.defaultName forever.
fs = crystalFs(romTextLua(false, true))
complete, missing = CacheContract.allRequiredFilesExist("crystal", fs)
check(complete == false, "a cache without the box-name string is incomplete")
eq(missing, ROM_TEXT .. "#" .. BOX_KEY,
  "and the contract names the missing key")
check(CacheContract.isReady("crystal", fs) == false,
  "so the launcher treats the cache as needing re-import")

-- 3. A multi-op strings-table canary is required too: the PC menu itself is
-- assembled from _BillsPC.strings before the box list ever opens.
fs = crystalFs(romTextLua(true, false))
complete, missing = CacheContract.allRequiredFilesExist("crystal", fs)
check(complete == false, "a cache without the PC menu string is incomplete")
eq(missing, ROM_TEXT .. "#" .. MENU_KEY,
  "and the contract names that key")

-- 4. An unreadable generated module cannot satisfy the contract merely by
-- existing at the right path.
fs = crystalFs("return { this is not lua")
complete, missing = CacheContract.allRequiredFilesExist("crystal", fs)
check(complete == false, "malformed rom_text.lua is incomplete")
eq(missing, ROM_TEXT, "and the malformed module itself is named")

-- 5. publish refuses to mark a semantically incomplete cache complete, and
-- removes any stale marker that would otherwise keep advertising it.
fs = crystalFs(romTextLua(false, true))
local published, err = CacheContract.publish("crystal", fs)
check(published == false, "publish refuses a cache missing the box-name key")
check(type(err) == "string" and err:find(BOX_KEY, 1, true) ~= nil,
  "and its error names the missing key")
check(fs.removed[CacheContract.MARKER_PATH] == true,
  "and the stale completion marker is removed")
eq(fs.writes[CacheContract.MARKER_PATH], nil,
  "no new completion marker is written")

T.finish("gen2_cache_contract_test")
