-- Run with BLACK_ROM pointing to a verified English cartridge to include the
-- extraction worker. All writes (including completion markers) stay in memory.
love = require("tests.love_stub")
local T = require("tests.harness").suite("Black cartridge cache")
local client = "src.core.game5.native.Client"
package.preload[client] = function() error("cache must not load a separate game client") end
local Version = require("src.core.GameVersion")
local Cart = require("src.import.gen5.Cart")
local Contract = require("src.import.CacheContract")
local CacheFs = require("src.import.CacheFs")
local Extractor = require("src.import.RomExtractorGen5")
local Fixture = require("tests.gen5._black_cache_fixture")
local fs = love.filesystem
local info, prefix = Version.info("black"), Version.cachePrefix("black")
local marker = prefix .. Contract.MARKER_PATH
local function read(path)
  local f = assert(io.open(path, "rb"))
  local bytes = f:read("*a")
  f:close()
  return bytes
end
fs.write(info.manifest, read(info.manifest))
local manifest = require("src.import.RomManifest").decode("black")
local protected = {"save_black.lua", "saves/black/slot1.lua", "saves/black/full/saves/slots/save1.sav",
  "saves/black/partner/saves/slots/save1.sav", "saves/heartgold/slot1.lua", "options.lua",
  Version.cachePrefix("heartgold") .. Contract.MARKER_PATH}
for _, key in ipairs(protected) do fs.write(key, key) end
Version.set("black")
CacheFs.prefix = "unrelated/"

T.same(Contract.requiredFiles("black"), Cart.files, "required files match cartridge output order")
T.eq(#Cart.files, #Cart.paths, "one output per archive")
local seen = {}
for i, path in ipairs(Cart.paths) do
  local file = Cart.fileFor(path)
  T.check(file == Cart.files[i] and not seen[file], path .. " has a unique cache key")
  seen[file] = true
end
local extra = {"a/0/0/9","a/0/1/2","a/0/4/8","a/0/9/0","a/0/9/1","a/0/1/9","a/0/2/4",Cart.menuTables,Cart.areaTables}
for _, path in ipairs({"a/0/0/4","a/0/5/7","a/1/2/5","a/1/2/6","a/2/0/5","a/2/3/0",Cart.sound}) do
  T.check(seen[Cart.fileFor(path)], "includes " .. path)
end

-- Both the reduced host-only cache and the full Lua cache used v4.
local v4 = "rom-cache-v4-black:" .. info.sha1
fs.write(marker, v4)
for _, path in ipairs({"a/0/0/2","a/0/0/3","a/0/2/3","a/0/3/5","a/0/2/7","a/0/8/3",
    "a/0/0/7","a/0/2/5","a/0/1/6","a/0/1/7",Cart.sound}) do
  fs.write(prefix .. Cart.fileFor(path), Fixture.bytes(path))
end
T.check(not Contract.isReady("black"), "reduced v4 requires re-import")
T.eq(fs.read(marker), v4, "readiness probe leaves the old marker alone")
for _, file in ipairs(Cart.files) do fs.write(prefix .. file, Fixture.bytes(file)) end
for _, path in ipairs(extra) do
  local key = prefix .. Cart.fileFor(path)
  fs.remove(key)
  T.check(not Contract.isReady("black"), "older Lua cache lacks " .. path)
  fs.write(key, Fixture.bytes(path))
end
T.check(Contract.isReady("black"), "complete v4 remains usable")
local railFile = prefix .. Cart.fileFor("a/0/7/9")
local railError = "Missing or damaged rail data. Please re-import Black."
T.eq(Cart.rails, "a/0/7/9", "curved map archive")
T.raises(function() Cart.cached():member(Cart.rails, 11) end, railError, "old cache asks for rail data")
T.eq(fs.read(marker), v4, "rail lookup leaves the old marker intact")
local musicalError = "Missing or damaged Musical data. Please re-import Black."
local props, joints = "a/0/4/5", "a/0/5/2"
local shows = {"a/1/1/1", "a/1/1/2", "a/1/1/3", "a/1/1/4"}
local musicalArchives = {props, joints}
for _, path in ipairs(shows) do musicalArchives[#musicalArchives+1] = path end
for _, path in ipairs(musicalArchives) do
  T.raises(function() Cart.cached():archive(path) end, musicalError, "missing Musical archive "..path)
end
T.check(Contract.isReady("black") and fs.read(marker)==v4, "Musical lookup preserves legacy cache")
local lifts, street = "a/1/3/8", "a/1/8/6"
local switches = "a/1/5/3"
local cannon, coaster = "a/1/2/1", "a/1/0/7"
local dragons = "a/1/6/2"
local credits, creditTables = "a/2/2/0", "credits_tables"
local stadium = "a/2/0/9"
local cruise = "a/0/8/5"
local castle = "a/2/1/9"
local statue = "a/1/5/7"
local fieldErrors = {
  [statue] = "Missing or damaged League statue data. Please re-import Black.",
  [castle] = "Missing or damaged castle effect data. Please re-import Black.",
  [cruise] = "Missing or damaged cruise data. Please re-import Black.",
  [stadium] = "Missing or damaged stadium data. Please re-import Black.",
  [lifts] = "Missing or damaged lift data. Please re-import Black.",
  [street] = "Missing or damaged street data. Please re-import Black.",
  [switches] = "Missing or damaged Gym switch data. Please re-import Black.",
  [cannon] = "Missing or damaged cannon data. Please re-import Black.",
  [coaster] = "Missing or damaged coaster data. Please re-import Black.",
  [dragons] = "Missing or damaged dragon puzzle data. Please re-import Black.",
  [credits] = "Missing or damaged credits data. Please re-import Black.",
  [creditTables] = "Missing or damaged credits data. Please re-import Black.",
  terrain_tables = "Missing or damaged terrain data. Please re-import Black.",
  ["a/0/2/0"] = "Missing or damaged egg data. Please re-import Black.",
  ["a/1/2/3"] = "Missing or damaged egg data. Please re-import Black.",
  ["a/2/0/8"] = "Missing or damaged collector data. Please re-import Black.",
  ["a/2/0/3"] = "Missing or damaged storm data. Please re-import Black.",
  ["a/2/0/4"] = "Missing or damaged event effect data. Please re-import Black.",
  ["a/1/1/7"] = "Missing or damaged event effect data. Please re-import Black.",
  ["a/2/1/7"] = "Missing or damaged event effect data. Please re-import Black.",
  ["a/2/1/8"] = "Missing or damaged event effect data. Please re-import Black.",
  ["a/1/9/0"] = "Missing or damaged underwater effect data. Please re-import Black.",
  ["a/1/4/7"] = "Missing or damaged song layer data. Please re-import Black.",
  ["a/1/7/4"] = "Missing or damaged bulletin board data. Please re-import Black.",
  ["a/1/6/6"] = "Missing or damaged bulletin board data. Please re-import Black.",
  ["a/1/3/0"] = "Missing or damaged bulletin board data. Please re-import Black.",
  ["a/0/9/7"] = "Missing or damaged bulletin board data. Please re-import Black.",
  ["a/0/5/6"] = "Missing or damaged weather data. Please re-import Black.",
  ["a/0/6/2"] = "Missing or damaged weather data. Please re-import Black.",
  ["a/2/0/1"] = "Missing or damaged Battle Institute data. Please re-import Black.",
  ["a/2/0/2"] = "Missing or damaged diploma data. Please re-import Black.",
  ["a/2/0/6"] = "Missing or damaged subway map. Please re-import Black.",
  ["a/0/8/6"] = "Missing or damaged Town Map data. Please re-import Black.",
  ["a/1/0/5"] = "Missing or damaged battle rule data. Please re-import Black.",
  ["a/1/5/5"] = "Missing or damaged Mail data. Please re-import Black.",
  ["a/1/2/4"] = "Missing or damaged move reminder data. Please re-import Black.",
  ["a/1/1/6"] = "Missing or damaged PC Box data. Please re-import Black.",
  ["a/1/7/8"] = "Missing or damaged Pokédex data. Please re-import Black.",
  ["a/0/9/8"] = "Missing or damaged Pokédex data. Please re-import Black.",
  ["a/2/3/3"] = "Missing or damaged Pokédex data. Please re-import Black.",
  ["a/0/7/8"] = "Missing or damaged Summary data. Please re-import Black.",
  ["a/1/9/5"] = "Missing or damaged Dowsing Machine data. Please re-import Black.",
  ["a/1/4/9"] = "Missing or damaged cave light data. Please re-import Black.",
  ["a/0/7/4"] = "Missing or damaged cave light data. Please re-import Black.",
  ["a/1/2/8"] = "Missing or damaged Ready button data. Please re-import Black.",
  phrase_tables = "Missing or damaged word data. Please re-import Black.",
  ["a/0/4/3"] = "Missing or damaged word data. Please re-import Black.",
  ["a/0/9/6"] = "Missing or damaged Global Terminal data. Please re-import Black.",
  ["a/1/4/4"] = "Missing or damaged Global Terminal data. Please re-import Black.",
  ["a/0/8/9"] = "Missing or damaged Wi-Fi Club data. Please re-import Black.",
  ["a/0/6/3"] = "Missing or damaged Pal Pad data. Please re-import Black.",
  forest_tables = "Missing or damaged Entree Forest data. Please re-import Black.",
  ["a/2/1/1"] = "Missing or damaged Entree Forest data. Please re-import Black.",
  ["a/2/2/7"] = "Missing or damaged Entree Forest data. Please re-import Black.",
  ["a/1/4/2"] = "Missing or damaged Poké Transfer data. Please re-import Black.",
  outbreak_tables = "Missing or damaged outbreak data. Please re-import Black.",
  shop_tables = "Missing or damaged shop data. Please re-import Black.",
  ["a/1/5/4"] = "Missing or damaged Black City data. Please re-import Black.",
  ["a/1/5/6"] = "Missing or damaged Black City data. Please re-import Black.",
  ["a/1/6/5"] = "Missing or damaged trade data. Please re-import Black.",
}
for path, message in pairs(fieldErrors) do
  T.raises(function() Cart.cached():archive(path) end, message, "old cache missing "..path)
  T.check(Contract.isReady("black") and fs.read(marker)==v4, "missing "..path.." keeps v4 usable")
end
do
  local pack = require("src.import.gen5.ShopTables").pack
  for path, shape in pairs({["a/1/1/7"]={53,36}, outbreak_tables={17,8}}) do
    local members = {}
    for i = 1, shape[1] do members[i] = ("x"):rep(shape[2]) end
    T.eq(Cart.openArchive(path, pack(members)).count, shape[1], "intact records "..path)
    members[1], members[2] = members[1].."x", members[2]:sub(2)
    T.raises(function() Cart.openArchive(path, pack(members)) end, fieldErrors[path], "shifted record "..path)
  end
end
for _,path in ipairs(Cart.optional) do
  local file=Cart.fileFor(path)
  T.check(file and not seen[file],"unique optional file "..path)
  seen[file]=true
  T.raises(function() Cart.cached().read(path) end,"re-import","optional re-import notice")
  fs.write(prefix..file,"truncated")
  T.check(Contract.isReady("black"),"activity data not required to boot")
  T.raises(function() Cart.cached().read(path) end,"re-import","damaged optional file")
end
local sources=io.popen("grep -rhoE '\"a/[0-9]/[0-9]/[0-9]\"' src/core/game5 --include='*.lua' | sort -u")
local reads=0
for path in sources:read("*a"):gmatch('"([^"]+)"') do
  reads=reads+1
  T.check(Cart.fileFor(path),"imported archive "..path)
end
sources:close()
T.check(reads>50,"archive reads found")
fs.write(marker, "rom-cache-v3-black:" .. info.sha1)
T.check(not Contract.isReady("black"), "stale format")
fs.write(marker, Contract.markerFor("black", ("0"):rep(40)))
T.check(not Contract.isReady("black"), "wrong digest")
fs.remove(marker)
T.check(not Contract.isReady("black"), "interrupted before publication")
T.check(Contract.publish("black"), "publish only complete data")
T.check(Contract.inspect("black", CacheFs), "read-only inspector accepts full cache")
T.eq(Cart.cached():member("a/0/5/7", 0), "test", "cached NARC member")
T.eq(Cart.cached():readSound(), Fixture.bytes(Cart.sound), "cached SDAT")

for _, path in ipairs({"a/0/5/7", "a/2/3/0", Cart.sound}) do
  local file = prefix .. Cart.fileFor(path)
  local bytes = fs.read(file)
  fs.remove(file)
  T.check(not Contract.isReady("black"), "missing " .. path)
  for _, bad in ipairs({bytes:sub(1, 4), bytes:sub(1, -2), "bad!" .. bytes:sub(5)}) do
    fs.write(file, bad)
    T.check(not Contract.isReady("black"), "damaged " .. path)
    T.check(not Contract.inspect("black", CacheFs), "inspection rejects damage")
    T.raises(function() Cart.cached().read(path) end, "re-import", "late damage on first read")
    fs.getSource = function() return "source" end
    fs.getRealDirectory = fs.getSource
    T.check(not Contract.sourceTreeHasData("black"), "source data also checked")
    T.check(not Contract.inspect("black", fs, {allowSource=true}), "source inspection rejects damage")
    fs.getSource, fs.getRealDirectory = nil, nil
  end
  T.check(not Contract.publish("black") and not fs.read(marker), "failed publication withdraws marker")
  fs.write(file, bytes)
  T.check(Contract.publish("black") and Contract.isReady("black"), "repair " .. path)
end
T.eq(CacheFs.prefix, "unrelated/", "all probes restore the caller prefix")

T.raises(function() Cart.open(("x"):rep(12) .. "IRAO" .. ("x"):rep(496)) end,
  "unexpected NDS game code", "reject a different game")
T.raises(function() Extractor.new("short", manifest, nil, info.sha1) end,
  "verified English Black", "reject truncated ROM")
local rom = os.getenv("BLACK_ROM")
if rom then
  local data = read(rom)
  T.raises(function() Extractor.new(data, manifest, nil, ("0"):rep(40)) end,
    "verified English Black", "reject wrong launcher hash")
  T.raises(function() Extractor.new(data, {gameCode="IRAO",romSha1=info.sha1}, nil, info.sha1) end,
    "verified English Black", "reject wrong manifest code")
  T.raises(function() Extractor.new(data, {gameCode="IRBO",romSha1=""}, nil, info.sha1) end,
    "verified English Black", "reject wrong manifest hash")

  -- Exercise the real thread entry point, with in-process channels and stub FS.
  fs.remove(marker)
  for _, file in ipairs(Cart.files) do fs.remove(prefix .. file) end
  local result, progress, clock = nil, 0, 0
  local channels = {
    progress={push=function(_, msg)
      progress = progress + 1
      assert(msg.progress == progress and msg.total == #Cart.paths+#Cart.optional)
    end},
    result={push=function(_, msg) result = msg end},
  }
  love.thread = {getChannel=function(name) return channels[name] end}
  love.timer.getTime = function() clock = clock+1; return clock end
  assert(loadfile("src/import/ExtractThread.lua"))("black", prefix, data, "progress", "result", info.sha1)
  assert(result.ok, result.error)
  CacheFs.prefix = ""
  T.eq(progress, #Cart.files+#Cart.optional, "one extraction step per archive")
  T.check(not fs.read(marker), "worker leaves publication to launcher")
  T.check(Contract.publish("black", CacheFs, info.sha1) and Contract.isReady("black"), "real import")
  local raw, cached = Cart.open(data), Cart.cached()
  for _,path in ipairs(Cart.optional) do
    T.eq(cached.read(path),raw.read(path),"optional bytes "..path)
  end
  T.eq(#cached:member("a/2/1/4",1),16,"Subway team member")
  T.eq(#cached:member("a/2/1/5",307),10,"Subway boss roster")
  local Binary = require("src.import.gen5.Binary")
  local lift = cached:archive(lifts)
  T.eq(lift.count, 8, "lift model and animation count")
  for i, size in ipairs({6248,5708,10400,292,292,192,192,2692}) do
    T.eq(#lift.member(i-1), size, "lift member size "..(i-1))
  end
  local gym = cached:archive(switches)
  T.eq(gym.count, 9, "Gym switch model and animation count")
  for i, size in ipairs({23476,28572,1876,1240,1240,1728,2076,188,188}) do
    T.eq(#gym.member(i-1), size, "Gym switch member size "..(i-1))
  end
  for path, count in pairs({[cannon]=23, [coaster]=39}) do
    local ride = cached:archive(path)
    T.eq(ride.count, count, "model, animation and trajectory count "..path)
    T.eq(#ride.member(count-1), path == cannon and 1232 or 5480, "last trajectory "..path)
    -- Move the last trajectory's start forward one byte without changing the container.
    local file = prefix .. Cart.fileFor(path)
    local original = fs.read(file)
    local chunks, reader = Binary.sections(original, "NARC")
    local offset = chunks.BTAF.offset + 12 + (count-1)*8
    fs.write(file, original:sub(1, offset) .. string.char(reader.u8(offset)+1) .. original:sub(offset+2))
    T.raises(function() Cart.cached():archive(path) end, fieldErrors[path], "short trajectory "..path)
    fs.write(file, original)
  end
  local puzzle = cached:archive(dragons)
  T.eq(puzzle.count, 19, "dragon puzzle model and animation count")
  for i, size in ipairs({8868,9012,8560,26892,1476,1476,1476,1476,2120,2120,2120,2120,
    312,312,312,312,976,200,972}) do
    T.eq(#puzzle.member(i-1), size, "dragon puzzle member size "..(i-1))
  end
  T.eq(cached:archive(credits).count, 13, "credits archive")
  T.eq(#cached:member(credits,1), 432*16, "staff roll timeline")
  T.eq(#cached:member(creditTables,0), 7*24, "staff roll camera records")
  T.eq(#cached:member(creditTables,1), 4, "staff roll color records")
  T.eq(cached:archive(stadium).count, 1, "stadium table count")
  T.eq(#cached:member(stadium,0), 107*8, "stadium trainer records")
  local deck = cached:archive(cruise)
  T.eq(deck.count, 21, "Royal Unova deck map")
  for index, size in pairs({[9]=49216,[18]=2084,[3]=552,[10]=176,[13]=117,[4]=552,[20]=113}) do
    T.eq(#deck.member(index),size,"deck resource "..index)
  end
  local effect = cached:archive(castle)
  T.eq(effect.count, 10, "castle effect archive")
  for i,size in ipairs({3396,3612,264,196}) do
    T.eq(#effect.member(5+i),size,"castle effect resource "..(5+i))
  end
  local league = cached:archive(statue)
  T.eq(league.count, 26, "League statue archive")
  for i,count in ipairs({61,181}) do
    local motion = Binary.reader(league.member(23+i))
    T.check(motion.u32(0)==count and motion.u32(4)==0x10000 and motion.size==8+12*count,
      "League statue motion "..i)
  end
  local crowd = cached:archive(street)
  T.eq(crowd.count, 7, "street table count")
  local zones = Binary.reader(crowd.member(5))
  for i, zone in ipairs({34,32,33,254,0}) do
    T.eq(zones.u32((i-1)*4), zone, "street zone "..i)
  end
  for path, message in pairs(fieldErrors) do
    local file = prefix .. Cart.fileFor(path)
    local original = fs.read(file)
    local chunks, reader = Binary.sections(original, "NARC")
    -- Break a Nitro signature, motion count or raw table length.
    -- Preserve both the archive length and the declared member count.
    local index = ({[stadium]=0,[cruise]=20,[castle]=9,[statue]=25,["a/0/8/6"]=0,["a/1/4/9"]=0,["a/0/7/4"]=0,["a/2/1/1"]=0,["a/2/2/7"]=0})[path] or 1
    local entry = chunks.BTAF.offset + 12 + 8*index
    local rawTable = path == street or path == credits or path == creditTables or path == stadium
      or path == "a/1/0/5" or path == "a/2/1/1" or path == "a/2/2/7" or path == "a/1/1/6" or path == "a/1/7/8" or path == "a/0/9/8" or path == "a/2/3/3" or path == "a/1/6/5" or path == "a/0/2/0" or path == "a/1/2/3" or path == "a/1/7/4"
      or path == "a/1/6/6" or path == "a/1/4/7" or path == "a/2/0/8" or path == "a/2/0/3" or path == "a/0/6/2" or path == "a/0/8/6" or path == "a/1/1/7" or path == "a/0/9/7" or path == "a/1/5/4" or path == "a/1/4/9" or path == "a/0/7/4"
      or path == "a/1/5/6" or path == "shop_tables" or path == "outbreak_tables" or path == "forest_tables" or path == "phrase_tables" or path == "terrain_tables"
    local offset = rawTable and entry + 4 or chunks.GMIF.dataOffset + reader.u32(entry)
    fs.write(file, original:sub(1, offset) .. string.char((reader.u8(offset)-1)%256) .. original:sub(offset+2))
    local retry = Cart.cached()
    T.raises(function() retry:archive(path) end, message, "damaged member in "..path)
    T.check(Contract.isReady("black") and fs.read(marker)==v4, "damage to "..path.." preserves startup")
    fs.write(file, original)
    T.eq(retry:member(path, index), cached:member(path, index), "repair "..path)
  end
  T.eq(cached:archive(props).count, 102, "Musical prop archive")
  T.eq(#cached:member(props, 101), 3000, "Musical prop records")
  for show, path in ipairs(shows) do
    local file = prefix .. Cart.fileFor(path)
    local original = fs.read(file)
    local sections, reader = Binary.sections(original, "NARC")
    local roster = cached:member(path, 0)
    T.check(#roster == 276 and roster:byte(7) == show-1, "Musical roster "..path)
    T.eq(#cached:member(path, 2), ({7540,6272,6392,6256})[show], "Musical timeline "..path)
    for _, index in ipairs({0, 2}) do
      -- Change a style weight or wait operand, preserving all lengths.
      local entry = sections.BTAF.offset + 12 + index*8
      local offset = sections.GMIF.dataOffset + reader.u32(entry) + (index == 0 and 1 or 64)
      local bad = original:sub(1,offset) .. string.char((reader.u8(offset)+1)%256) .. original:sub(offset+2)
      T.raises(function() Cart.openArchive(path, bad) end, musicalError, "reject damaged import "..path.."/"..index)
      fs.write(file, bad)
      local retry = Cart.cached()
      T.raises(function() retry:archive(path) end, musicalError, "reject damaged show "..path.."/"..index)
      T.check(Contract.isReady("black") and fs.read(marker)==v4, "show damage preserves startup "..path)
      fs.write(file, original)
      T.eq(retry:member(path,index), raw:member(path,index), "repaired show "..path.."/"..index)
    end
  end
  T.eq(cached:archive(joints).count, 14285, "Musical sprite archive")
  for _, species in ipairs({1, 499, 649}) do
    local row = Binary.reader(cached:member(joints, species * 20 + 8))
    local count = row.u32(0)
    local remaining = row.size - 4 - 56 * count
    T.check(count >= 3 and count <= 53 and remaining > 0 and remaining % 20 == 0,
      "Musical joint row " .. species)
  end
  for _, path in ipairs(musicalArchives) do
    local file = prefix .. Cart.fileFor(path)
    local data = fs.read(file)
    local fat = Binary.sections(data, "NARC").BTAF
    local offset = fat.offset + 8
    -- Keep the file length and container header intact, remove one member.
    fs.write(file, data:sub(1, offset) .. string.char(data:byte(offset + 1)-1) .. data:sub(offset + 2))
    local retry = Cart.cached()
    T.raises(function() retry:archive(path) end, musicalError, "wrong Musical member count "..path)
    T.check(Contract.isReady("black"), "Musical damage preserves normal play")
    fs.write(file, data)
    T.eq(retry:archive(path).count, cached:archive(path).count, "Musical repair "..path)
  end
  local rails = cached:archive(Cart.rails)
  T.eq(rails.count, 34, "17 path and collision pairs")
  local bytes = fs.read(railFile)
  local sections, r = Binary.sections(bytes, "NARC")
  local function at(i)
    return sections.GMIF.dataOffset + r.u32(sections.BTAF.offset + 12 + i * 8)
  end
  local function corrupt(offset)
    return bytes:sub(1, offset) .. string.char((bytes:byte(offset + 1) + 1) % 256) .. bytes:sub(offset + 2)
  end
  local repaired = Cart.cached()
  for _, bad in ipairs({bytes:sub(1, -2), bytes .. "x", corrupt(at(11)), corrupt(at(5) + 24),
      corrupt(at(28)), corrupt(at(22) + 6), corrupt(sections.BTAF.offset + 8)}) do
    fs.write(railFile, bad)
    T.raises(function() repaired:archive(Cart.rails) end, railError, "corrupt rail cache rejected")
    T.check(Contract.isReady("black"), "unaffected areas remain playable")
    T.eq(fs.read(marker), v4, "rail damage does not rewrite the marker")
  end
  fs.write(railFile, bytes)
  T.eq(repaired:member(Cart.rails, 11), rails.member(11), "retry after rail repair")
  T.eq(repaired:member(Cart.rails, 28), rails.member(28), "collision member restored")
  T.eq(cached:archive("a/0/1/9").count, 668, "evolution records")
  T.eq(#cached:member("a/0/1/9", 1), 42, "evolution record size")
  T.eq(cached:archive("a/0/2/4").count, 627, "item records")
  T.eq(#cached:member("a/0/2/4", 1), 36, "item record size")
  T.eq(#cached:member(Cart.areaTables, 0), 2820, "ten bytes for every area")
  T.eq(cached:archive(Cart.menuTables).count, 3, "derived menu tables")
  for i, size in ipairs({712,202,2508}) do
    T.eq(#cached:member(Cart.menuTables, i-1), size, "menu table size " .. i)
  end
  for _, path in ipairs(Cart.paths) do
    T.check(raw.read(path) == cached.read(path), "exact raw bytes " .. path)
    if path ~= Cart.sound then
      local archive = cached:archive(path)
      for i = 0, archive.count-1 do archive.member(i) end
    end
  end
  print("Black worker import and every cached member checked")
else
  print("Set BLACK_ROM to include worker extraction and cartridge checks")
end
for _, key in ipairs(protected) do T.eq(fs.read(key), key, "preserved " .. key) end
T.check(not package.loaded[client], "no separate game client")
T.finish()
