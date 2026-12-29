-- Old launch arguments, cached URLs and platform environment hints must
-- resolve to the same game as a newly created shortcut.
love = require("tests.love_stub")
local T = require("tests.harness").suite("Black shortcut resolution")
local env = { POKEPORT_BLACK_RUNTIME = "/unused", POKEPORT_ANDROID_LIB_DIR = "/unused" }
local probes = 0
local getenv = os.getenv
os.getenv = function(key)
  if env[key] then probes = probes + 1 end
  if key:match("^POKEPORT_") then return env[key] end
  return getenv(key)
end
local Version = require("src.core.GameVersion")
-- The importer snapshots supported cartridge sizes when it loads.
local info = Version.info("black")
local data = ("x"):rep(12) .. "IRBO" .. ("x"):rep(112)
info.romSize = #data
local Launch = require("src.core.LaunchOptions")
local Importer = require("src.import.RomImporter")
local Save = require("src.core.SaveData")
local slotAccess = 0
Save.listSlots = function() slotAccess = slotAccess + 1 return {} end
local url = Launch.uriFor("black")
T.eq(Launch.commandFor("black"), "--game=black", "desktop shortcut")
T.eq(Version.info("black").engine, "game5", "only game host")
T.eq(Importer.blackRuntime, nil, "no alternate launch resolver")
local function check(request, name)
  T.eq(request.game, "black", name)
  T.eq(request.blackCompat, nil, "discard obsolete option")
  T.eq(Launch.selectSlot(request.game, request.slot or "slot2"), nil, "in-game save selection")
end
local normal = Launch.resolveRequest({"--game=black"})
for _,flag in ipairs({"--black-compat", "--black-compat=1", "--black-compat=true"}) do
  local parsed = Launch.resolveRequest({"--game=black",flag}, {flag})
  T.same(parsed, normal, "obsolete arguments have no effect")
end
check(Launch.resolveRequest({"--game=black","--slot=2"}), "desktop")
love.system.getLaunchURI = function() return url .. "&black-compat=1&slot=slot2" end
check(Launch.resolveRequest({}, {}), "saved URL")
love.system.getLaunchURI = nil
love.system.getOS = function() return "Android" end
love.system.getLaunchGame = function() return "black" end
check(Launch.fromGame("black"), "intent")
T.eq(slotAccess, 0, "no launcher slot lookup")

-- A mobile picker provides the same verified bytes as a desktop drop.
-- Stop at the extraction boundary to catch any second copy before it.
love.data = {
  hash = function(_, bytes) return bytes == data and info.sha1 or "" end,
  encode = function(_, _, digest) return digest end,
}
local importer = Importer.new(nil, { launcher = true })
T.eq(importer.tab, "red", "old library hints cannot choose the initial game")
T.check(importer.mobileFileBridge, "mobile picker active")
Launch.pendingTab = "black"
local mobile = Importer.new(nil, { launcher = true })
T.eq(mobile.tab, "black", "explicit game takes priority")
local fs, copies, extracts = love.filesystem, 0, 0
local write = fs.write
fs.write = function(path, bytes, ...)
  if bytes == data then copies = copies + 1 end
  return write(path, bytes, ...)
end
function mobile:_startExtractThread(version, prefix, bytes, name)
  extracts = extracts + 1
  T.eq(version, "black", "picked game")
  T.eq(prefix, "black/", "private cache")
  T.eq(bytes, data, "verified input")
  T.eq(name, "picked_rom.gb", "picker source")
  return true
end
mobile:startData(data, "picked_rom.gb")
fs.write = write
T.eq(extracts, 1, "one extraction")
T.eq(copies, 0, "no staged play copy")
T.eq(probes, 0, "no library or runtime discovery")
T.finish()
