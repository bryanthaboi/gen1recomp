-- HEARTGOLD_ROM=/path/to/your.nds luajit tests/gen4/safari_story_test.lua
-- Whole visits to the Safari Zone with the real maps, scripts, messages and
-- battles: Baoba's tests, the gate, and every way a visit can end. The region
-- is opened in memory. TRACE=1 lists every message.
local T=require("tests.harness").suite("HeartGold Safari Zone")
local rom=os.getenv("HEARTGOLD_ROM")
if not rom or rom=="" then T.finish();return end
local file=assert(io.open(rom,"rb"))
local cart=require("src.import.gen4.Cart").open(file:read("*a"))
file:close()
local Safari=require("tests.gen4.support.safari_run")
local Calls=require("src.core.game4.Calls")
local Zone=require("src.core.game4.safari.Zone")
local check,eq=T.check,T.eq
math.randomseed(7)

local function told(r,...)
  local at=1
  for _,key in ipairs({...}) do
    while r.said[at] and r.said[at]~=key do at=at+1 end
    if not r.said[at] then return check(false,"no "..key.." in "..table.concat(r.said," ")) end
  end
  check(true,"messages")
end
local function forget(r) r.said={} end
local function stage(r) return r.p.vars[tostring(0x4057)] end
local function outside(r,what)
  eq(r.p.map,173,what..": at the gate")
  eq(Zone.active(r.p),false,what..": over")
  eq(Zone.balls(r.p),0,what..": the Balls are gone")
  eq(r:var(0x40E3),0,what..": the scene is over")
  check(r:continue(),what..": saved and continued")
end
local function enter(r)
  forget(r)
  r:go(173,4,6)
  r:talk("up")
  eq(r.p.map,357,"inside")
  return r
end

for _,sprite in ipairs({0,97}) do
  local r=Safari.new(cart,sprite)
  r:go(173,5,14)
  told(r,"135/29","135/30")
  eq(stage(r),2,"the first test")
  r:go(173,7,13):talk("up")
  told(r,"135/33")
  local money=r.p.money
  enter(r)
  told(r,"135/0","135/2","135/4","135/5","135/6")
  eq(r.p.money,money-500,"the fee")
  eq(Zone.active(r.p),true,"the visit has begun")
  eq(Zone.balls(r.p),30,"with 30 Balls")
  check(r:continue(),"saved inside")
  eq(#r.p.safari.sets[1],6,"six areas")
  -- Geodude, and what else happens in a battle.
  forget(r)
  local count=#r.p.party
  Safari.meet(r,74,15,Safari.pick(1,Safari.lowest))
  eq(#r.p.party,count+1,"caught")
  eq(r.p.party[count+1].species,74,"Geodude")
  eq(r.p.party[count+1].ball,5,"in a Safari Ball")
  eq(r.p.party[count+1].metLocation,202,"in the Safari Zone")
  eq(Zone.balls(r.p),29,"one less")
  eq(r.game.battle,nil,"back in the field")
  eq(r.p.map,357,"where it was")
  local rounds=0
  local bait=Safari.pick(2,Safari.highest)
  Safari.meet(r,19,15,function(b)
    rounds=rounds+1
    if rounds==4 then return Safari.pick(3,Safari.lowest)(b) end
    bait(b)
  end)
  eq(rounds,4,"bait, bait, bait and away")
  eq(Zone.balls(r.p),29,"without a Ball")
  -- Out through the door, first by mistake.
  r:walk(357,79,99)
  r.no["135/7"]=true
  forget(r)
  r:press("down")
  r:press("down")
  Safari.settle(r)
  told(r,"135/7")
  eq(r.p.map,357,"in again")
  eq(Zone.balls(r.p),29,"with the same Balls")
  r.no["135/7"]=nil
  forget(r)
  r:walk(357,79,99)
  r:press("down")
  r:press("down")
  Safari.settle(r)
  told(r,"135/7","135/8","135/9")
  outside(r,"by the door")
  -- The test is passed.
  forget(r)
  r:go(173,7,13):talk("up")
  told(r,"135/32")
  eq(stage(r),3,"which Baoba is glad of")
  eq(r.p.safari.told,Calls.minutes(r.p),"and he counts the hours")

  -- The last Ball without a catch.
  enter(r)
  r.p.safari.balls=1
  forget(r)
  Safari.meet(r,19,15,Safari.pick(1,Safari.highest))
  told(r,"135/9")
  outside(r,"without Balls")
  -- And with one.
  enter(r)
  r.p.safari.balls=1
  forget(r)
  Safari.meet(r,19,15,Safari.pick(1,Safari.lowest))
  told(r,"427/1","135/9")
  outside(r,"after the last catch")
  -- No room is left.
  enter(r)
  r.p.box=r.p.box or {}
  local keep=r.p.party[1]
  while #r.p.party<6 do r.p.party[#r.p.party+1]={species=19,level=5} end
  require("src.core.game4.battle.Roster").prepare(cart,r.p)
  forget(r)
  local space=require("src.core.game4.battle.Roster").hasSpace
  require("src.core.game4.battle.Roster").hasSpace=function() return false end
  Safari.meet(r,19,15,Safari.pick(3,Safari.lowest))
  told(r,"427/2","135/9")
  outside(r,"with full Boxes")
  require("src.core.game4.battle.Roster").hasSpace=space
  for i=#r.p.party,2,-1 do r.p.party[i]=nil end
  eq(r.p.party[1].species,keep.species,"the first one is still there")
  -- Retire.
  enter(r)
  forget(r)
  r.game.events:begin(8806)
  Safari.settle(r)
  told(r,"427/3","135/9")
  outside(r,"retired")
  -- No money.
  r.p.money=499
  forget(r)
  r:go(173,4,6):talk("up")
  told(r,"135/0","135/10")
  eq(r.p.map,173,"not without money")

  -- Three hours later he has called (142), and wants a Sandshrew.
  r.p.money=20000
  r.p.vars[tostring(0x4057)]=4
  forget(r)
  r:go(173,5,14)
  told(r,"135/34")
  eq(stage(r),5,"the second test")
  check(not r.p.flags[tostring(793)],"and the machine can be used")
  forget(r)
  r:go(173,7,13):talk("up")
  told(r,"135/41")
  eq(stage(r),5,"not without one")
  enter(r)
  Safari.meet(r,27,15,Safari.pick(1,Safari.lowest))
  eq(r.p.party[#r.p.party].species,27,"Sandshrew")
  r.game.events:begin(8806)
  Safari.settle(r)
  outside(r,"with Sandshrew")
  forget(r)
  r:go(173,7,13):talk("up")
  told(r,"135/37","135/38","135/39")
  eq(stage(r),6,"every test is passed")
  eq(r.p.safari.told,Calls.minutes(r.p),"the objects come by phone")
  -- With the first objects he explains them once, and then answers questions.
  Calls.arrange(r.p,1,true)
  r.p.vars[tostring(0x4057)]=7
  r.no["135/45"]=true
  forget(r)
  r:go(173,7,13):talk("up")
  told(r,"135/43","135/44","135/45","135/53")
  forget(r)
  r:talk("up")
  told(r,"135/45","135/53")
  eq(#r.said,2,"but only once")
  r.no["135/45"]=nil
  check(r:continue(),"saved at the end")
end
T.finish()
