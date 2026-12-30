-- The Gym table is copied out of a compressed overlay. The layout, limits and
-- damage cases use an invented overlay; the last part reads the real one.
local T = require("tests.harness").suite("HeartGold Gym rides")
local Overlay = require("src.import.gen4.Overlay")
local Routes = require("src.import.gen4.AzaleaRoutes")
local Cart = require("src.import.gen4.Cart")
local sample = require("tests.gen4.support.heartgold_tables").rides

local function u16(n) return string.char(n%256, math.floor(n/256)%256) end
local function u32(n) return u16(n%65536)..u16(math.floor(n/65536)) end
local function set(s, at, bytes) return s:sub(1, at)..bytes..s:sub(at+#bytes+1) end
local function rejects(label, call, reason)
  local ok, err = pcall(call)
  T.check(not ok and (not reason or tostring(err):find(reason, 1, true) ~= nil), label.." ("..tostring(err)..")")
end

-- The mirror image of Overlay.unpack, keeping `plain` leading bytes as is.
local function pack(data, plain)
  local out, at = {}, #data
  while at > plain do
    local flags, slot = 0, #out+1
    out[slot] = "\0"
    for bit = 7, 0, -1 do
      if at <= plain then break end
      local best, from = 0, 0
      for offset = 3, math.min(200, #data-at) do
        local n = 0
        while n < 18 and at-n > plain and data:byte(at-n) == data:byte(at-n+offset) do n = n+1 end
        if n > best then best, from = n, offset end
      end
      if best >= 3 then
        flags = flags+2^bit
        local v = (best-3)*4096+from-3
        out[#out+1] = string.char(math.floor(v/256))
        out[#out+1] = string.char(v%256)
        at = at-best
      else
        out[#out+1] = data:sub(at, at)
        at = at-1
      end
    end
    out[slot] = string.char(flags)
  end
  local stream = table.concat(out):reverse()
  local packed = #stream+8
  return data:sub(1, plain)..stream..u16(packed%65536)..string.char(math.floor(packed/65536), 8)
    ..u32(#data-plain-packed)
end

local base = 0x2200000
local function overlay(data)
  local nodes, rows, pointers, stations = {}, {}, {}, {}
  local size = 0
  for s = 0, 11 do
    pointers[#pointers+1] = u32(base+0x1000+s*32)
    stations[#stations+1] = u16(data.stations[s].x)..u16(data.stations[s].z)
    for k = 0, 3 do
      local ride = data.rides[s][k]
      rows[#rows+1] = ride and u16(#ride)..u16(ride.to)..u32(base+0x2000+size) or ("\0"):rep(8)
      for _, node in ipairs(ride or {}) do
        nodes[#nodes+1] = u16(node.x)..u16(node.z)
        size = size+4
      end
    end
  end
  local bytes = set(("\0"):rep(0x3C00), 0x1000, table.concat(rows))
  bytes = set(bytes, 0x2000, table.concat(nodes))
  return set(bytes, Routes.table, table.concat(pointers)..table.concat(stations))
end

local function cartridge(plain, packed)
  local list = 0x200
  local files = list+5*32
  local start = files+8
  local rom = set(("\0"):rep(start), 0x48, u32(files)..u32(8)..u32(list)..u32(5*32))
  rom = set(rom, list+4*32, u32(4)..u32(base)..u32(#plain)..("\0"):rep(12)..u32(0)
    ..u16(#packed%65536)..string.char(math.floor(#packed/65536), 1))
  return set(rom, files, u32(start)..u32(start+#packed))..packed
end

local data = sample()
local plain = overlay(data)
local packed = pack(plain, 32)
T.check(#packed < #plain, "the invented overlay is really compressed")
T.eq(Overlay.unpack(packed), plain, "backwards LZ round trip")
T.eq(Overlay.unpack("12345678\0\0\0\0"), "12345678\0\0\0\0", "an overlay without growth is stored plainly")
local rom = cartridge(plain, packed)
local bytes = Routes.extract(rom)
T.same({Routes.decode(bytes)}, {data}, "extract, store and load the same rides")
T.eq(Routes.decode(bytes).rides[0][3], nil, "a missing ride stays missing")

rejects("a short overlay", function() Overlay.unpack("abc") end)
rejects("a footer longer than the data", function()
  Overlay.unpack(set(packed, #packed-8, u16(65535))) end)
rejects("a lying growth", function()
  Overlay.unpack(set(packed, #packed-4, u32(#plain-#packed+1))) end)
rejects("a huge growth", function() Overlay.unpack(set(packed, #packed-4, u32(0x7FFFFFFF))) end, "footer")
rejects("a reference before any output", function()
  Overlay.unpack("\0\240\128"..u16(11).."\0\8"..u32(20)) end, "reference")
rejects("a cartridge without overlays", function() Routes.extract(set(rom, 0x54, u32(0))) end, "Missing overlay")
rejects("another overlay in its place", function() Routes.extract(set(rom, 0x200+4*32, u32(5))) end)
rejects("an overlay outside the cartridge", function()
  Routes.extract(set(rom, 0x200+5*32+4, u32(#rom+4))) end)
rejects("a truncated cartridge", function() Routes.extract(rom:sub(1, #rom-20)) end)

local function damaged(at, value) return function() Routes.parse(set(plain, at, value), base) end end
rejects("a pointer outside the overlay", damaged(Routes.table, u32(base+0x100000)), "pointer")
rejects("a pointer into other memory", damaged(Routes.table, u32(16)), "pointer")
rejects("too many nodes", damaged(0x1000, u16(17)), "ride")
rejects("an unknown destination", damaged(0x1002, u16(12)), "ride")
rejects("a ride that misses its station", damaged(0x2000, u16(9)), "station")
rejects("a node outside the map", damaged(0x2004, u16(500)), "outside")
rejects("two stations in one place", damaged(Routes.table+48, plain:sub(Routes.table+53, Routes.table+56)), "station")

-- Every truncation and every single damaged byte is either refused or still
-- a complete, valid table. Nothing partial gets through.
local loose = 0
for i = 0, #bytes-1 do
  if pcall(Routes.decode, bytes:sub(1, i)) then loose = loose+1 end
end
T.eq(loose, 0, "no truncated table loads")
rejects("trailing bytes", function() Routes.decode(bytes.."\0") end)
local partial = 0
for i = 1, #bytes do
  local ok, got = pcall(Routes.decode, set(bytes, i-1, "\255"))
  if ok then
    for s = 0, 11 do if not got.stations[s] or not got.rides[s] then partial = partial+1 end end
  end
end
T.eq(partial, 0, "damage never yields a partial table")

local function cart(content) return Cart.new(function() return content end) end
T.same({cart(bytes):azaleaRoutes()}, {data}, "cached accessor")
for label, content in pairs({missing=false, damaged=bytes:sub(1, 90), empty=""}) do
  local ok, err = pcall(function() cart(content or nil):azaleaRoutes() end)
  T.check(not ok and err == "Missing HeartGold data. Please re-import.", label.." rides ask for a re-import")
end
local tutor = cart(("\0"):rep(8).."\1\128"..("\0"):rep(6))
T.check(tutor:tutorBit(2,0) and tutor:tutorBit(2,15) and not tutor:tutorBit(2,1)
  and not tutor:tutorBit(1,0) and not tutor:tutorBit(3,0), "tutor bits")

local path = os.getenv("HEARTGOLD_ROM")
if path and path ~= "" then
  local file = assert(io.open(path, "rb"))
  local real = Cart.open(file:read("*a"))
  file:close()
  local routes = real:azaleaRoutes()
  T.check(real:azaleaRoutes() == routes, "read once")
  -- The stations sit beside the twelve ride triggers of the Gym's own map.
  local r = require("src.import.gen5.Binary").reader(real:member("a/0/3/2", 173))
  local pos = 4+r.u32(0)*20
  pos = pos+4+r.u32(pos)*32
  pos = pos+4+r.u32(pos)*12
  T.eq(r.u32(pos), 12, "twelve triggers")
  for s = 0, 11 do
    local x, z = r.u16(pos+4+s*16+2), r.u16(pos+4+s*16+4)
    local at = routes.stations[s]
    T.check(at.x == x and (z == at.z or z == at.z+1), "station "..s.." is beside its trigger")
  end
  -- Every station can be reached from the entrance by some switch setting.
  local seen, queue = {[0]=true, [1]=true, [2]=true, [7]=true}, {0, 1, 2, 7}
  while #queue > 0 do
    local s = table.remove(queue)
    for k = 0, 3 do
      local ride = routes.rides[s][k]
      if ride and not seen[ride.to] then seen[ride.to] = true; queue[#queue+1] = ride.to end
    end
  end
  for s = 9, 11 do T.check(seen[s], "station "..s.." can be reached") end
  T.check(#real.read(Cart.tutors) >= 493*8, "tutor moves")
  T.check(real:archive("a/1/0/8").count > 0, "indoor prop list")
end
T.finish()
