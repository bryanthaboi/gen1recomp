-- HEARTGOLD_ROM=/path/to/your.nds luajit tests/gen4/pokeathlon_data_test.lua
-- The Pokéathlon's numbers: performance, computer teams, places, points and
-- what is saved.
local T=require("tests.harness").suite("HeartGold Pokéathlon numbers")
local Scores=require("src.core.game4.pokeathlon.Scores")
local Save=require("src.core.game4.pokeathlon.Save")

local function ranks(results,lowest)
  local out={}
  for _,entry in ipairs(Scores.rank(results,lowest)) do out[#out+1]=entry.team.."="..entry.rank end
  return table.concat(out," ")
end
T.eq(ranks({5,9,5,1}),"2=0 1=1 3=1 4=3","equal results share a place")
T.eq(ranks({5,9,5,1},true),"4=0 1=1 3=1 2=3","the lowest time wins")
T.eq(ranks({7,7,7,7}),"1=0 2=0 3=0 4=0","all four together")

-- Saves, from one that only has points.
local p={pokeathlon={points=40}}
T.check(Save.valid(p.pokeathlon),"an older save")
Save.addPoints(p,99999);T.eq(Save.points(p),99999,"at most 99999 points")
Save.addPoints(p,-300);T.eq(Save.points(p),99699,"points are spent")
Save.addMedal(p,25,1);Save.addMedal(p,25,1);Save.addMedal(p,25,4);Save.addMedal(p,4,0)
T.check(Save.medals(p,25)==18 and Save.medalCount(p)==3,"medals count once")
for _,score in ipairs({1500,1400,1600,1400,1700,1300,1800}) do Save.addResult(p,0,score,{25,4,7}) end
local top={}
for i,entry in ipairs(Save.event(p,0).top) do top[i]=entry.score end
T.same(top,{1300,1400,1400,1500,1600},"the five fastest")
T.eq(Save.event(p,0).times,7,"every play counts")
Save.addResult(p,2,10,{25,4,7});Save.addResult(p,2,12,{25,4,7})
T.eq(Save.record(p,2),12,"elsewhere more is better")
T.eq(Save.packed({species=351,form=2}),2399,"species and form in one number")
T.same({Save.unpacked(2399)},{351,2},"and back")
Save.buyCard(p,0);Save.buyCard(p,1);T.eq(Save.nextCard(p),2,"the third card is next")
Save.buyToday(p,3);T.check(Save.bought(p,3) and not Save.bought(p,2),"once a day")
p.pokeathlon.daily.day="20090101";T.check(not Save.bought(p,3),"the next day it is back")
Save.add(p,"playTime",70000);T.eq(Save.count(p,"playTime"),59999,"the clock stops at 999 hours")
Save.fans(p,10);Save.fans(p,-15);T.eq(Save.count(p,"fans"),0,"never fewer than no fans")
Save.setStatues(p,{{species=1,gender=0,form=0},{species=2,gender=1,form=0},{species=3,gender=0,form=0}})
Save.setCourse(p,1,{total=460,scores={150,160,150},mons={{species=1},{species=2},{species=3}}})
T.check(Save.valid(p.pokeathlon),"all of it can be saved")
local function broken(name,value)
  local copy={points=0}
  copy[name]=value
  T.check(not Save.valid(copy),"a broken "..name)
end
broken("points",-1);broken("medals",{["25"]=32});broken("medals",{["0"]=1});broken("counts",{joined=-1})
broken("events",{["10"]={times=0,top={}}});broken("events",{["1"]={times=1,top={{score=1,mons={1,2}}}}})
broken("courses",{["0"]={total=1000,scores={0,0,0},mons={}}});broken("cards",{["27"]=true})
broken("statues",{{species=1}});broken("daily",{day=1,bought={}})

local rom=os.getenv("HEARTGOLD_ROM")
if not rom then T.finish();return end
local file=assert(io.open(rom,"rb"))
local cart=require("src.import.gen4.Cart").open(file:read("*a"));file:close()
local Data=require("src.core.game4.pokeathlon.Data")
local Stats=require("src.core.game4.pokeathlon.Stats")
local Teams=require("src.core.game4.pokeathlon.Teams")
local game={cart=cart,player={sprite=0,name="GOLD",trainerId=1},dialogue=require("src.core.game4.Dialogue").new(cart)}

for course,events in pairs({[0]={0,1,6},{3,2,9},{8,9,1},{7,6,3},{5,4,0}}) do
  T.same(Data.course(cart,course),events,"the events of course "..course)
end
for event,score in pairs({[0]=1500,60,60,120,50,400,16*1024,80,40}) do
  local places=Scores.points(cart,event,Scores.rank({score,score,score,score},event==0))
  T.eq(places[1].points,({[0]=200,180,180,120,126,114,160,120,120})[event],"points of event "..event)
end
local goals=Scores.points(cart,9,Scores.rank({3,3,1,0}))
T.same({goals[1].points,goals[2].points,goals[3].points,goals[4].points},{95,95,75,60},
  "two at the top both get what second place does")

-- Pikachu: its file, and the luck of a day.
local base=Stats.base(cart,25)
T.check(#base.base==5 and base.size>=1 and base.size<=3 and base.wide>=1 and base.wide<=3,"a file")
for species=1,493 do
  local b=Stats.base(cart,species)
  for i=1,5 do
    if not (b.low[i]<=b.base[i] and b.base[i]<=b.high[i] and b.high[i]<=4) then error("species "..species) end
  end
end
local mon={species=25,pid=1234567890,moves={},level=20}
local dull=Stats.today(cart,mon,nil,1)
local juiced=Stats.today(cart,mon,{127,127,127,127,127},1)
for i=1,5 do
  T.check(juiced[i].stars>=dull[i].stars and juiced[i].stars==base.high[i]
    or juiced[i].stars==base.base[i]+4,"a full measure of juice gives all it can")
end
local seen={}
for day=1,31 do for i=1,5 do seen[Stats.today(cart,mon,nil,day)[i].change]=true end end
T.check(seen[0],"most days are usual")
T.same(Stats.course(dull),{dull[1].stars,dull[5].stars,dull[4].stars,dull[2].stars,dull[3].stars},"a course's order")

math.randomseed(5)
for _=1,50 do
  local chosen=Teams.choose(2,true,math.random)
  T.check(#chosen==3 and chosen[1]~=chosen[2] and chosen[2]~=chosen[3] and chosen[1]~=chosen[3],"three different teams")
  for _,n in ipairs(chosen) do T.check(n>=61 and n<=65,"of the Supreme Cup's Skill Course") end
end
for number=1,100 do
  local team=Teams.npc(game,number)
  T.check(#team.name>0 and #team.mons==3 and team.picture>0 and #team.mons[3].nickname>0,"team "..number)
end
T.finish()
