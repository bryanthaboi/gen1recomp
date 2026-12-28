-- The cartridge's own way to reckon with points on the field: whole numbers
-- that count 1/4096 of a pixel (lib/NitroSDK/src/fx). Rounding decides who
-- touches whom, so it is kept.
local ffi=require("ffi")
local bit=require("bit")
local floor,ceil=math.floor,math.ceil
local Fx={one=4096}
local wide=ffi.typeof("int64_t")
local whole=wide(2)^56
local half=wide(2)^44
local small=ffi.new("float[1]")

function Fx.single(v) small[0]=v;return small[0] end
-- C drops what is behind the point, below zero as well.
function Fx.trunc(v) return v<0 and ceil(v) or floor(v) end
function Fx.pixel(v) return Fx.trunc(v/4096) end
-- A length, rounded to the nearest unit.
function Fx.mag(x,y) return floor((floor(math.sqrt(4*(x*x+y*y)))+1)/2) end
function Fx.dot(ax,ay,bx,by) return floor((ax*bx+ay*by+2048)/4096) end
function Fx.mul(a,b) return floor((a*b+2048)/4096) end
function Fx.div(a,b) return tonumber(bit.arshift(wide(a)*wide(2)^32/wide(b)+wide(2)^19,20)) end
-- The same direction with the length 1. Nowhere to go stays nowhere.
function Fx.normal(x,y)
  local len=x*x+y*y
  if len==0 then return 0,0 end
  local factor=whole/wide(len)*wide(floor(math.sqrt(4*len)))
  return tonumber(bit.arshift(factor*wide(x)+half,45)),tonumber(bit.arshift(factor*wide(y)+half,45))
end
-- factor is a number of units; the product is rounded down.
function Fx.scaled(factor,x,y) return floor(factor*x/4096),floor(factor*y/4096) end

return Fx
