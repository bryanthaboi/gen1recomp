local T=require("tests.harness")
local Trace=require("src.core.game5.field.Trace")
local field,p={},{map="zone:6"}
local function at(tick,x,h) return h+Trace.offset(field,p,x,0,h,tick/30) end

-- Climb four units a tick from tick 10 to tick 18.
local seen={}
for tick=0,30 do
  local h=math.max(0,math.min(32,(tick-10)*4))
  seen[tick]=at(tick,tick/8,h)
end
local ok=true
for tick=6,30 do
  ok=ok and math.abs(seen[tick]-math.max(0,math.min(32,(tick-16)*4)))<1e-6
end
T.check(ok,"the camera climbs six ticks behind the player")
T.eq(at(31,40,96),96,"no trail across a jump")
p.map="zone:7"
T.eq(at(32,40,0),0,"no trail into another map")
at(33,40,0)
p={map="zone:7"}
T.eq(at(34,40,48),48,"no trail after loading a save")
T.finish("Black camera height")
