-- The real importer over the player's own ROM, writing to memory: a fresh
-- import, one interrupted part way, and an older cache imported again.
-- HEARTGOLD_ROM=/path/to/your.nds luajit tests/gen4/cache_import_test.lua
package.path = "./?.lua;./?/init.lua;" .. package.path
love = love or require("tests.love_stub")
local T = require("tests.harness").suite("HeartGold import")
local Cart = require("src.import.gen4.Cart")
local rom = os.getenv("HEARTGOLD_ROM")
if not rom then T.check(true, "needs HEARTGOLD_ROM"); T.finish(); return end
local Contract = require("src.import.CacheContract")
local CacheFs = require("src.import.CacheFs")
local Extractor = require("src.import.RomExtractorGen4")
local GameVersion = require("src.core.GameVersion")
local info = GameVersion.info("heartgold")

local file = assert(io.open(rom, "rb"))
local data = file:read("*a")
file:close()

local prefix = GameVersion.cachePrefix("heartgold")
local function memory()
  local fs = {prefix = "", files = {}}
  function fs.exists(path) return fs.files[fs.prefix..path] ~= nil end
  function fs.read(path) return fs.files[fs.prefix..path] end
  function fs.write(path, bytes) fs.files[fs.prefix..path] = bytes; return true end
  function fs.remove(path) fs.files[fs.prefix..path] = nil; return true end
  return fs
end
-- As the launcher does it: withdraw the marker, write, publish last.
local function import(fs, stop)
  local write, count = CacheFs.write, 0
  fs.files[prefix..Contract.MARKER_PATH] = nil
  CacheFs.write = function(path, bytes)
    count = count+1
    if count == stop then error("interrupted", 0) end
    fs.files[prefix..path] = bytes
    return true
  end
  local ok, err = pcall(function()
    Extractor.new(data, {romSha1=info.sha1, gameCode="IPKE"}, function() end, info.sha1):run()
  end)
  CacheFs.write = write
  if ok then ok, err = Contract.publish("heartgold", fs, info.sha1) end
  return ok, err
end

local fresh = memory()
T.check(import(fresh), "the import completes")
T.check(Contract.isReady("heartgold", fresh), "a fresh import is playable")
local missing = 0
for _, path in ipairs(Contract.requiredFilesFor("heartgold")) do
  if not fresh.files[prefix..path] then missing = missing+1 end
end
T.eq(missing, 0, "every required file is written")

-- What v2 lacked of the files that are checked in full.
local added = {}
for _, path in ipairs(Cart.checked) do added[#added+1] = Cart.fileFor(path) end
for _, path in ipairs({Cart.tutors, Cart.babies, Cart.azalea}) do added[#added+1] = Cart.fileFor(path) end
local function older(drop, marker)
  local fs = memory()
  for path, bytes in pairs(fresh.files) do fs.files[path] = bytes end
  for _, path in ipairs(drop) do fs.files[prefix..path] = nil end
  fs.files[prefix..Contract.MARKER_PATH] = marker
  fs.files["save_heartgold.lua"] = "player data"
  fs.files["saves/heartgold/slot1.lua"] = "slot1 save"
  fs.files["options.lua"] = "settings data"
  return fs
end
-- Every file v4 did not have: 180 archives of a/, two of pbr/, the program's
-- tables and the Lighthouse lights.
local v4Paths = 85
local v5 = {Cart.fileFor(Cart.lights[3]), Cart.fileFor(Cart.lights[4])}
for i = v4Paths+1, #Cart.paths do v5[#v5+1] = Cart.fileFor(Cart.paths[i]) end
T.eq(#v5, 180+2+1+2, "files v5 adds")
local v4 = older(v5, "rom-cache-v4-heartgold:"..info.sha1)
T.check(not Contract.isReady("heartgold", v4), "a v4 cache asks for a re-import")
T.check(import(v4) and Contract.isReady("heartgold", v4), "importing again upgrades v4 to v5")
T.eq(v4.files["save_heartgold.lua"], "player data", "legacy save survives v4 -> v5 upgrade")
T.eq(v4.files["saves/heartgold/slot1.lua"], "slot1 save", "slot save survives v4 -> v5 upgrade")
T.eq(v4.files["options.lua"], "settings data", "options survive v4 -> v5 upgrade")
T.check(Contract.isReady("heartgold", v4), "and it is not asked for twice")
local v2 = older(added, "rom-cache-v2-heartgold:"..info.sha1)
T.check(not Contract.isReady("heartgold", v2), "a v2 cache asks for a re-import")
T.check(import(v2) and Contract.isReady("heartgold", v2), "importing again upgrades a v2 cache")
T.eq(v2.files["save_heartgold.lua"], "player data", "the save survives")
T.eq(v2.files["saves/heartgold/slot1.lua"], "slot1 save", "slot save survives v2 -> v5 upgrade")
T.eq(v2.files["options.lua"], "settings data", "options survive v2 -> v5 upgrade")
-- A damaged archive with its marker intact must ask for re-import and repair cleanly.
for _, path in ipairs({"a/1/4/7", "a/2/5/3", Cart.tables}) do
  local dmg = older({}, Contract.markerFor("heartgold", info.sha1))
  local key = prefix..Cart.fileFor(path)
  dmg.files[key] = dmg.files[key]:sub(1, 32)
  T.check(not Contract.isReady("heartgold", dmg), "truncated "..path.." is not playable")
  T.check(import(dmg) and Contract.isReady("heartgold", dmg), "re-importing repairs truncated "..path)
  T.eq(dmg.files["saves/heartgold/slot1.lua"], "slot1 save", "slot save survives "..path.." repair")
  T.eq(dmg.files["options.lua"], "settings data", "options survive "..path.." repair")
end
for _, stop in ipairs({1, #Cart.paths-2, #Cart.paths-1, #Cart.paths, #Cart.files-1, #Cart.files}) do
  local part = memory()
  T.check(not import(part, stop) and not Contract.isReady("heartgold", part),
    "stopped at file "..stop.." of "..#Cart.files..": not playable")
  T.check(import(part) and Contract.isReady("heartgold", part), "and a second try completes it")
end

-- What play reads from the imported files.
local size = 0
for path, bytes in pairs(fresh.files) do if path ~= prefix..Contract.MARKER_PATH then size = size+#bytes end end
T.check(size > 95e6 and size < 105e6, "cache size "..size.." bytes")
local cart = Cart.new(function(path) return assert(fresh.files[prefix..Cart.fileFor(path)], path) end)
T.eq(cart:baby(25), 172, "Pikachu's Egg species")
T.eq(cart:baby(1), 1, "an unevolved species")
T.eq(cart:baby(202), 360, "Wobbuffet's Egg species before its incense")
local rows, longest = 0, 0
for species = 1, 493 do
  local moves = cart:eggMoves(species)
  if #moves > 0 then rows = rows+1 end
  longest = math.max(longest, #moves)
  for _, id in ipairs(moves) do T.check(id >= 1 and id <= 467, "Egg move "..id.." of species "..species) end
end
T.check(rows > 150 and longest <= 16, rows.." species have Egg moves, "..longest.." at most")
T.eq(#cart:eggMoves(132), 0, "Ditto has none")
T.eq(cart:archive("a/2/5/2").count, 540, "a Headbutt record for every map")
T.check(cart:member("a/2/5/2", 117):byte(1) > 0, "Ilex Forest has Headbutt trees")
T.eq(cart:member("a/1/3/4", 19):sub(1, 4), "BMD0", "the Headbutt effect model")
T.eq(cart:archive("a/1/4/7").count, 46, "Pokégear radio tuner graphics archive (a/1/4/7)")
T.eq(cart:member("a/1/4/7", 0):sub(1, 4), "RLCN", "radio tuner palette header")
T.eq(cart:member("a/1/4/7", 45):sub(1, 4), "RCSN", "radio tuner screen header")
T.eq(cart:archive("a/2/5/3").count, 540, "a Rock Smash item record for every map (a/2/5/3)")
local rs73 = cart:member("a/2/5/3", 73)
T.eq(#rs73, 4, "Rock Smash item record is 4 bytes")
T.eq(rs73:byte(1) + rs73:byte(2)*256, 50, "Violet City Rock Smash item odds (50)")
local rs113 = cart:member("a/2/5/3", 113)
T.eq(rs113:byte(1) + rs113:byte(2)*256, 30, "Ruins of Alph Rock Smash item odds (30)")
T.eq(rs113:byte(3) + rs113:byte(4)*256, 1, "Ruins of Alph Rock Smash item table type (1)")

-- Every archive of a/ opens from the cache, first and last member included.
local present = {}
for _, path in ipairs(Cart.paths) do
  T.check(not present[path], path.." is listed once")
  present[path] = true
  local archive = cart:archive(path)
  archive.member(0)
  archive.member(archive.count-1)
end
for i = 0, 264 do
  local path = ("a/%d/%d/%d"):format(math.floor(i/100), math.floor(i/10)%10, i%10)
  T.check(present[path], path.." is imported")
end
local Lighting = require("src.core.game4.field.Lighting")
for _, path in ipairs(Cart.lights) do T.check(#Lighting.parse(cart.read(path)) > 0, path.." opens") end
for _, path in ipairs(require("src.import.gen4.Tables").files) do T.check(#cart:loose(path) > 0, path.." opens") end
T.eq(#cart:trainerAI().words+1, 10607, "words of trainer AI script in the cache")
T.finish()
