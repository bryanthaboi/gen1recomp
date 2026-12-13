local Json = require("src.link.Json")

local Canon = {}

local function encode(v, out, indent)
  local t = type(v)
  if t ~= "table" then
    out[#out + 1] = Json.encode(v)
    return
  end
  local inner = indent and indent .. "  "
  local n = #v
  local isArray = n > 0
  if not isArray then isArray = next(v) == nil end
  if isArray then
    out[#out + 1] = "["
    for i = 1, n do
      if i > 1 then out[#out + 1] = "," end
      if inner then out[#out + 1] = "\n" .. inner end
      encode(v[i], out, inner)
    end
    if indent and n > 0 then out[#out + 1] = "\n" .. indent end
    out[#out + 1] = "]"
    return
  end
  local keys = {}
  for k in pairs(v) do keys[#keys + 1] = k end
  table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
  out[#out + 1] = "{"
  for i = 1, #keys do
    if i > 1 then out[#out + 1] = "," end
    if inner then out[#out + 1] = "\n" .. inner end
    out[#out + 1] = Json.encode(tostring(keys[i]))
    out[#out + 1] = ":"
    encode(v[keys[i]], out, inner)
  end
  if indent then out[#out + 1] = "\n" .. indent end
  out[#out + 1] = "}"
end

function Canon.encode(v, pretty)
  local out = {}
  encode(v, out, pretty and "" or nil)
  return table.concat(out)
end

return Canon
