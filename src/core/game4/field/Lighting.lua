-- area_data.c maps the area header's lightKind to an area_light.c file.
-- 0 is indoors and 1 outdoors. 2 is the top of the Lighthouse, which has a
-- second table for when Ampharos shines again.
local Cart = require("src.import.gen4.Cart")
local Lighting = {}
Lighting.__index = Lighting
local paths = {[0]=Cart.lights[2], [1]=Cart.lights[1], [2]=Cart.lights[3]}
local litPaths = {[2]=Cart.lights[4]}

-- AreaLight_ParseLight clamps fx16 components before NNS_G3dGlbLightVector
-- shifts them into signed 10-bit GX fields. Positive 1.0 wraps to -1.0.
local function direction(n)
  local v = math.floor(math.max(-4096, math.min(4096, n)) / 8)
  return ((v + 512) % 1024 - 512) / 512
end

local function color(r,g,b)
  assert(math.min(r,g,b) >= 0 and math.max(r,g,b) <= 31, "Invalid area light color")
  return {r,g,b}
end

function Lighting.parse(text)
  local lines = text:gmatch("[^\r\n]+")
  local entries = {}
  local function row(count)
    local fields = {}
    local line = assert(lines(), "Truncated area light table")
    for token in line:gmatch("[^,]+") do
      assert(token:match("^%-?%d+$"), "Invalid area light value")
      fields[#fields+1] = tonumber(token)
    end
    assert(#fields == count, "Invalid area light row")
    return fields
  end
  local function material()
    local rgb = row(3)
    return color(rgb[1],rgb[2],rgb[3])
  end
  local last = -1
  while true do
    local header = lines()
    if header == "EOF" then break end
    local stop = header and tonumber(header:match("^(%d+),$"))
    assert(stop and stop > last and stop <= 43200, "Invalid area light time")
    local entry = {endTime=stop, lights={}}
    for i = 1,4 do
      local f = row(7)
      assert(f[1] == 0 or f[1] == 1, "Invalid area light switch")
      if f[1] == 1 then
        entry.lights[i] = {color=color(f[2],f[3],f[4]),
          dir={direction(f[5]), direction(f[6]), direction(f[7])}}
      else
        entry.lights[i] = {color={0,0,0}, dir={0,0,0}}
      end
    end
    entry.diffuse, entry.ambient = material(), material()
    entry.specular, entry.emission = material(), material()
    entries[#entries+1] = entry
    last = stop
  end
  assert(#entries > 0, "Empty area light table")
  return entries
end

-- Set `lit` to true for the Lighthouse's second table. The original looks at
-- flag 0x96A when it loads the map, and script command 459 switches at once.
function Lighting.new(cart)
  return setmetatable({cart=cart, tables={}}, Lighting)
end

function Lighting:at(kind, seconds)
  local path = assert(self.lit and litPaths[kind] or paths[kind], "Unknown area light kind")
  local entries = self.tables[path]
  if not entries then
    entries = Lighting.parse(self.cart.read(path))
    self.tables[path] = entries
  end
  if seconds == nil then
    local now = os.date("*t")
    seconds = (now.hour * 60 + now.min) * 60 + now.sec
  end
  -- End times are exclusive and measured in two-second units. The first
  -- outdoor entry ends at zero, so midnight selects the following entry.
  local time = math.floor(seconds % 86400 / 2)
  for _, entry in ipairs(entries) do
    if time < entry.endTime then return entry end
  end
  return entries[1]
end

return Lighting
