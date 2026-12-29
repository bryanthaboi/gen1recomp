-- What each Ball is good for (BtlCmd_TryCaptureMon, CheckTryCaptureMon).
-- HEARTGOLD_ROM=/path/to/your.nds luajit tests/gen4/capture_test.lua
package.path="./?.lua;./?/init.lua;"..package.path
local T=require("tests.harness").suite("HeartGold Balls")
local Capture=require("src.core.game4.battle.Capture")
local floor=math.floor

-- A shake holds below this number.
local function threshold(chance)
  if chance>=255 then return "sure" end
  if chance==0 then return floor(0xffff0/63) end -- nothing divides 0xff0000
  return floor(0xffff0/floor(math.sqrt(floor(math.sqrt(floor(0xff0000/chance))))))
end
local function measured(battle,id)
  local low,high=0,65536
  battle.random=function() return 65536 end
  if Capture.roll(battle,id)==4 then return "sure" end
  while low<high do
    local middle=floor((low+high)/2)
    battle.random=function() return middle+1 end
    if Capture.roll(battle,id)==4 then low=middle+1 else high=middle end
  end
  return low
end

local base={}
local cart={member=function(_,path,id)
  assert(path=="a/0/0/2")
  return string.char(50,50,50,base[id] or 50)
end}
-- At one HP of 100, so what is left of the rate is 298/300 of it.
local function battle(foe,ally,extra)
  local b={cart=cart,turns=3,terrain=2,tile=2,player={caught={}},
    foe={species=19,catchRate=45,level=20,hp=1,maxHp=100,primary=0,secondary=0,gender=0,weight=35},
    ally={species=16,level=20,gender=0}}
  for k,v in pairs(foe or {}) do b.foe[k]=v end
  for k,v in pairs(ally or {}) do b.ally[k]=v end
  for k,v in pairs(extra or {}) do b[k]=v end
  return b
end
local function expect(b,id,rate,tenths,label,more)
  local chance=floor(floor(rate*tenths/10)*298/300)
  T.eq(measured(b,id),threshold(more and more(chance) or chance),label)
end

local clock=os.date
local function at(hour) os.date=function() return {hour=hour} end end
at(12)
T.eq(Capture.roll(battle(),1),4,"a Master Ball never fails")
expect(battle(),2,45,20,"Ultra Ball")
expect(battle(),3,45,15,"Great Ball")
expect(battle(),4,45,10,"Poké Ball")
expect(battle(),5,45,15,"Safari Ball")
expect(battle(),499,45,15,"Sport Ball")
expect(battle(),6,45,10,"Net Ball")
expect(battle({primary=11}),6,45,30,"Net Ball in the water")
expect(battle({secondary=6}),6,45,30,"Net Ball for a bug")
expect(battle(),7,45,10,"Dive Ball")
expect(battle(nil,nil,{terrain=7}),7,45,35,"Dive Ball on water")
expect(battle(),8,45,20,"Nest Ball at level 20")
expect(battle({level=1}),8,45,39,"Nest Ball at level 1")
expect(battle({level=60}),8,45,10,"Nest Ball at level 60")
expect(battle(),9,45,10,"Repeat Ball")
expect(battle(nil,nil,{player={caught={["19"]=true}}}),9,45,30,"Repeat Ball for a known one")
expect(battle(),10,45,13,"Timer Ball after three turns")
expect(battle(nil,nil,{turns=80}),10,45,40,"Timer Ball after eighty")
expect(battle(),13,45,10,"Dusk Ball at noon")
expect(battle(nil,nil,{terrain=5}),13,45,35,"Dusk Ball in a cave")
for _,row in ipairs({{3,35},{4,10},{19,10},{20,35}}) do
  at(row[1])
  expect(battle(),13,45,row[2],"Dusk Ball at "..row[1])
end
at(12)
expect(battle(),15,45,10,"Quick Ball, too late")
expect(battle(nil,nil,{turns=0}),15,45,40,"Quick Ball at once")
for _,id in ipairs({11,12,14,16,497}) do expect(battle(),id,45,10,"nothing special about "..id) end

base[19]=100
expect(battle(),492,180,10,"Fast Ball at 100 base Speed")
base[19]=99
expect(battle(),492,45,10,"Fast Ball at 99")
for _,row in ipairs({{20,45},{21,90},{41,90},{42,180},{83,180},{84,255}}) do
  expect(battle(nil,{level=row[1]}),493,row[2],10,"Level Ball with a level "..row[1])
end
expect(battle(),494,45,10,"Lure Ball on land")
expect(battle(nil,nil,{fishing=true}),494,135,10,"Lure Ball with a rod")
for _,row in ipairs({{2047,25},{2048,65},{3071,65},{3072,75},{4096,85}}) do
  expect(battle({weight=row[1]}),495,row[2],10,"Heavy Ball for "..row[1])
end
expect(battle({species=374,catchRate=3,weight=952}),495,1,10,"Heavy Ball never gets to nothing")
expect(battle({species=16,gender=1,catchRate=30}),496,240,10,"Love Ball")
expect(battle({species=16,gender=0}),496,45,10,"Love Ball for the same gender")
expect(battle({species=17,gender=1}),496,45,10,"Love Ball for another species")
expect(battle({species=35}),498,180,10,"Moon Ball for Clefairy")
expect(battle({species=25}),498,45,10,"Moon Ball for Pikachu")
expect(battle({species=35,catchRate=150}),498,255,10,"255 is the most")

expect(battle({status="sleep"}),4,45,10,"asleep",function(n) return n*2 end)
expect(battle({status="poison"}),4,45,10,"poisoned",function(n) return floor(n*15/10) end)
do
  -- Four shakes hold only when all of them do.
  local b,n=battle(),0
  b.random=function() n=n+1 return n<3 and 1 or 65536 end
  T.eq(Capture.roll(b,4),2,"it breaks out after two")
end
do
  local b=battle()
  local limit=measured(b,4)
  T.eq(Capture.chance(b,4),(limit/65536)^4*100,"the chance of four shakes")
  T.eq(Capture.chance(b,1),100,"a Master Ball always catches")
end
os.date=clock
T.finish()
