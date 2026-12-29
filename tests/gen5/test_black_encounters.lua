local T=require("tests.harness")
local Battle=require("src.core.game5.Battle")
local path=os.getenv("BLACK_ROM")
if not path then
  print("Black encounter tables skipped (set BLACK_ROM)")
  return
end
local file=assert(io.open(path,"rb"))
local cart=require("src.import.gen5.Cart").open(file:read("*a"))
file:close()
local b=Battle.new(cart)
local function advance()
  for _=1,60 do
    if b.mode~="message" then return end
    b:press("start")
  end
  error("battle did not return to a choice or result")
end
local function play(...)
  for _,button in ipairs({...}) do b:press(button) end
  advance()
end

local function catch()
  play("left","a")
  require("src.core.game5.battle.BattleBag").tap(b,160,40)
  play("a","a")
end

local oldRandom=math.random
math.random=function(n,m) return m or n or 0 end
local p={name="Test",money=0,balls=5,potions=0,inventory={},stage=0,seen={},caught={},party={},boxes={}}
T.check(not b:begin(p,"wild",{area=5}) and b.result=="lose","no usable member")
local lead=b:mon(501,80)
lead.moves={{id=55,pp=b:move(55).pp}}
p.party={b:mon(495,5),lead}
p.party[1].hp=0
T.eq(b:rate(2,1,1),8,"spring grass rate")
T.eq(b:rate(2,1,4),0,"winter grass disabled")
T.eq(b:rate(65535),0,"no table for empty zone")
T.check(not b:begin(p,"wild",{area=2,season=4}) and b.result=="none","unavailable season")
T.eq(b.data:wild(1,5,1).id,535,"regular grass table")
T.eq(b.data:wild(1,5,1).level,12,"level from slot")
T.eq(b.data:wild(21,5,1).id,519,"weighted slot boundary")
T.check(b:begin(p,"wild",{area=5}),"ordinary encounter starts")
b.foe.abilitySlot=1
T.eq(b.hero,lead,"first healthy party member leads")
T.check(p.seen[tostring(b.foe.id)] and not p.caught[tostring(b.foe.id)],"wild sighting")
advance()
play("a","a")
T.eq(b.foe.hp,1,"Sturdy survives a knockout from full HP")
play("a","a")
T.eq(b.result,"win","ordinary wild defeat")
T.eq(lead.moves[1].pp,b:move(55).pp-2,"PP spent in wild battle")
T.check(b:valid(lead),"post-battle lead validates")

local custom=b.data:trainer(11)
T.eq(custom.party[1].moves[1].id,44,"trainer uses explicit move list")
T.eq(b.data:trainer(56).party[1].item,155,"trainer held item")
T.check(b:begin(p,"trainer",{trainerId=6}),"regular trainer challenge")
T.eq(b.opponent.class,cart:member("a/0/9/2",6):byte(2),"class from trainer record")
T.eq(#b.foes,2,"full team loaded")
T.eq(b.foe.id,554,"first trainer member")
advance()
T.check(p.seen["554"] and not p.seen["532"],"reserve hidden until sent out")
catch()
T.eq(p.balls,5,"trainer capture prevented")
play("a","a")
T.eq(b.mode,"commands","next member awaits a command")
T.eq(b.foe.id,532,"trainer reserve")
T.check(p.seen["532"] and b.foes[1].hp==0,"seen and fainted records")
T.eq(p.money,0,"no prize between team members")
play("a","a")
T.eq(b.result,"win","trainer completion")
T.eq(p.money,b.prize*4*b.foe.level,"one prize for full team")
T.check(not b.script and b:valid(lead),"script ends and lead validates")

for i=3,6 do p.party[i]=b:mon(506,i) end
local stored=b:mon(519,5)
p.boxes[1]={[1]=stored,[3]=stored}
b:begin(p,"wild",{species=535,level=12})
advance()
-- Force successful shake rolls. The storage test needs a caught opponent
-- even when the Pokédex is empty and the target has full HP.
local high=math.random
math.random=function(n,m) if n==65536 then return 1 end return high(n,m) end
catch()
math.random=high
T.eq(b.result,"caught","capture with full party")
T.eq(p.balls,4,"one ball spent")
T.eq(#p.party,6,"party limit")
T.eq(p.boxes[1][1],stored,"occupied slot preserved")
T.eq(p.boxes[1][2],b.foe,"first free storage slot")
T.check(b:valid(b.foe) and p.caught["535"] and p.seen["535"],"stored catch validates")
for box=1,24 do
  p.boxes[box]={}
  for slot=1,30 do p.boxes[box][slot]=stored end
end
b:begin(p,"wild",{species=535,level=12})
advance()
catch()
T.check(b.sack.line~=nil,"the Bag reports full boxes")
play("b","b","b","b")
T.eq(p.balls,4,"full storage never spends a ball")
T.eq(b.mode,"commands","battle continues on full storage")
play("down","a")
T.eq(b.result,"run","return to field")

-- Check the complete table shapes without running the field, saving, or
-- allocating textures. Exercising both ends catches stride and mask errors.
for id=1,cart.maxSpecies do
  T.check(b:valid(b:mon(id,100)),"valid party member "..id)
end
for id=1,cart:archive("a/0/9/2").count-1 do
  local team=b.data:trainer(id)
  T.eq(#team.party,cart:member("a/0/9/2",id):byte(4),"trainer team "..id)
  for _,mon in ipairs(team.party) do
    T.check(#mon.moves>0 and #mon.moves<=4,"trainer moves "..id)
  end
end
for area=0,cart:archive("a/1/2/6").count-1 do
  for season=1,#cart:member("a/1/2/6",area)/232 do
    for method=1,7 do
      if b:rate(area,method,season)>0 then
        for _,roll in ipairs({1,100}) do
          T.check(b:valid(b.data:wild(roll,area,method,season)),"encounter "..area.."/"..season.."/"..method)
        end
      end
    end
  end
end
math.random=oldRandom
T.finish("Black encounter and trainer tables")
