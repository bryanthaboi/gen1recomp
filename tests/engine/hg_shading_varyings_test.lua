package.path = "./?.lua;" .. package.path
local T = require("tests.harness")
local Shading = require("src.core.game4.field.Shading")

local function stage(code, name)
  local on, out = { true }, {}
  local defined = { [name] = true }
  for line in (code .. "\n"):gmatch("(.-)\n") do
    local word, arg = line:match("^%s*#(%a+)%s*(%S*)")
    if word == "ifdef" then on[#on + 1] = on[#on] and defined[arg] == true
    elseif word == "if" then on[#on + 1] = on[#on]
    elseif word == "endif" then on[#on] = nil
    elseif on[#on] then
      if word == "define" then defined[arg] = true end
      out[#out + 1] = line:gsub("//.*", "")
    end
  end
  return table.concat(out, "\n")
end

for _, file in ipairs({ "Scene", "TrainRide", "ShipVoyage", "field/Legend/Film", "plaza/Stage" }) do
  local f = assert(io.open("src/core/game4/" .. file .. ".lua", "rb"))
  local projection = f:read("*a"):match("local shader = %[%[(.-)%]%]")
  f:close()
  T.check(projection ~= nil, file .. " has a projection")
  local code
  Shading.new({ newShader = function(text) code = text return {} end }, projection or "")
  local vertex, pixel = stage(code, "VERTEX"), stage(code, "PIXEL")
  for kind in pixel:gmatch("varying%s+([^;]+);") do
    local name = kind:match("(%w+)$")
    T.check(vertex:find("%f[%w]" .. name .. "%s*=[^=]") ~= nil, file .. " writes " .. name)
  end
end
T.finish("DS field shading")
