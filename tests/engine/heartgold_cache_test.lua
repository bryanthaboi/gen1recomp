-- When is a HeartGold cache playable? Fresh, older, interrupted and damaged
-- caches, with the real contract and an in-memory filesystem.
package.path = "./?.lua;./?/init.lua;" .. package.path
love = require("tests.love_stub")
local T = require("tests.harness")
local Contract = require("src.import.CacheContract")
local GameVersion = require("src.core.GameVersion")
local Cart = require("src.import.gen4.Cart")
local tables = require("tests.gen4.support.heartgold_tables")()
local sha1 = GameVersion.info("heartgold").sha1

local function memory()
  local fs = { prefix = "", files = {} }
  function fs.exists(path) return fs.files[fs.prefix .. path] ~= nil end
  function fs.read(path) return fs.files[fs.prefix .. path] end
  function fs.write(path, bytes) fs.files[fs.prefix .. path] = bytes; return true end
  function fs.remove(path) fs.files[fs.prefix .. path] = nil; return true end
  return fs
end
local prefix = GameVersion.cachePrefix("heartgold")
local function fill(fs, count)
  for i, path in ipairs(Contract.requiredFilesFor("heartgold")) do
    if i <= (count or math.huge) then fs.files[prefix .. path] = tables[path] or "x" end
  end
end
local marker = prefix .. Contract.MARKER_PATH
local routes, tutors = prefix .. Cart.fileFor(Cart.azalea), prefix .. Cart.fileFor(Cart.tutors)
local babies = prefix .. Cart.fileFor(Cart.babies)

local fs = memory()
T.check(not Contract.isReady("heartgold", fs), "nothing imported yet")
fill(fs)
T.check(not Contract.isReady("heartgold", fs), "files without the marker are not playable")
T.check(Contract.publish("heartgold", fs, sha1), "a complete import is published")
T.check(Contract.isReady("heartgold", fs), "a fresh cache is playable")
T.eq(fs.files[marker], "rom-cache-v5-heartgold:" .. sha1, "cache version")

-- The v4 cache of the last release has its marker and files, but none of the
-- files v5 adds.
local v4 = memory()
fill(v4)
local added = {Cart.tables, Cart.lights[3], Cart.lights[4], "a/2/6/3", "a/0/0/0"}
for _, path in ipairs(added) do v4.files[prefix .. Cart.fileFor(path)] = nil end
v4.files[marker] = "rom-cache-v4-heartgold:" .. sha1
local slotSave, legacySave, optsFile = "saves/heartgold/slot1.lua", "save_heartgold.lua", "options.lua"
v4.files[slotSave], v4.files[legacySave], v4.files[optsFile] = "slot1 data", "legacy data", "options data"
local function untouched(label)
  T.eq(v4.files[slotSave], "slot1 data", "slot save " .. label)
  T.eq(v4.files[legacySave], "legacy data", "legacy save " .. label)
  T.eq(v4.files[optsFile], "options data", "options " .. label)
end
T.check(not Contract.isReady("heartgold", v4), "a v4 cache must be imported again for v5")
v4.files[marker] = Contract.markerFor("heartgold", sha1)
T.check(not Contract.isReady("heartgold", v4), "a v5 marker cannot hide missing v5 files")
T.check(not Contract.publish("heartgold", v4, sha1), "a v4 file set cannot be published as v5")
T.eq(v4.files[marker], nil, "the failed v5 publish withdraws the marker")
untouched("is untouched by the v5 check")
fill(v4)
T.check(Contract.publish("heartgold", v4, sha1) and Contract.isReady("heartgold", v4),
  "importing again upgrades v4 to v5")
untouched("survives v4 -> v5 upgrade")

-- Older Route 33 (v2): its marker and files, none of the later additions.
local old = memory()
fill(old)
old.files[routes], old.files[tutors], old.files[babies] = nil, nil, nil
for _, path in ipairs(Cart.checked) do old.files[prefix .. Cart.fileFor(path)] = nil end
old.files[marker] = "rom-cache-v2-heartgold:" .. sha1
local save = "save_heartgold.lua"
old.files[save] = "player data"
T.check(not Contract.isReady("heartgold", old), "the previous cache must be imported again")
old.files[marker] = Contract.markerFor("heartgold", sha1)
T.check(not Contract.isReady("heartgold", old), "a new marker cannot hide missing files")
T.check(not Contract.publish("heartgold", old, sha1), "an old cache cannot be published")
T.eq(old.files[marker], nil, "the failed publish withdraws the marker")
T.eq(old.files[save], "player data", "the save is untouched")
fill(old)
T.check(Contract.publish("heartgold", old, sha1) and Contract.isReady("heartgold", old),
  "importing again upgrades it")
T.eq(old.files[save], "player data", "the save survives the upgrade")

local all = Contract.requiredFilesFor("heartgold")
for _, count in ipairs({ 0, 1, #all - 3, #all - 1 }) do
  local part = memory()
  fill(part, count)
  T.check(not Contract.publish("heartgold", part, sha1) and not Contract.isReady("heartgold", part),
    "an import interrupted after " .. count .. " files is not playable")
end

for label, damage in pairs({
  ["truncated rides"] = { routes, tables[Cart.fileFor(Cart.azalea)]:sub(1, 200) },
  ["empty rides"] = { routes, "" },
  ["foreign rides"] = { routes, ("z"):rep(604) },
  ["truncated tutor moves"] = { tutors, ("\0"):rep(100) },
  ["truncated Egg species"] = { babies, ("\0"):rep(100) },
  ["empty Egg species"] = { babies, "" },
  ["missing Egg species"] = { babies },
}) do
  local keep = fs.files[damage[1]]
  fs.files[damage[1]] = damage[2]
  T.check(not Contract.isReady("heartgold", fs), label .. " ask for a re-import")
  fs.files[damage[1]] = keep
end
-- The same for every archive this version adds, with the marker in place.
local function inspected()
  return Contract.inspect("heartgold", {
    readAt = function(path) return fs.files[path] end,
    existsAt = function(path) return fs.files[path] ~= nil end,
  }) ~= nil
end
T.check(inspected(), "a complete cache passes inspection")
for _, path in ipairs(Cart.checked) do
  local file = prefix .. Cart.fileFor(path)
  local keep = assert(fs.files[file])
  local function refused(bytes, label)
    fs.files[file] = bytes
    T.check(not Contract.isReady("heartgold", fs) and not inspected(), label .. " " .. path .. " asks for a re-import")
    local fresh = memory()
    fill(fresh)
    fresh.files[file] = bytes
    T.check(not Contract.publish("heartgold", fresh, sha1), label .. " " .. path .. " is never published")
  end
  refused(nil, "missing")
  refused("", "empty")
  refused(keep:sub(1, #keep - 2), "truncated")
  refused(("z"):rep(#keep), "overwritten")
  fs.files[file] = keep
end
T.check(Contract.isReady("heartgold", fs), "the repaired cache is playable")
T.check(Contract.formatFor("firered") == "rom-cache-v25-firered:" and Contract.formatFor("red") == Contract.FORMAT
  and Contract.formatFor("crystal") == "rom-cache-v20-crystal9:", "other games keep their cache version")

-- #3051: CacheFs.write must check both write and close on native handles, always closing and returning failure.
do
  local CacheFs = require("src.import.CacheFs")
  local SaveData = require("src.core.SaveData")
  local prevOpen, prevMkdir = SaveData.openNative, SaveData.mkdirNative
  local prevGetVer, prevSaveDir = love.getVersion, love.filesystem.getSaveDirectory
  local prevPrefix = CacheFs.prefix
  CacheFs.prefix = ""
  SaveData.mkdirNative = function() return true end
  love.getVersion = function() return 11, 5, 0, "Mysterious Mysteries" end
  love.filesystem.getSaveDirectory = function() return "/nonexistent/hg-cachefs-write-test" end
  local function runCase(writeOk, writeErr, closeOk, closeErr)
    local closed = false
    SaveData.openNative = function()
      return {
        write = function(self) if writeOk then return self end return nil, writeErr end,
        close = function() closed = true; if closeOk then return true end return nil, closeErr end,
      }
    end
    local ok, err = CacheFs.write("heartgold/data/generated/sound.sdat", "bytes")
    return ok, err, closed
  end
  local okCall, errCall = pcall(function()
    local ok1, err1, cl1 = runCase(true, nil, true, nil)
    T.check(ok1 == true and err1 == nil and cl1, "CacheFs.write succeeds and closes when write and close succeed")
    local ok2, err2, cl2 = runCase(false, "No space left on device", true, nil)
    T.check(ok2 == false and err2 == "No space left on device" and cl2,
      "CacheFs.write returns false+err and still closes on failed write")
    local ok3, err3, cl3 = runCase(true, nil, false, "No space left on device")
    T.check(ok3 == false and err3 == "No space left on device" and cl3,
      "CacheFs.write returns false+err on failed close")
  end)
  SaveData.openNative, SaveData.mkdirNative = prevOpen, prevMkdir
  love.getVersion, love.filesystem.getSaveDirectory = prevGetVer, prevSaveDir
  CacheFs.prefix = prevPrefix
  assert(okCall, errCall)
end

T.finish("HeartGold cache")
