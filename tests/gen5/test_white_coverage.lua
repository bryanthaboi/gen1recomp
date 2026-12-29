-- Compare verified English dumps in memory. A clean static scan does not
-- imply that every referenced script can execute successfully.
local blackRom, whiteRom = os.getenv("BLACK_ROM"), os.getenv("WHITE_ROM")
if not blackRom or blackRom == "" or not whiteRom or whiteRom == "" then
  print("White coverage comparison skipped (set both BLACK_ROM and WHITE_ROM)")
  return
end
local T = require("tests.harness").suite("White and Black cartridge coverage")
local Version = require("src.core.GameVersion")
local Cart = require("src.import.gen5.Cart")
local Coverage = require("tools.black.Coverage")
local different = {["a/0/2/6"]=true, ["a/0/8/6"]=true, ["a/1/2/6"]=true,
  ["a/1/7/8"]=true, ["a/2/3/1"]=true, credits_tables=true, outbreak_tables=true}

local function scan(version, filename, baseline)
  local f = assert(io.open(filename, "rb"))
  local data = assert(f:read("*a"))
  f:close()
  Version.set(version)
  assert(#data == Version.info(version).romSize, "wrong " .. version .. " cartridge size")
  local cart, files = Cart.open(data, version), {}
  for _, path in ipairs(Cart.importPaths) do
    local bytes = cart.read(path)
    T.check(Cart.validHeader(path, bytes, #bytes), version .. " header " .. path)
    if baseline then
      T.eq(bytes ~= baseline[path], different[path] or false, "edition difference " .. path)
    else
      files[path] = bytes
    end
  end
  if baseline then
    local encounters = "a/1/2/6"
    local black = Cart.openArchive(encounters, baseline[encounters], "black")
    local white = cart:archive(encounters)
    T.eq(white.count, black.count, "same number of encounter areas")
    local changed = 0
    for i=0,white.count-1 do
      if white.member(i) ~= black.member(i) then changed = changed+1 end
    end
    T.eq(changed, 29, "White-specific wild encounter areas")
    local help = "a/2/3/1"
    local blackHelp = Cart.openArchive(help, baseline[help], "black")
    local pictures = {}
    for i=0,blackHelp.count-1 do
      if cart:member(help,i) ~= blackHelp.member(i) then pictures[#pictures+1] = i end
    end
    T.same(pictures, {1,63}, "edition-specific Help pictures")
    local areas = "a/1/7/8"
    local blackAreas = Cart.openArchive(areas, baseline[areas], "black")
    local differentAreas = 0
    for i=0,blackAreas.count-1 do
      if cart:member(areas,i) ~= blackAreas.member(i) then differentAreas = differentAreas+1 end
    end
    T.eq(differentAreas, 26, "species with different Pokédex habitat maps")
    local outbreaks = Cart.openArchive("outbreak_tables", baseline.outbreak_tables, "black")
    local changedOutbreaks = 0
    for i=0,outbreaks.count-1 do
      if cart:member("outbreak_tables",i) ~= outbreaks.member(i) then changedOutbreaks = changedOutbreaks+1 end
    end
    T.eq(changedOutbreaks, 4, "White-specific daily outbreaks")
  end
  local field = require("src.core.game5.Field").new(cart)
  local white = version == "white"
  local markers = {}
  for _, place in ipairs(require("src.core.game5.menu.TownMap").places(cart)) do
    if place.fly then markers[place.zone] = true end
  end
  T.check(markers[white and 424 or 0] and not markers[white and 0 or 424], version .. " Town Map landing")
  for _, gate in ipairs({{375,0},{379,1}}) do
    local zone = field:zone(field:mapName(gate[1]))
    T.eq(zone.place, white and 113 or 112, version .. " gate name")
    T.eq(zone.warps[gate[2]].zone, white and 424 or 0, version .. " gate destination")
  end
  local out = Coverage.run(cart)
  T.same(out.issues, {}, version .. " has no static diagnostics")
  return out, files
end

T.check(#Cart.importPaths >= 150, "full cartridge inventory")
local black, files = scan("black", blackRom)
collectgarbage("collect") -- release the first ROM before reading the other
local white = scan("white", whiteRom, files)
T.same(white.counts, black.counts, "all reference counts match Black")
local counts = white.counts
T.eq(counts.zones, 427, "all Unova zones")
T.eq(counts["encounter tables"], 112, "all referenced encounter tables")
T.eq(counts["local entries"], 2064, "all local script entries")
T.eq(counts["warp references"], 886, "all warp references")
T.eq(counts["static landings"] + counts["guarded doors"] + counts["scripted anchors"],
  counts["warp references"], "every warp accounted for")
T.check(counts["trainer teams"] >= 498, "referenced trainer team coverage")
T.check(counts["common entries"] >= 100, "common script coverage")
T.eq(counts["native entries"], 14, "entries owned by Subway handlers")
print("Compared " .. #Cart.importPaths .. " archives with no script diagnostics")
T.finish()
