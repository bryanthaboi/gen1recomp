-- HEARTGOLD_ROM=/path/to/your.nds luajit tests/gen4/frontier_castle_test.lua
-- Challenges of the Battle Castle from the desk to the prize, with the real
-- scripts: streaks, both battles against Darach, Castle Points, what is left
-- of the team from battle to battle, rest and Continue, a loss, retiring,
-- switching off, passing and double battles. Who wins is decided here;
-- frontier_castle_battle_test fights and frontier_castle_shop_test buys.
local T=require("tests.harness").suite("HeartGold Battle Castle")
local rom=os.getenv("HEARTGOLD_ROM")
if not rom or rom=="" then T.finish();return end
local file=assert(io.open(rom,"rb"))
local cart=require("src.import.gen4.Cart").open(file:read("*a"))
file:close()
local F=require("tests.gen4.support.frontier")
local S=require("tests.gen4.support.castle")
local Binary=require("src.import.gen5.Binary")
local Encoder=require("src.core.SaveData")
local Castle=require("src.core.game4.frontier.Castle")
local Roster=require("src.core.game4.battle.Roster")
local Save=require("src.core.game4.frontier.Save")
local eq,check=T.eq,T.check
local COMING,PRINT=16711,16464

local function free(run)
  eq(run:var(COMING),0,"nothing is left at the desk")
  check(not run:flag(0x966),"Continue goes where the player stands")
  check(not run.game.pc and not run.game.frontier,"the Frontier's screen is gone")
  check(run:at(277,6,9),"and the player is back at the desk")
end
-- best, streak, points, spent, points of the best streak, three ranks
local function stats(run,type)
  local out={}
  for i=0,7 do out[i+1]=Save.stat(run.p,70+8*(type or 0)+i) end
  return table.concat(out," ")
end

-- ------- three sets in a row, and Darach at the end of the third
local run=S.run(cart,F.player(cart))
local before=Encoder.encode(run.p.party)
for set=1,3 do
  run.heard,run.messages={},{}
  run:desk()
  -- All full and well: 9 and 9 and 3, with 8 for the PP, and 10 to begin with.
  eq(stats(run),("%d %d %d 0 %d 1 1 1"):format(set*7,set*7,set*(10+7*29),set*(10+7*29)),"the numbers after set "..set)
  eq(Save.points(run.p),({3,6,26})[set],"the Battle Points after set "..set)
  eq(Encoder.encode(run.p.party),before,"the player's own party still holds its items")
  check(Save.going(run.p,"castle",0),"the streak goes on")
  check((S.heard(run,"Welcome to the Battle Castle")~=nil)==(set==1),"the rules are told once")
  free(run)
end
eq(#F.fights,21,"21 battles")
eq(F.fights[21].trainer.id,313,"the last against the Castle Valet")
eq(F.fights[21].trainer.name,"Darach","by his name")
eq(F.fights[21].trainer.flags,7,"who thinks")
eq(run:var(PRINT),2,"the silver print is given at the desk")
local met={}
local r=Binary.reader(cart:table("castle.trainers"))
for i,fight in ipairs(F.fights) do
  local round=math.floor((i-1)/7)
  if (i-1)%7==0 then met={} end
  check(not met[fight.trainer.id],"nobody comes twice in a set")
  met[fight.trainer.id]=true
  eq(#fight.party,3,"three in battle "..i)
  eq(#fight.trainer.party,3,"against three")
  check(not fight.double and fight.backdrop==21,"one at a time in the Castle")
  for _,mon in ipairs(fight.party) do check(mon.level==50 and not mon.item,"of level 50, with nothing to hold") end
  local species={}
  for _,mon in ipairs(fight.trainer.party) do
    eq(mon.level,50,"theirs are as high")
    check(mon.item and not species[mon.species],"all different, and holding something")
    species[mon.species]=true
  end
  if i<21 then
    local at=round*8+(i%7==0 and 4 or 0)
    check(fight.trainer.id>=r.u16(at) and fight.trainer.id<r.u16(at+2),"battle "..i.." is with someone of that round")
    eq(fight.trainer.flags,round<2 and 0 or 1,"who thinks as much as that round does")
  end
end
eq(run.p.records["59"],3,"three visits on record")
eq(run.p.records["60"],1,"one meeting with Darach")
eq(run.p.records["62"],21,"21 battles won")
eq(run.p.records["66"],21*29,"and all points that were won")

-- ------- to the second battle with Darach
for set=4,7 do
  run.heard,run.messages={},{}
  run:desk()
  check((S.heard(run,"you may choose “Pass”")~=nil)==(set==4),"in the fourth set one hears of passing")
end
eq(#F.fights,49,"49 battles")
eq(F.fights[49].trainer.id,314,"battle 49 is against Darach")
eq(F.fights[49].trainer.flags,7,"with his best team")
eq(Save.points(run.p),26+4+5+5+20,"20 points for that")
eq(run:var(PRINT),4,"and the gold print")
eq(run.p.records["60"],2,"the second meeting on record")
local passes=0
for _,text in ipairs(run.menus) do if text=="SELF|OPPONENT|BATTLE|PASS" then passes=passes+1 end end
eq(passes,27,"but not with Darach")
run:desk()
eq(Save.points(run.p),67,"7 points a set from there on")
eq(run:var(PRINT),4,"no more prints")

-- ------- passing
local count=#F.fights
local passed
S.pick=function(_,lines) if lines[4]=="PASS" and not passed then passed=Save.stat(run.p,72) return "PASS" end end
local streak,spent=Save.stat(run.p,71),Save.stat(run.p,73)
run.menus,run.heard={},{}
run:desk()
eq(#F.fights-count,6,"one battle less")
eq(Save.stat(run.p,71),streak+7,"which counts all the same")
eq(Save.stat(run.p,73),spent+50,"for 50 points")
eq(Save.stat(run.p,72),passed-50+6*29,"and brings none")
eq(run.menus[3],"CONTINUE|REST|RETIRE","there is nothing to record")
S.pick=function(_,lines) if lines[4]=="PASS" and not passed then passed=true Save.setStat(run.p,72,49) return "PASS" end end
passed=nil
count=#F.fights
run.heard={}
run:desk()
eq(#F.fights-count,7,"without the points one has to fight")
check(S.heard(run,"You have insufficient CP"),"as one is told")

-- ------- what is left goes on to the next battle
local function hurt(how,rows)
  for i,row in pairs(rows) do for key,value in pairs(row) do how.party[i][key]=value end end
end
run=S.run(cart,F.player(cart))
local heard={}
local top
F.wins=function(how)
  local n=#F.fights
  if n==1 then
    top=Roster.mon(cart,how.party[2]).maxHp
    local key=Roster.mon(cart,how.party[1]).moves[1].key
    hurt(how,{{hp=0,status="burn",pp={[key]=2}},{hp=math.floor(top/2),status="sleep",sleep=3},{hp=1}})
  elseif n==2 then
    eq(how.party[1].hp,1,"who fainted gets up with one HP")
    check(not how.party[1].status and not how.party[2].status,"and is well again, like the rest")
    eq(how.party[2].hp,math.floor(top/2),"but nobody is healed")
    local mon=Roster.mon(cart,how.party[1])
    eq(mon.pp[mon.moves[1].key],2,"nor gets PP back")
    hurt(how,{{hp=0},{hp=0},{hp=1,status="poison"}})
  end
  return true
end
S.pick=function(run,lines)
  heard[#F.fights]=heard[#F.fights] or Save.stat(run.p,72)
end
run:desk()
F.wins=true
-- One fainted, one asleep with half its HP, one with 1 HP, and a move used up.
local maxPP=Roster.mon(cart,F.fights[1].party[1]).moves[1].maxPP
local used=maxPP-2
eq(heard[1]-heard[0],3+2+3+1+1+(used<=5 and 8 or used<=10 and 6 or used<=15 and 4 or 0),"what the first is worth")
eq(heard[2]-heard[1],3+1+8,"and the second")
eq(heard[3]-heard[2],3*3+1+1+1+3+8,"and the third, with nobody at more than half")

-- ------- rest after three battles, and Continue
run=S.run(cart,F.player(cart))
before=Encoder.encode(run.p.party)
F.wins=function(how)
  if #F.fights==3 then
    local mon=Roster.mon(cart,how.party[2])
    hurt(how,{{hp=20,item=234},{hp=7,pp={[mon.moves[1].key]=1}}})
  end
  return true
end
S.pick=function(_,lines) if lines[3]=="REST" and #F.fights==3 then return "REST" end end
run:desk()
check(run.game.title~=nil and run.game.player==nil,"after a rest the title comes back")
eq(#F.fights,3,"three battles were fought")
local text=run.disk.text
local kept=Save.of(Encoder.decode(text)).challenge
eq(kept.battle,3,"the fourth is next")
eq(Encoder.encode(assert(Encoder.decode(text)).party),before,"the party on the disk is the player's")
local points=Save.stat(assert(Encoder.decode(text)),72)
local first=Roster.mon(cart,F.fights[3].party[2]).moves[1].maxPP-1
eq(points,10+3*29-2-2-8+(first<=5 and 8 or first<=10 and 6 or first<=15 and 4 or 0),"with the points so far")
S.pick=nil
run.menus={}
run.resume()
eq(run.menus[1],"CONTINUE|REST|RETIRE","the same question comes again, without a record")
eq(#F.fights,7,"seven in all")
local fourth=F.fights[4].party
eq(fourth[1].hp,20,"hurt as before")
eq(fourth[1].item,234,"with what was rented")
eq(fourth[2].hp,7,"the other one too")
local mon=Roster.mon(cart,fourth[2])
eq(mon.pp[mon.moves[1].key],1,"and its PP")
met={}
for _,fight in ipairs(F.fights) do
  check(not met[fight.trainer.id],"nobody comes again after the rest")
  met[fight.trainer.id]=true
end
eq(Save.stat(run.p,71),7,"with the whole streak")
eq(Save.points(run.p),3,"and the prize")
eq(Encoder.encode(run.p.party),before,"the party is as it was")
free(run)
F.wins=true

-- ------- a kept one that is broken
for _,spoil in ipairs({
  function(c) c.trainers[3]=9999 end,function(c) c.party[1].hp=-1 end,function(c) c.party=nil end,
  function(c) c.battle=7 end,function(c) c.slots[2]=c.slots[1] end,function(c) c.type=2 end,
  function(c) c.party[2].status="fine" end,function(c) c.party[3].pp[4]="x" end,
}) do
  local p=assert(Encoder.decode(text))
  check(Castle.waiting(cart,p),"what was kept can be used")
  spoil(Save.of(p).challenge)
  check(not Castle.waiting(cart,p),"but not if it is broken")
end

-- ------- a loss
run=S.run(cart,F.player(cart))
run:desk()
Save.setStat(run.p,75,3) Save.setStat(run.p,76,2) Save.setStat(run.p,77,2)
F.wins=function() return #F.fights<10 end
run.heard,run.messages={},{}
run:desk()
F.wins=true
eq(#F.fights,10,"it ends with the first loss")
local all=213+10+2*29
eq(stats(run),("9 9 %d 0 %d 1 1 1"):format(all,all),"the streak ended at 9, and the ranks are gone")
check(not Save.going(run.p,"castle",0),"no streak goes on")
eq(Save.points(run.p),3,"no prize for a loss")
free(run)
run:desk()
eq(stats(run),("9 7 213 0 %d 1 1 1"):format(all),"a new streak begins with 10 points")

-- ------- switched off in the middle
for _,row in ipairs({{0,1},{14,3}}) do
  run=S.run(cart,F.player(cart))
  if row[1]>0 then
    Save.setStat(run.p,71,42) Save.setStat(run.p,70,42) Save.setGoing(run.p,"castle",0,true)
    run.p.vars[tostring(PRINT)]=2
  end
  run:desk()
  local first=#F.fights
  local streak,best=Save.stat(run.p,71),Save.stat(run.p,70)
  F.wins=function() if #F.fights-first==3 then error("switched off",0) end return true end
  check(not pcall(run.desk,run),"the power goes in the third battle")
  run.game.pc,run.game.frontier=nil,nil
  F.wins=true
  local fought=#F.fights
  run.messages={}
  run.resume()
  eq(#F.fights,fought,"the challenge is over")
  check(next(run.messages)~=nil,"the servant has noticed")
  eq(Save.stat(run.p,71),0,"and the streak with it")
  eq(Save.stat(run.p,72),0,"and the points")
  eq(Save.stat(run.p,70),best,"not the record")
  check(not Save.going(run.p,"castle",0),"nothing goes on")
  free(run)
end

-- ------- retiring
run=S.run(cart,F.player(cart))
S.pick=function(_,lines) if lines[4]=="RETIRE" then return "RETIRE" end end
run:desk()
eq(#F.fights,1,"retiring after a battle")
eq(Save.stat(run.p,71),1,"counts what was won")
check(not Save.going(run.p,"castle",0),"and ends the streak")
free(run)

-- ------- double battles
run=S.run(cart,F.player(cart),"DOUBLE")
for _=1,3 do run:desk() end
eq(#F.fights,21,"seven battles a set")
eq(Save.stat(run.p,79),21,"a streak of its own")
eq(Save.stat(run.p,71),0,"apart from the first")
for _,fight in ipairs(F.fights) do
  check(fight.double,"two at a time")
  eq(#fight.party,3,"of three")
  check(fight.trainer.id<300,"there is no Castle Valet in double battles")
end
eq(Save.points(run.p),10,"3, 3 and 4 points")
eq(run:var(PRINT),0,"and no print")

-- ------- a record of a battle cannot be kept, but the challenge goes on
run=S.run(cart,F.player(cart))
S.pick=function(_,lines) if lines[2]=="RECORD" and #F.fights==1 then return "RECORD" end end
run:desk()
eq(run.menus[2],"CONTINUE|RECORD|REST|RETIRE","it is offered")
local after
for i=3,#run.menus do if run.menus[i]=="CONTINUE|REST|RETIRE" then after=i break end end
check(after,"the row is gone after that")
eq(#F.fights,7,"and all seven are fought")

-- ------- everyone else in the hall, and the rows of the desk without a challenge
run=S.run(cart,F.player(cart))
run.choose=function(_,list) return #list.items end
for _,at in ipairs({{6,9,"up"},{14,14,"up"},{8,13,"up"},{12,5,"up"},{20,6,"up"},{14,6,"up"},{9,8,"up"},{2,15,"up"}}) do
  run.messages={}
  run:go(277,unpack(at))
  check(next(run.messages) or run.game.pc,"an answer at "..at[1].." "..at[2])
end
run.messages={}
run:desk()
check(run.messages["109/6"],"CANCEL at the desk")
local first=true
run.choose=function(_,list)
  if not first then return #list.items end
  first=false
  for i,item in ipairs(list.items) do if item.text=="INFO" then return i end end
end
run:desk()
check(not first,"INFO at the desk")
run.choose=function(_,list) return #list.items end
run:go(277,6,10,"left")
check(run.messages["109/6"],"the desk for two systems can be left")

-- ------- whom the tables let come, for every round
local function dice(seed) return function() seed=(seed*1103515245+12345)%2147483648 return math.floor(seed/65536) end end
for type=0,1 do
  for round=0,8 do
    for seed=1,20 do
      local list=Castle.trainers(cart,type,round,dice(seed*977+round*31+type))
      eq(#list,14,"fourteen can come")
      local seen={}
      for at,id in ipairs(list) do
        check(not seen[id],"all different")
        seen[id]=true
        local brain=type==0 and ({[21]=313,[49]=314})[round*7+at]
        if brain then eq(id,brain,"the Castle Valet")
        else
          local from=math.min(round,7)*8+(at%7==0 and 4 or 0)
          check(id>=r.u16(from) and id<r.u16(from+2),"someone of round "..round)
        end
      end
    end
  end
end
T.finish()
