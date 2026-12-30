package.path = "./?.lua;./?/init.lua;" .. package.path

local T = require("tests.harness")
local RomDetect = require("src.import.RomDetect")
local GameVersion = require("src.core.GameVersion")

local MIB = 1024 * 1024

local SHA = {
  red = "ea9bcae617fdf159b045185467ae58b2e4a48b9a",
  blue = "d7037c83e1ae5b39bde3c30787637ba1d4c48ce2",
  yellow = "cc7d03262ebfaf2f06772c1a480c7d9d5f4a38e1",
  gold = "d8b8a3600a465308c9953dfa04f0081c05bdcb94",
  silver = "49b163f7e57702bc939d642a18f591de55d92dae",
  crystal = "f4cd194bdee0d04ca4eac29e09b8e4e9d818c133",
  crystal11 = "f2f52230b536214ef7c9924f483392993e226cfb",
  firered = "41cb23d8dccc8ebd7c649cd8fbb58eeace6e2fdc",
  emerald = "f3ae088181bf583e55daf962a92bb46f4f1d07b7",
  black = "26ad0b9967aa279c4a266ee69f52b9b2332399a5",
  white = "bc696a0dfb448c7b3a8a206f0f8214411a039208",
  soulsilver = "27a25c23aa1c0ecabe48a30a004b96c9dbc97730",
  soulsilverUS = "f8dc38ea20c17541a43b58c5e6d18c1732c7e582",
  heartgold = "4fcded0e2713dc03929845de631d0932ea2b5a37",
}
local UNKNOWN = "0000000000000000000000000000000000000000"


local function names(list) return table.concat(list, ",") end

T.eq(names(RomDetect.versionsForSize(MIB)), "red,blue,yellow",
  "1 MiB is only the three Gen 1 carts")
T.eq(names(RomDetect.versionsForSize(2 * MIB)), "gold,silver,crystal",
  "2 MiB is only the three Gen 2 carts")
T.eq(names(RomDetect.versionsForSize(16 * MIB)),
  "firered,leafgreen,ruby,sapphire,emerald",
  "16 MiB is only the five GBA games")
T.eq(names(RomDetect.versionsForSize(128 * MIB)), "heartgold,soulsilver",
  "128 MiB can be either Johto DS cartridge")
T.eq(names(RomDetect.versionsForSize(256 * MIB)), "black,white",
  "256 MiB covers Black and White")
T.eq(#RomDetect.versionsForSize(3 * MIB), 0, "3 MiB is no cart at all")
T.eq(#RomDetect.versionsForSize(nil), 0, "a missing size is no cart at all")
T.eq(#RomDetect.versionsForSize("1048576"), 0, "a string size is not a size")

local rows = 0
for _, version in ipairs(GameVersion.ORDER) do
  local size = GameVersion.info(version).romSize
  local found = false
  for _, candidate in ipairs(RomDetect.versionsForSize(size)) do
    if candidate == version then found = true end
  end
  T.check(found, version .. " is reachable through its own size")
  rows = rows + #GameVersion.revisions(version)
end
T.eq(rows, 23, "all 23 accepted revisions are reachable")


local function identify(hash, size, extra)
  local entry = { size = size, data = string.rep("\0", size or 0), sha1 = hash }
  for key, value in pairs(extra or {}) do entry[key] = value end
  return RomDetect.identify(entry)
end

local hit = identify(SHA.red, MIB)
T.eq(hit.version, "red", "the Red hash resolves to Red")
T.eq(hit.revision, nil, "Red has a single revision, so there is no label")

hit = identify(SHA.crystal11, 2 * MIB)
T.eq(hit.version, "crystal", "the Crystal rev 1.1 hash resolves to Crystal")
T.eq(hit.revision, "1.1", "and the revision label is carried through")

hit = identify(SHA.emerald, 16 * MIB)
T.eq(hit.version, "emerald", "a 16 MiB GBA dump resolves through its own size")

hit = RomDetect.identify({ size = 256 * MIB, sha1 = SHA.black })
T.eq(hit.version, "black", "the clean English Black hash resolves to Black")
T.eq(RomDetect.identify({ size = 128 * MIB, sha1 = SHA.black }).reject, "unknown",
  "Black cannot masquerade as a smaller cartridge")

hit = RomDetect.identify({ size = 256 * MIB, sha1 = SHA.white, name = "Black.nds" })
T.eq(hit.version, "white", "the clean English White digest beats a misleading filename")
T.eq(RomDetect.identify({ size = 128 * MIB, sha1 = SHA.white }).reject, "unknown",
  "White cannot masquerade as a smaller cartridge")

hit = RomDetect.identify({ size = 128 * MIB, sha1 = SHA.heartgold })
T.eq(hit.version, "heartgold", "the clean US HeartGold hash resolves to HeartGold")

hit = RomDetect.identify({ size = 128 * MIB, sha1 = SHA.soulsilver, name = "HeartGold.nds" })
T.eq(hit.version, "soulsilver", "digest distinguishes the two Johto cartridges irrespective of filename")
T.eq(hit.revision, "Europe", "the European SoulSilver release is named")
hit = RomDetect.identify({ size = 128 * MIB, sha1 = SHA.soulsilverUS })
T.eq(hit.version, "soulsilver", "the US hash resolves to SoulSilver")
T.eq(hit.revision, "US", "the US SoulSilver release is named")

hit = identify(SHA.blue, MIB, { name = "totally unrelated name.gb" })
T.eq(hit.version, "blue", "the name has no say in the result")

hit = identify(SHA.blue, MIB, { name = "Pokemon - Red Version (USA, Europe).gb" })
T.eq(hit.version, "blue", "a Red filename over Blue bytes still resolves to Blue")


local miss = identify(UNKNOWN, MIB)
T.eq(miss.reject, "unknown", "an unrecognised hash is not guessed at")
T.eq(names(miss.versions or {}), "red,blue,yellow",
  "and the rejection names every cart that size could have been")

miss = identify(SHA.red, 3 * MIB)
T.eq(miss.reject, "size", "an impossible size is rejected before any hash work")

miss = identify(SHA.gold, MIB)
T.eq(miss.reject, "unknown", "a hash the size contradicts is not trusted")

miss = identify(nil, MIB)
T.eq(miss.reject, "unknown", "a caller with no hash gets no answer")


local unresolved = { blue = true, yellow = true }
local already = RomDetect.identify(
  { size = MIB, data = string.rep("\0", MIB), sha1 = SHA.red },
  { unresolved = unresolved })
T.eq(already.reject, "already", "a cart that is not needed is not offered")
T.eq(already.version, "red", "and the rejection still says which cart it was")

local wanted = RomDetect.identify(
  { size = MIB, data = string.rep("\0", MIB), sha1 = SHA.blue },
  { unresolved = unresolved })
T.eq(wanted.version, "blue", "a cart that is still needed is offered")


local calls = 0
local hashed = RomDetect.identify({
  size = MIB, data = string.rep("\0", MIB),
  sha1 = function(data) calls = calls + 1 return SHA.yellow end,
})
T.eq(hashed.version, "yellow", "a hash function is called with the bytes")
T.eq(calls, 1, "exactly once per candidate")

T.eq(RomDetect.revisionFor("crystal", SHA.crystal), "1.0",
  "revisionFor reads the first Crystal revision")
T.eq(RomDetect.revisionFor("crystal", SHA.crystal11), "1.1",
  "revisionFor reads the second Crystal revision")
T.eq(RomDetect.revisionFor("red", UNKNOWN), nil,
  "revisionFor answers nil for a hash the cart does not have")

T.finish("rom detect")
