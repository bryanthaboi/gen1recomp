-- Models outside the picture are left out. Nothing that shows may be lost:
-- random boxes are checked point by point with the sums of the vertex shader
-- in Scene.lua. Needs no cartridge.
local T = require("tests.harness").suite("HeartGold field bounds")
local Bounds = require("src.core.game4.field.Bounds")

local box = Bounds.box({{-8,0,4},{8,32,4},{0,16,-12}})
T.same(box, {0,16,-4,8,16,8}, "a box has its middle and its reach")
T.eq(Bounds.box({}), nil, "no vertices, no box")
local parts = {{box=Bounds.box({{0,0,0},{2,2,2}})},{},{box=Bounds.box({{-4,0,0},{0,6,0}})}}
Bounds.set(parts, nil, true)
T.same(parts.box, {-1,3,1,3,3,1}, "the box around all parts")
T.check(parts.each, "and each on its own")
Bounds.set(parts, {{vertices={{10,10,10}}}})
T.same(parts[1].box, {10,10,10,0,0,0}, "joints move a part")

-- ------- the edges of the picture
T.eq(Bounds.edges({}), nil, "without the inverse of the transformation everything is drawn")
T.eq(Bounds.edges({inverseTransformPoint=function() end,getDimensions=function() return 512,384 end}), nil,
  "the same when it has no answer")
local scale, roll = 2, 0
local g = {inverseTransformPoint=function(x,y)
  x, y = (x-256)/scale, (y-192)/scale
  return x*math.cos(roll)-y*math.sin(roll), x*math.sin(roll)+y*math.cos(roll)
end, getDimensions=function() return 512,384 end}
local left,top,right,bottom = Bounds.edges(g)
T.check(left<=-128 and top<=-96 and right>=128 and bottom>=96, "no less than the picture")
T.check(left>=-132 and bottom<=100, "and hardly more")
left,top,right,bottom = Bounds.edges(g, {getDimensions=function() return 1024,384 end})
T.check(right>=384, "a wider canvas shows more")

-- ------- nothing in sight is lost
local function random(a,b) return a+(b-a)*math.random() end
local lost, hidden, seen = 0, 0, 0
for _ = 1, 60 do
  local pitch, yaw = random(0.2,1.4), random(-3,3)
  local sin, cos, inv = math.sin(pitch), math.cos(pitch), math.random(4)==1 and 0 or 1/random(150,900)
  local east, south = math.sin(yaw), math.cos(yaw)
  scale, roll = random(0.5,6), math.random(3)==1 and random(-3,3) or 0
  local l,t,r,b = Bounds.edges(g)
  local test = Bounds.test(l,t,r,b,sin,cos,inv,east,south)
  for _ = 1, 100 do
    local one = {random(-40,40),random(-40,40),random(-40,40),random(0,60),random(0,60),random(0,60)}
    local ox,oy,oz = random(-700,700),random(-100,100),random(-700,700)
    if test(one,ox,oy,oz) then seen = seen+1
    else
      hidden = hidden+1
      for i = 0, 124 do
        local x = ox+one[1]+one[4]*(i%5/2-1)
        local y = oy+one[2]+one[5]*(math.floor(i/5)%5/2-1)
        local z = oz+one[3]+one[6]*(math.floor(i/25)/2-1)
        x, z = x*south-z*east, x*east+z*south
        local q = 1-(z*cos+y*sin)*inv
        local sx, sy = x/q, (z*sin-y*cos)/q
        local px = 256+scale*(sx*math.cos(roll)+sy*math.sin(roll))
        local py = 192+scale*(sy*math.cos(roll)-sx*math.sin(roll))
        if q>0 and px>=0 and px<=512 and py>=0 and py<=384 then lost = lost+1 end
      end
    end
  end
end
T.eq(lost, 0, "no point of a hidden box is in the picture")
T.check(hidden>1000 and seen>100, "both kinds came up ("..hidden.." hidden, "..seen.." seen)")
T.finish()
