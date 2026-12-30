-- The rides of Azalea Gym: twelve stations, and for each station and each
-- setting of the two switches, the tiles a ride passes and where it ends.
-- Read from the player's own cartridge at import. The cache keeps only this
-- table, in the small format below.
--
-- "AZR1", twelve stations (x,z), then 48 rides in station and switch order:
-- node count, destination, nodes (x,z). Every value is one byte. A ride
-- that doesn't exist has no nodes.
local Binary = require("src.import.gen5.Binary")
local Overlay = require("src.import.gen4.Overlay")
local Routes = {overlay=4, table=0x3784}
local magic, stations, settings, maxNodes = "AZR1", 12, 4, 16
local width, height = 32, 64 -- the Gym's map

local function check(data)
  local used = 0
  for s = 0, stations-1 do
    local at = assert(data.stations[s], "Missing Gym station")
    assert(at.x < width and at.z < height, "Gym station outside the map")
    for t = 0, s-1 do
      assert(data.stations[t].x ~= at.x or data.stations[t].z ~= at.z, "Repeated Gym station")
    end
  end
  for s = 0, stations-1 do
    for k = 0, settings-1 do
      local ride = data.rides[s][k]
      if ride then
        used = used+1
        assert(ride.to < stations and ride.to ~= s and #ride >= 2 and #ride <= maxNodes, "Invalid Gym ride")
        for _, node in ipairs(ride) do
          assert(node.x < width and node.z < height, "Gym ride outside the map")
        end
        -- Some rides are stored once and used in both directions.
        local function ends(a, b)
          local u, v = data.stations[a], data.stations[b]
          return ride[1].x == u.x and ride[1].z == u.z
            and ride[#ride].x == v.x and ride[#ride].z == v.z
        end
        assert(ends(s, ride.to) or ends(ride.to, s), "Gym ride misses its station")
      end
    end
  end
  assert(used > 0, "Missing Gym rides")
  return data
end

local function empty()
  local data = {stations={}, rides={}}
  for s = 0, stations-1 do data.rides[s] = {} end
  return data
end

-- The overlay holds a pointer per station to four {count, destination,
-- node pointer} records, directly followed by the station positions.
function Routes.parse(bytes, base)
  local r = Binary.reader(bytes)
  local data = empty()
  local function offset(pointer)
    assert(pointer >= base and pointer < base+r.size and pointer%4 == 0, "Invalid Gym pointer")
    return pointer-base
  end
  for s = 0, stations-1 do
    local at = Routes.table+stations*4+s*4
    data.stations[s] = {x=r.u16(at), z=r.u16(at+2)}
    local rows = offset(r.u32(Routes.table+s*4))
    for k = 0, settings-1 do
      local row = rows+k*8
      local count = r.u16(row)
      assert(count <= maxNodes, "Invalid Gym ride")
      if count > 0 then
        local ride, nodes = {to=r.u16(row+2)}, offset(r.u32(row+4))
        for i = 1, count do
          ride[i] = {x=r.u16(nodes+(i-1)*4), z=r.u16(nodes+(i-1)*4+2)}
        end
        data.rides[s][k] = ride
      end
    end
  end
  return check(data)
end

function Routes.encode(data)
  check(data)
  local out = {magic}
  local function put(a, b) out[#out+1] = string.char(a, b) end
  for s = 0, stations-1 do put(data.stations[s].x, data.stations[s].z) end
  for s = 0, stations-1 do
    for k = 0, settings-1 do
      local ride = data.rides[s][k]
      put(ride and #ride or 0, ride and ride.to or 0)
      for _, node in ipairs(ride or {}) do put(node.x, node.z) end
    end
  end
  return table.concat(out)
end

function Routes.decode(bytes)
  local r = Binary.reader(bytes)
  assert(r.size >= 4 and r.sub(0, 4) == magic, "Invalid Gym rides")
  local data, pos = empty(), 4
  local function pair()
    pos = pos+2
    return r.u8(pos-2), r.u8(pos-1)
  end
  for s = 0, stations-1 do
    local x, z = pair()
    data.stations[s] = {x=x, z=z}
  end
  for s = 0, stations-1 do
    for k = 0, settings-1 do
      local count, to = pair()
      assert(count <= maxNodes, "Invalid Gym ride")
      if count > 0 then
        local ride = {to=to}
        for i = 1, count do
          local x, z = pair()
          ride[i] = {x=x, z=z}
        end
        data.rides[s][k] = ride
      end
    end
  end
  assert(pos == r.size, "Invalid Gym rides")
  return check(data)
end

function Routes.extract(rom)
  return Routes.encode(Routes.parse(Overlay.read(rom, Routes.overlay)))
end

return Routes
