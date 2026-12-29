-- Overlay 131 0x021d6614 to 0x021d7810.
local T=require("tests.harness").suite("Black Summary portrait")
local Rub=require("src.core.game5.menu.Rub")
local sin,cos,pi=math.sin,math.cos,math.pi

local function run(friendship,heavy,frames,at)
  local r,seen=Rub.new(friendship,heavy),{lift=0,right=0,left=0,still=false}
  for n=0,frames-1 do
    r:update(1/60,at(n))
    if r.act then seen.act=r.act end
    seen.lift,seen.right,seen.left=math.max(seen.lift,r.lift),math.max(seen.right,r.shift),math.min(seen.left,r.shift)
    seen.still=seen.still or r.still
  end
  return r,seen
end
local function side(n) if n<120 then return 200+28*sin(n*pi/4),100 end end
local function tall(n) if n<120 then return 200,100+28*sin(n*pi/4) end end
local function round(n) if n<300 then return 200+26*cos(n*pi/8),100+26*sin(n*pi/8) end end

local r,seen=run(70,false,300,side)
T.check(seen.act=="hop" and seen.right==17 and seen.left==-17,"a sideways rub hops 17 pixels each way")
T.check(seen.lift>16.8 and seen.lift<17,"and as high")
T.check(not r.act and not r.back and r.shift==0,"then it rests, still facing front")
r,seen=run(255,false,300,side)
T.check(seen.right==19,"a fonder one hops further")
r,seen=run(70,true,300,side)
T.check(seen.right==17 and seen.lift==0,"a species that never jumps slides")
r,seen=run(70,false,300,tall)
T.check(seen.act=="leap" and seen.lift==33 and seen.right==0,"an upright rub leaps")
r,seen=run(70,false,400,round)
T.check(seen.act=="float" and seen.still and seen.lift>12,"circles make it float, holding its pose")
T.check(not r.act and not r.still and r.lift==0,"and it lands")

local function tap(n) if n%40>=5 and n%40<10 then return 200,100 end end
r=run(70,false,30,tap)
T.check(r.back and r.look.camera==66,"a touch turns it around")
r,seen=run(70,false,80,tap)
T.check(not r.back and seen.lift==32 and r.look.camera==41,"and the next one brings it back with a leap")
r=run(70,false,30,function(n) if n>=5 and n<10 then return 130,100 end end)
T.check(not r.back,"a touch must start on the portrait")
T.finish()
