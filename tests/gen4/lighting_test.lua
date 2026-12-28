-- HEARTGOLD_ROM=/path/to/your.nds luajit tests/gen4/lighting_test.lua
local Cart = require("src.import.gen4.Cart")
local Lighting = require("src.core.game4.field.Lighting")
local T = require("tests.harness").suite("HeartGold field lighting")

local function slot(stop, r)
  return table.concat({
    stop .. ",", "1," .. r .. ",3,4,-17,4096,22,", "0,1,2,3,200,100,10,",
    "1,1,2,3,-9999,4095,0,", "0,0,0,0,0,0,0,",
    "1,2,3,", "4,5,6,", "7,8,9,", "10,11,12,", "", "",
  }, "\r\n")
end
local outdoor = slot(0, 0) .. slot(100, 1) .. slot(43200, 2) .. "EOF"
local indoor = slot(43200, 3) .. "EOF"
local reads = 0
local lighting = Lighting.new(Cart.new(function(path)
  reads = reads + 1
  if path == "data/area00light.txt" then return outdoor end
  if path == "data/area01light.txt" then return indoor end
  error("Unexpected file " .. path)
end))
local first = lighting:at(1,0)
T.same(first.lights[1].color, {1,3,4}, "zero-length first slot is skipped")
T.same(first.lights[1].dir, {-3/512,-1,2/512}, "signed GX truncation and wrap")
T.same(first.lights[2], {color={0,0,0},dir={0,0,0}}, "disabled light")
T.same(first.lights[3].dir, {-1,511/512,0}, "direction bounds")
T.same(first.diffuse, {1,2,3}, "diffuse")
T.same(first.ambient, {4,5,6}, "ambient")
T.same(first.specular, {7,8,9}, "specular")
T.same(first.emission, {10,11,12}, "emission")
T.eq(lighting:at(1,199.99), first, "stable until end time")
T.eq(lighting:at(1,200).lights[1].color[1], 2, "exclusive boundary in two-second units")
T.eq(lighting:at(1,86400), first, "midnight wraps")
T.eq(lighting:at(0).lights[1].color[1], 3, "indoor table and local clock default")
T.eq(reads, 2, "one read per table")
local tower = Lighting.new(Cart.new(function(path)
  return slot(0, path == "data/dun20_01light.txt" and 5 or path == "data/dun20_02light.txt" and 6) .. "EOF"
end))
T.eq(tower:at(2,43200).lights[1].color[1], 5, "the dark top of the Lighthouse, all day")
tower.lit = true
T.eq(tower:at(2,43200).lights[1].color[1], 6, "and once it is lit")
tower.lit = false
T.eq(tower:at(2,43200).lights[1].color[1], 5, "and dark again")
T.raises(function() tower:at(3,0) end, "Unknown", "no fourth kind")
T.raises(function() Lighting.parse(slot(50,32) .. "EOF") end, "color", "out-of-range RGB")
T.raises(function() Lighting.parse("50,\n") end, "Truncated", "incomplete entry")
T.raises(function() Lighting.parse(slot(50,1) .. slot(20,2) .. "EOF") end,
  "time", "out-of-order end times")

-- Cart.files is the launcher's complete list of required cache files.
local required = {}
for _,path in ipairs(Cart.files) do required[path] = true end
for _,name in ipairs({"area00light.txt", "area01light.txt", "dun20_01light.txt", "dun20_02light.txt"}) do
  local path = "data/generated/nds/" .. name
  T.check(required[path], "cache requires " .. name)
end
T.check(required["data/generated/nds/a106.narc"], "cache requires prop animations")
T.check(required["data/generated/nds/a107.narc"], "cache requires exterior door animation lists")
T.check(required["data/generated/nds/a139.narc"], "cache requires animated field textures")
T.check(required["data/generated/nds/a140.narc"], "cache requires terrain texture transforms")

local path = os.getenv("HEARTGOLD_ROM")
if path and path ~= "" then
  local file = assert(io.open(path, "rb"))
  local data = file:read("*a")
  file:close()
  local cart = Cart.open(data)
  local field = Lighting.new(cart)
  local all = {[2]=1,[3]=1,[25]=0,[26]=0,[27]=0,[28]=0,[61]=0,[63]=0,[77]=0}
  for area,kind in pairs(all) do
    local header = cart:member("a/0/4/2",area)
    T.eq(header:byte(8), kind, "area lighting kind " .. area)
  end
  local towers = 0
  for area = 0, cart:archive("a/0/4/2").count-1 do
    local kind = cart:member("a/0/4/2",area):byte(8)
    T.check(field:at(kind,0), "light for area " .. area)
    if kind == 2 then towers = towers+1 end
  end
  T.check(towers > 0, "an area uses the Lighthouse light")
  local dark = field:at(2,0)
  field.lit = true
  T.neq(field:at(2,0), dark, "the lit Lighthouse has its own table")
  field.lit = nil
  local day = field:at(1,12*3600)
  T.same(day.lights[1].dir, {-240/512,-444/512,-37/512}, "outdoor sun")
  T.same(day.lights[3].dir, {0,0,-1}, "outdoor secondary light")
  T.eq(field:at(1,15*3600-1), day, "noon slot lasts until three")
  T.neq(field:at(1,15*3600), day, "afternoon transition")
  T.check(field:at(1,0).emission[3] > field:at(1,0).emission[1], "blue night tint")
  T.check(field:at(1,17*3600).lights[1].color[1] > field:at(1,17*3600).lights[1].color[3],
    "warm sunset")

  -- Run the real importer against an in-memory cache, retaining only the
  -- few small tables. Never touch the active save directory.
  local fs = require("src.import.CacheFs")
  local extract = require("src.import.RomExtractorGen4")
  local info = require("src.core.GameVersion").info("heartgold")
  local write, read = fs.write, fs.readActive
  local cache, progress = {}, 0
  fs.write = function(name, bytes)
    if name:match("light%.txt$") then cache[name] = bytes end
    if name:match("a106%.narc$") then cache[name] = bytes end
    if name:match("sound%.sdat$") then assert(bytes:sub(1,4) == "SDAT") end
    return true
  end
  fs.readActive = function(name) return cache[name] end
  local ok, err = pcall(function()
    extract.new(data, {romSha1=info.sha1,gameCode="IPKE"}, function(i,n)
      assert(n == #Cart.files and i == progress+1)
      progress = i
    end, info.sha1):run()
    T.eq(progress, #Cart.files, "all files imported")
    local imported = Cart.cached()
    T.eq(imported:member("a/1/0/6",5):sub(1,4), "BCA0", "cached turbine animation")
    local cached = Lighting.new(imported)
    T.same(cached:at(1,12*3600), day, "cached outdoor colors")
    T.same(cached:at(0,0), field:at(0,0), "cached indoor colors")
  end)
  fs.write, fs.readActive = write, read
  assert(ok,err)
end
T.finish()
