-- The cartridge's own way to reckon with places in the ring and on the snow:
-- whole numbers that count 1/4096 of a pixel (lib/NitroSDK/src/fx). How it
-- rounds decides who touches whom, so that is kept.
local ffi=require("ffi")
local bit=require("bit")
local floor,ceil,sqrt=math.floor,math.ceil,math.sqrt
local Math={one=4096}
local wide=ffi.typeof("int64_t")
local whole,half=wide(2)^56,wide(2)^44
local cell=ffi.new("float[1]")

function Math.single(v) cell[0]=v;return cell[0] end
-- C drops what is behind the point, below zero as well.
function Math.int(v) return v<0 and ceil(v) or floor(v) end
-- A length, to the nearest unit.
function Math.length(x,y) return floor((floor(sqrt(4*(x*x+y*y)))+1)/2) end
function Math.mul(a,b) return floor((a*b+2048)/4096) end
function Math.div(a,b) return tonumber(bit.arshift(wide(a)*wide(2)^32/wide(b)+wide(2)^19,20)) end
-- The same direction with the length 1; nowhere stays nowhere.
function Math.normal(x,y)
  local square=x*x+y*y
  if square==0 then return 0,0 end
  local factor=whole/wide(square)*wide(floor(sqrt(4*square)))
  return tonumber(bit.arshift(factor*wide(x)+half,45)),tonumber(bit.arshift(factor*wide(y)+half,45))
end
-- So many units of a direction, rounded down.
function Math.scale(units,x,y) return floor(units*x/4096),floor(units*y/4096) end

return Math
