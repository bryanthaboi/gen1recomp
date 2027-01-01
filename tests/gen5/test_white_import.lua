-- Set WHITE_ROM to exercise the extraction worker and compare all files.
-- The cartridge is read-only. All cache and save writes stay in memory.
love = require("tests.love_stub")
local T = require("tests.harness").suite("White cartridge import")
local Version = require("src.core.GameVersion")
local Cart = require("src.import.gen5.Cart")
local Binary = require("src.import.gen5.Binary")
local Contract = require("src.import.CacheContract")
local CacheFs = require("src.import.CacheFs")
local Extractor = require("src.import.RomExtractorGen5")
local Fixture = require("tests.gen5._black_cache_fixture")
local fs = love.filesystem
local info = Version.info("white")
local marker = info.cachePrefix .. Contract.MARKER_PATH

local function read(path)
  local f = assert(io.open(path, "rb"))
  local data = f:read("*a")
  f:close()
  return data
end
fs.write(info.manifest, read(info.manifest))
local manifest = require("src.import.RomManifest").decode("white")
T.eq(manifest.gameCode, "IRAO", "White manifest code")
T.eq(Cart.gameCodeFor("white"), manifest.gameCode, "White cartridge code")
T.eq(Cart.gameCodeFor("black"), "IRBO", "Black cartridge code")
T.eq(Contract.markerFor("white"), "rom-cache-v1-white:" .. info.sha1, "White cache format")
T.check(not Contract.markerMatches("white", Contract.markerFor("black")), "reject Black marker")
T.check(not Contract.markerMatches("white", Contract.markerFor("white", Version.info("black").sha1)),
  "reject Black digest in White marker")
T.raises(function() Extractor.new("short", manifest, nil, info.sha1, "white") end,
  "verified English White", "reject a truncated file")
T.raises(function() Cart.open(("x"):rep(12) .. "IRBO" .. ("x"):rep(496), "white") end,
  "unexpected NDS game code", "reject a Black header")
T.raises(function() Cart.open("", "red") end, "Unsupported", "reject unknown editions")

local required = Contract.requiredFiles("white")
-- The Gym curtains came later. An import without them still launches.
T.eq(#required, #Cart.importPaths - 1, "require the other activity archives at launch")
for i, path in ipairs(Cart.importPaths) do
  T.eq(required[i], path ~= "a/1/2/2" and Cart.fileFor(path) or nil, "required archive " .. path)
end

Version.set("white")
local white = Cart.cached()
T.eq(white.version, "white", "bind the selected edition")
T.eq(white.soundProfile.name, "White", "bind White sound profile")
Version.set("black")
CacheFs.prefix = "black/"
for _, file in ipairs(Cart.files) do fs.write("black/" .. file, Fixture.bytes(file)) end
T.check(Contract.publish("black"), "legacy Black cache is complete")
T.check(not Contract.isReady("white"), "Black cache leaves White unavailable")
local path = "a/0/0/2"
T.raises(function() white.read(path) end, "damaged White", "never borrow Black files")
T.raises(function() white:archive("a/1/5/4") end, "White Forest data. Please re-import White.",
  "missing residents identify the correct edition")
fs.write("white/" .. Cart.fileFor(path), Fixture.bytes(path):gsub("test", "wht!"))
T.eq(white:member(path, 0), "wht!", "read White with Black selected")
T.eq(Cart.cached("black"):member(path, 0), "test", "Black reads its own data")
fs.write(marker, Contract.markerFor("white"))
T.check(not Contract.publish("white") and not fs.read(marker), "incomplete import loses only its marker")
T.eq(CacheFs.prefix, "black/", "probes restore the caller prefix")

for _, file in ipairs(required) do fs.write("white/" .. file, Fixture.bytes(file)) end
T.check(Contract.publish("white") and Contract.isReady("white"), "all White headers and lengths match")
T.check(Contract.inspect("white", CacheFs), "read-only inspector accepts full cache")
for _, name in ipairs({"a/0/2/6", "a/1/5/4", "credits_tables", Cart.sound}) do
  local file = "white/" .. Cart.fileFor(name)
  local original = fs.read(file)
  fs.write(file, original:sub(1,16))
  T.check(not Contract.isReady("white") and not Contract.inspect("white", CacheFs), "short " .. name)
  fs.getSource = function() return "source" end
  fs.getRealDirectory = fs.getSource
  T.check(not Contract.sourceTreeHasData("white"), "reject damaged source archive " .. name)
  fs.getSource, fs.getRealDirectory = nil, nil
  fs.write(file, original)
  T.check(Contract.isReady("white"), "repair " .. name)
end
for _, file in ipairs(required) do fs.remove("white/" .. file) end
fs.remove(marker)

local rom = os.getenv("WHITE_ROM")
if rom and rom ~= "" then
  local data = read(rom)
  T.raises(function() Extractor.new(data, manifest, nil, Version.info("black").sha1, "white") end,
    "verified English White", "reject a mismatched caller digest")
  T.raises(function() Extractor.new(data, {gameCode="IRBO", romSha1=info.sha1}, nil, info.sha1, "white") end,
    "verified English White", "reject a mismatched manifest code")
  T.raises(function() Extractor.new(data, manifest, nil, info.sha1, "white"):run() end,
    "Incorrect cache prefix", "refuse to overwrite Black on a routing error")

  local result, steps, clock = nil, 0, 0
  local channels = {
    progress={push=function(_, msg)
      steps = steps + 1
      assert(msg.stage == "Importing White" and msg.progress == steps and msg.total == #Cart.importPaths)
    end},
    result={push=function(_, msg) result = msg end},
  }
  love.thread = {getChannel=function(name) return channels[name] end}
  love.timer.getTime = function() clock = clock+1; return clock end
  assert(loadfile("src/import/ExtractThread.lua"))("white", "white/", data, "progress", "result", info.sha1)
  assert(result.ok, result.error)
  CacheFs.prefix = "black/"
  T.eq(steps, #Cart.importPaths, "extract every archive in the worker")
  T.check(not fs.read(marker), "worker leaves publication to launcher")
  T.check(Contract.publish("white", CacheFs, info.sha1) and Contract.isReady("white"), "publish White")
  T.check(Contract.inspect("white", CacheFs), "read-only cache inspection")
  local raw, cached = Cart.open(data, "white"), Cart.cached("white")
  for _, name in ipairs(Cart.importPaths) do
    T.check(cached.read(name) == raw.read(name), "cache matches the cartridge for " .. name)
    if name ~= Cart.sound then
      local archive = cached:archive(name)
      for i=0,archive.count-1 do archive.member(i) end
    end
  end
  T.eq(#cached:readSound(), 51533312, "White sound bank")
  T.eq(#cached:member("a/0/2/6", 0), 14173, "White title")
  T.eq(Binary.reader(cached:member(Cart.menuTables, 1)).u16(0), 468, "first machine")
  T.eq(Binary.reader(cached:member("terrain_tables", 0)).u16(2), 4094, "first surface normal")
  T.eq(Binary.reader(cached:member("shop_tables", 1)).u16(0), 4, "first shop item")
  T.eq(Binary.reader(cached:member("phrase_tables", 39)).u16(0), 1697, "first quiz answer")
  T.eq(Binary.reader(cached:member("credits_tables", 0)).s32(0), 7362, "White staff roll camera")
  T.eq(Binary.reader(cached:member("credits_tables", 1)).u16(0), 0x14c0, "White staff roll color")

  -- Keep the outer length and member count intact. Shorten the White
  -- Forest position and encounter rate tables individually in the allocation table.
  local residents = cached.read("a/1/5/4")
  local sections, reader = Binary.sections(residents, "NARC")
  for _, index in ipairs({35,36}) do
    local offset = sections.BTAF.offset + 12 + index*8 + 4
    local short = residents:sub(1,offset) .. string.char((reader.u8(offset)-1)%256) .. residents:sub(offset+2)
    T.raises(function() Cart.openArchive("a/1/5/4", short, "white") end,
      "White Forest data. Please re-import White.", "reject short White Forest member " .. index)
  end
  local game = require("src.core.Game5").new("white")
  game:init(Cart.cached("white"), require("src.core.SaveData").defaultOptions())
  T.eq(game.mode, "opening", "start a session from the published White cache")
  T.eq(game.player.version, "white", "bind the White player")
  T.eq(game.audio.profile.name, "White", "bind the White audio bank")
end
T.check(Contract.isReady("black"), "Black cache remains playable")
T.eq(Version.get(), "black", "the importer leaves the active edition alone")
T.finish()
