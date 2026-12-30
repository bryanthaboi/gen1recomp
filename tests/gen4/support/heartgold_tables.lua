-- Invented stand-ins for the small HeartGold cache tables that are checked
-- in full. No cartridge data: the stations are a plain grid.
local Cart = require("src.import.gen4.Cart")
local Routes = require("src.import.gen4.AzaleaRoutes")

local function rides()
  local data = {stations={}, rides={}}
  for s = 0, 11 do data.stations[s] = {x=2+s%3*4, z=5+math.floor(s/3)*6} end
  for s = 0, 11 do
    data.rides[s] = {}
    local to = (s+1)%12
    local a, b = data.stations[s], data.stations[to]
    for k = 0, 2 do
      data.rides[s][k] = {to=to, {x=a.x,z=a.z}, {x=a.x,z=b.z}, {x=b.x,z=b.z}}
    end
  end
  return data
end

local function word(n)
  return string.char(n%256, math.floor(n/256)%256, math.floor(n/65536)%256, math.floor(n/16777216))
end

-- An archive of short invented members.
local function narc(count)
  local fat, body = {}, {}
  for i = 0, count-1 do
    fat[#fat+1] = word(i*4)..word(i*4+4)
    body[#body+1] = ("m%03d"):format(i)
  end
  fat, body = table.concat(fat), table.concat(body)
  local sections = "BTAF"..word(12+#fat)..word(count)..fat.."BTNF"..word(16)..("\0"):rep(8)
    .."GMIF"..word(8+#body)..body
  return "NARC\254\255\0\1"..word(16+#sections).."\16\0\3\0"..sections
end

return setmetatable({rides=rides, narc=narc}, {__call=function()
  local files = {
    [Cart.fileFor(Cart.azalea)] = Routes.encode(rides()),
    [Cart.fileFor(Cart.tutors)] = ("\0"):rep(505*8),
    [Cart.fileFor(Cart.babies)] = ("\1\0"):rep(508),
  }
  for _, path in ipairs(Cart.checked) do files[Cart.fileFor(path)] = narc(3) end
  return files
end})
