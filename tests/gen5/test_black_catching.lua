-- Catching, overlay 93 0x021cbb34 to 0x021cbf30.
local path=os.getenv("BLACK_ROM")
if not path then print("Black catching skipped (set BLACK_ROM)") return end
love=require("tests.love_stub")
local T=require("tests.harness")
local file=assert(io.open(path,"rb"))
local cart=require("src.import.gen5.Cart").open(file:read("*a"))
file:close()
local Balls=require("src.core.game5.battle.Balls")
local Capture=require("src.core.game5.battle.Capture")
local Random=require("src.core.game5.battle.Random")
local b=require("src.core.game5.Battle").new(cart)
local p=require("src.core.game5.Profile").new()
p.name,p.stage,p.starter="Metro",5,498
p.party={b:mon(498,20)}
b:begin(p,"wild",{species=504,level=30})

local function own(n) p.caught={} for id=1,n do p.caught[id]=true end end
-- Every roll gives the same share of its range.
local function throw(share)
  p.balls,b.ballId=3,4
  return Random.with(function(n) return math.max(1,math.ceil(n*share)) end,function()
    local shakes,critical=Balls.throw(b)
    return {shakes,critical}
  end)
end
b.foe.hp=1
own(30)
T.eq(throw(0.001)[2],false,"no critical captures up to 30 caught")
own(31)
T.eq(throw(0.001)[2],true,"from 31 on")
T.eq(throw(0.001)[1],3,"which is caught")
T.eq(throw(0.9)[2],false,"not on a high roll")
T.eq(Balls.bonus(b,8),1,"Nest Balls from level 30")
b.foe.hp=b.foe.maxHp
own(30)
local plain=Balls.chance(b,4)
own(601)
T.check(Balls.chance(b,4)>plain,"a fuller Pokédex helps")
b:begin(p,"wild",{species=504,level=30,method=2})
local full=Balls.chance(b,4)
own(30)
T.check(Balls.chance(b,4)<full/1.5,"dark grass is hard with an empty one")
T.eq(Capture.duration(3,false)-Capture.duration(3,true),Capture.shakes[3]-Capture.shakes[1],"two shakes less")
T.eq((Capture.sequence(Capture.shakes[1]+1,0,true)),3,"the third shake")
T.finish("Black catching")
