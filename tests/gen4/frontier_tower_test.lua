-- HEARTGOLD_ROM=/path/to/your.nds luajit tests/gen4/frontier_tower_test.lua
-- Challenges of the Battle Tower from the desk to the prize, with the real
-- scripts: streaks, both battles against Palmer, a pause and Continue, a loss,
-- switching off, and the five partners. Who wins a battle is decided here;
-- frontier_battle_test fights them.
local T=require("tests.harness").suite("HeartGold Battle Tower")
local rom=os.getenv("HEARTGOLD_ROM")
if not rom or rom=="" then T.finish();return end
local file=assert(io.open(rom,"rb"))
local cart=require("src.import.gen4.Cart").open(file:read("*a"))
file:close()
local F=require("tests.gen4.support.frontier")
local Save=require("src.core.game4.frontier.Save")
local Trainers=require("src.core.game4.frontier.Trainers")
local Encoder=require("src.core.SaveData")
local Binary=require("src.import.gen5.Binary")
local eq,check=T.eq,T.check
local COMING,MODE=16715,16717

local function choose(word)
  return function(_,list)
    for i,item in ipairs(list.items) do if item.text:find(word) then return i end end
    return 1
  end
end
local function heard(run,words)
  for _,text in ipairs(run.heard) do if text:gsub("%s+"," "):find(words,1,true) then return true end end
  return false
end
local function free(run)
  eq(run:var(COMING),0,"nothing is left at the desk")
  check(not run:flag(0x966),"and Continue goes where the player stands")
  check(not run.game.pc and not run.game.frontier,"the Frontier's screen is gone")
end

-- ------- three sets in a row, and Palmer at the end of the third
local run=F.run(cart,F.player(cart))
run.choose=choose("SINGLE")
local before=Encoder.encode(run.p.party)
for set=1,3 do
  run:go(265,15,6,"up")
  eq(Save.stat(run.p,1),set*7,"the streak after set "..set)
  eq(Save.stat(run.p,0),set*7,"the record after set "..set)
  eq(Save.points(run.p),({3,6,26})[set],"the Battle Points after set "..set)
  check(run:at(265,15,6),"and the player is back at the desk")
  if set==1 then eq(Encoder.encode(run.p.party),before,"the party itself is as before") end
  free(run)
end
eq(#F.fights,21,"21 battles")
eq(F.fights[21].trainer.id,305,"the last against Palmer")
eq(F.fights[21].trainer.name,"Palmer","by his name")
local met={}
for i,fight in ipairs(F.fights) do
  eq(#fight.party,3,"three of the player's in battle "..i)
  eq(#fight.trainer.party,3,"against three")
  if (i-1)%7==0 then met={} end
  check(not met[fight.trainer.id],"nobody comes twice in a set")
  met[fight.trainer.id]=true
  local low,high=1,1
  for _,mon in ipairs(fight.party) do eq(mon.level,50,"lowered to 50") end
  for _,mon in ipairs(fight.trainer.party) do eq(mon.level,50,"as they are") end
  if i<21 then
    local r=Binary.reader(cart:table(i%7==0 and "frontier.bosses" or "frontier.brackets"))
    local round=math.floor((i-1)/7)
    low,high=r.u16(round*4),r.u16(round*4+2)
    check(fight.trainer.id>=low and fight.trainer.id<=high,"battle "..i.." is with someone of that round")
  end
end
check(run.p.party[1].ribbons and run.p.party[1].ribbons["53"] and not run.p.party[4].ribbons,
  "those who beat Palmer wear his ribbon")
check(run.messages["96/88"]~=nil or Save.flag(run.p,13),"a streak of 20 has its trophy")
eq(run.p.records["30"],21,"battles won on the Trainer Card")
eq(run.p.records["16"],3,"challenges on it")

-- ------- the fourth set: a pause after three battles
run.pick=function(_,_,list) return list[3]=="REST" and #F.fights>=24 and 2 or 0 end
run:go(265,15,6,"up")
check(run.game.title~=nil and run.game.player==nil,"after a pause the title comes back")
eq(#F.fights,24,"three battles were fought")
eq(Save.of(Encoder.decode(run.disk.text)).challenge.number,4,"the next is number 4")
run.pick=function() return 0 end
local more=0
F.wins=function() more=more+1 return more<3 end
run.resume()
check(run.messages["96/16"]~=nil,"Continue goes on at once")
eq(#F.fights,27,"three more battles")
local seen={}
for i=22,27 do
  check(not seen[F.fights[i].trainer.id],"nobody comes again after the pause")
  seen[F.fights[i].trainer.id]=true
end
eq(Save.stat(run.p,1),26,"the streak ended at 26")
eq(Save.stat(run.p,0),26,"which is the record")
check(not Save.flag(run.p,8),"no streak goes on")
eq(Save.points(run.p),26,"no prize for a loss")
free(run)

-- ------- a new one starts at the bottom, and the record stays
F.wins=true
local first=#F.fights+1
run:go(265,15,6,"up")
check(F.fights[first].trainer.id<100,"the first round again")
eq(Save.stat(run.p,1),7,"a new streak")
eq(Save.stat(run.p,0),26,"below the record")

-- ------- switched off in the middle
first=#F.fights
F.wins=function() if #F.fights-first==3 then error("switched off",0) end return true end
check(not pcall(run.go,run,265,15,6,"up"),"the power goes in the third battle")
run.game.pc,run.game.frontier=nil,nil
F.wins=true
local fought=#F.fights
run.messages={}
run.resume()
check(run.messages["96/19"]~=nil,"the guide has noticed")
eq(#F.fights,fought,"the challenge is over")
eq(Save.stat(run.p,1),0,"and the streak of 7 with it")
eq(Save.stat(run.p,0),26,"not the record")
check(not Save.flag(run.p,8),"nothing goes on")
free(run)

-- ------- Palmer with his best team, and the golden trophy
local p=F.player(cart)
Save.setStat(p,0,42) Save.setStat(p,1,42) Save.setFlag(p,8,true) Save.setRound(p,0,6)
Save.setFlag(p,13,true)
run=F.run(cart,p)
run.choose=choose("SINGLE")
run:go(265,15,6,"up")
eq(F.fights[7].trainer.id,306,"battle 49 is against Palmer")
eq(Save.points(run.p),20,"20 points for that")
check(run.p.party[2].ribbons["54"],"with his other ribbon")
eq(Save.stat(run.p,0),49,"a record of 49")
-- Beyond that everyone comes from the last hundred, for 7 points.
run:go(265,15,6,"up")
for i=8,14 do check(F.fights[i].trainer.id>=200 and F.fights[i].trainer.id<300,"the best 100 from battle 50") end
eq(Save.points(run.p),27,"7 points a set")

-- ------- two at a time
run=F.run(cart,F.player(cart))
run.choose,run.team=choose("DOUBLE"),{1,2,3,4}
run:go(265,15,6,"up")
eq(#F.fights,7,"seven double battles")
check(F.fights[1].double and #F.fights[1].party==4 and #F.fights[1].trainer.party==4,"of four each")
eq(Save.stat(run.p,3),7,"a streak of its own")
eq(Save.stat(run.p,1),0,"apart from single battles")
check(run.p.party[1].ribbons==nil,"no ribbon yet")
Save.setStat(run.p,3,49) Save.setRound(run.p,1,7)
run:go(265,15,6,"up")
check(run.p.party[4].ribbons and run.p.party[4].ribbons["55"],"the Double Ability Ribbon at 50")

-- ------- with one of the five partners
run=F.run(cart,F.player(cart))
run.team,run.choose={1,2},choose("CHALLENGE")
run.onMessage=function(r,bank,id) r.refuse[2]=bank==96 and id==26 or nil end
run:go(265,11,6,"up")
eq(run.p.map,271,"the way to the partners")
local tower=run.game.frontier
for i=0,4 do
  local mons=tower.allies[i].mons
  eq(#mons,2,"partner "..i.." has two")
  for _,mon in ipairs(mons) do
    check(mon.species~=157 and mon.species~=130,"neither is one of the player's")
  end
end
run.pick=function(_,_,list) return list[2]=="REST" and #F.fights==2 and 1 or list[3]=="REST" and #F.fights==2 and 2 or 0 end
local mine
for _,o in ipairs(run.w:objects(271)) do if o.id==3 then mine=o end end
run:walk(271,mine.x,mine.z+1)
run:talk("up")
check(run.game.title~=nil,"a pause with a partner")
eq(#F.fights,2,"after two battles")
local names={}
for i,mon in ipairs(F.fights[1].partner.party) do names[i]=mon.species end
run.pick=function() return 0 end
run.resume()
eq(#F.fights,7,"seven in all")
for i,fight in ipairs(F.fights) do
  check(fight.second and fight.partner and #fight.party==2,"two against two in battle "..i)
  check(fight.trainer.id~=fight.second.id,"two different ones")
  eq(fight.partner.name,F.fights[1].partner.name,"the same partner")
  for k,species in ipairs(names) do eq(fight.partner.party[k].species,species,"with the same Pokémon") end
end
eq(Save.stat(run.p,5),7,"their streak")
eq(Save.points(run.p),3,"and their points")
free(run)

-- ------- the other rows of the menu, and who may not enter
run=F.run(cart,F.player(cart))
run.pick=function(_,_,list) return list[4]=="RETIRE" and 3 or 0 end
run.choose=choose("SINGLE")
run:go(265,15,6,"up")
eq(#F.fights,1,"retiring after a battle")
eq(Save.stat(run.p,1),1,"counts what was won")
check(not Save.flag(run.p,8),"and ends the streak")
run=F.run(cart,F.player(cart))
while #run.p.party>2 do table.remove(run.p.party,3) end
run.p.seen["150"]=true
run.choose=choose("SINGLE")
run:go(265,15,6,"up")
eq(#F.fights,0,"two aren't enough")
check(run.messages["96/92"]~=nil or run.messages["96/93"]~=nil,"and the guide says who may not enter")

-- ------- everyone's teams can be made
local count=0
for id=0,306 do
  local size=id>=305 and 3 or id>=300 and 2 or 4
  local state=id*7919+1
  local mons=Trainers.team(cart,id,size,function() state=(state*48271)%2147483647 return state%65536 end,{},{})
  local species,items={},{}
  for _,mon in ipairs(mons) do
    if species[mon.species] or mon.item~=0 and items[mon.item] then check(false,"trainer "..id.." has something twice") end
    species[mon.species],items[mon.item]=true,true
  end
  if #mons==size then count=count+1 end
end
eq(count,307,"307 trainers with full teams")
T.finish()
