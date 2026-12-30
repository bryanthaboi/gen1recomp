-- HEARTGOLD_ROM=/path/to/your.nds luajit tests/gen4/frontier_factory_test.lua
-- Challenges of the Battle Factory from the desk to the prize, with the real
-- scripts: streaks, both battles against Thorton, trades, hints, rest and
-- Continue, a loss, retiring, switching off, Open Level and double battles.
-- Who wins is decided here; frontier_factory_battle_test fights.
local T=require("tests.harness").suite("HeartGold Battle Factory")
local rom=os.getenv("HEARTGOLD_ROM")
if not rom or rom=="" then T.finish();return end
local file=assert(io.open(rom,"rb"))
local cart=require("src.import.gen4.Cart").open(file:read("*a"))
file:close()
local F=require("tests.gen4.support.frontier")
local S=require("tests.gen4.support.factory")
local Binary=require("src.import.gen5.Binary")
local Encoder=require("src.core.SaveData")
local Factory=require("src.core.game4.frontier.Factory")
local Save=require("src.core.game4.frontier.Save")
local Trainers=require("src.core.game4.frontier.Trainers")
local eq,check=T.eq,T.check
local COMING,PRINT=16706,16462

local function free(run)
  eq(run:var(COMING),0,"nothing is left at the desk")
  check(not run:flag(0x966),"Continue goes where the player stands")
  check(not run.game.pc and not run.game.frontier,"the Frontier's screen is gone")
  check(run:at(275,21,7),"and the player is back at the desk")
end
local function names(list)
  local out={}
  for i,mon in ipairs(list) do out[i]=mon.species end
  return table.concat(out,",")
end
local function word(id) return require("src.core.game4.Dialogue").new(cart):message(237,id) end
-- How the tables say a trainer's Pokémon are chosen.
local function row(name,at)
  local r=Binary.reader(cart:table(name))
  return {r.u16(at*8),r.u16(at*8+2),r.u16(at*8+4),r.u8(at*8+6)}
end
local function sets(id,open)
  local name=open and "factory.sets100" or "factory.sets50"
  for i=0,9 do local one=row(name,i) if id<one[1] or i==9 then return one[2],one[3],one[4] end end
end

-- ------- three sets in a row, and Thorton at the end of the third
local run=S.run(cart,F.player(cart))
local before=Encoder.encode(run.p.party)
for set=1,3 do
  run.heard,run.messages={},{}
  run:desk()
  eq(Save.stat(run.p,11),set*7,"the streak after set "..set)
  eq(Save.stat(run.p,10),set*7,"the record after set "..set)
  eq(Save.points(run.p),({5,10,30})[set],"the Battle Points after set "..set)
  eq(Encoder.encode(run.p.party),before,"the player's own party is as before")
  -- The hint about the first opponent, who comes in set+1 kinds of words.
  local first=F.fights[set*7-6].trainer.party
  if set==1 then
    for _,mon in ipairs(first) do check(S.heard(run,word(mon.species)),"the first hint names all three") end
  elseif set==2 then
    check(S.heard(run,word(first[1].species)) and S.heard(run,word(first[2].species)),"the second names two")
  else check(S.heard(run,"First out will be") and S.heard(run,word(first[1].species)),"the third the first of them") end
  free(run)
end
eq(#F.fights,21,"21 battles")
eq(F.fights[21].trainer.id,309,"the last against the Factory Head")
eq(F.fights[21].trainer.name,"Thorton","by his name")
eq(F.fights[21].trainer.flags,7,"who thinks")
check(S.heard(run,"the Factory Head with no right of refusal"),"it is announced")
check(S.heard(run,"You’ve rented "..word(F.fights[21].party[1].species)),"he knows what was rented")
eq(run:var(PRINT),2,"the silver print is given at the desk")
check(run.messages["107/15"],"with its words")
local met={}
for i,fight in ipairs(F.fights) do
  local round=math.floor((i-1)/7)
  if (i-1)%7==0 then met={} end
  check(not met[fight.trainer.id],"nobody comes twice in a set")
  met[fight.trainer.id]=true
  eq(#fight.party,3,"three rented ones in battle "..i)
  eq(#fight.trainer.party,3,"against three")
  check(not fight.double and fight.backdrop==19,"one at a time in the Factory")
  if i%7~=1 then eq(names(fight.party),names(F.fights[i-1].party),"the same three without a trade") end
  local species,items={},{}
  for _,list in ipairs({fight.party,fight.trainer.party}) do
    for _,mon in ipairs(list) do
      eq(mon.level,50,"all of level 50")
      check(not species[mon.species],"no species twice in battle "..i)
      check(not items[mon.item],"and no item")
      species[mon.species],items[mon.item]=true,true
    end
  end
  if i<21 then
    local r=Binary.reader(cart:table("factory.trainers"))
    local at=round*8+(i%7==0 and 4 or 0)
    check(fight.trainer.id>=r.u16(at) and fight.trainer.id<r.u16(at+2),"battle "..i.." is with someone of that round")
    eq(fight.trainer.flags,round<2 and 0 or 1,"who thinks as much as that round does")
  end
end
eq(run.p.records["60"],1,"one meeting with Thorton on record")
eq(run.p.records["61"],21,"and 21 battles won")
eq(run.p.records["65"],nil,"and no trade")
eq(Save.stat(run.p,13),3,"renting counts as a trade each time")

-- ------- trades, to the second battle with Thorton
local traded=0
S.trade=function(screen)
  traded=traded+1
  local own,other=traded%3,(traded+1)%3
  check(names(screen.others)==names(F.fights[#F.fights].trainer.party),"those who were beaten can be had")
  S.want=names({own==0 and screen.others[other+1] or screen.party[1],own==1 and screen.others[other+1] or screen.party[2],
    own==2 and screen.others[other+1] or screen.party[3]})
  return {own,other}
end
for set=4,7 do run.heard,run.messages={},{} run:desk() end
eq(#F.fights,49,"49 battles")
eq(traded,24,"a trade before each but the first of a set")
eq(names(F.fights[49].party),S.want,"the team that came of it")
eq(F.fights[49].trainer.id,310,"battle 49 is against Thorton")
eq(F.fights[49].trainer.flags,7,"with his best team")
eq(Save.points(run.p),30+5+7+7+20,"20 points for that")
eq(run:var(PRINT),4,"and the gold print")
check(run.messages["107/14"],"with its words")
eq(run.p.records["60"],2,"the second meeting on record")
eq(run.p.records["65"],24,"24 trades on record")
eq(Save.stat(run.p,13),31,"and 31 with the rentals")
eq(Save.stat(run.p,12),31,"the most there were")
run.heard={}
run:desk()
eq(Save.points(run.p),78,"9 points a set from there on")
eq(run:var(PRINT),4,"no more prints")

-- ------- rest after three battles, and Continue
S.trade=false
run=S.run(cart,F.player(cart))
run.pick=function(_,_,list) return list[3]=="REST" and #F.fights==3 and 2 or 0 end
run:desk()
check(run.game.title~=nil and run.game.player==nil,"after a rest the title comes back")
eq(#F.fights,3,"three battles were fought")
local kept=Save.of(Encoder.decode(run.disk.text)).challenge
eq(kept.battle,3,"the fourth is next")
local rented,beaten=names(F.fights[3].party),names(F.fights[3].trainer.party)
S.trade=function(screen)
  if #F.fights==3 then
    eq(names(screen.party),rented,"the rented ones are there again")
    eq(names(screen.others),beaten,"and those who were beaten last")
    S.came=true
  end
  return {0,2}
end
run.pick=function() return 0 end
run.resume()
check(S.came,"one can still trade")
eq(#F.fights,7,"seven in all")
met={}
for _,fight in ipairs(F.fights) do
  check(not met[fight.trainer.id],"nobody comes again after the rest")
  met[fight.trainer.id]=true
end
eq(Save.stat(run.p,11),7,"with the whole streak")
eq(Save.points(run.p),5,"and the prize")
free(run)

-- ------- a rest that is not taken after all, and a kept one that is broken
S.trade=false
run=S.run(cart,F.player(cart))
run.pick=function(_,_,list) return list[3]=="REST" and #F.fights==1 and 2 or 0 end
run:desk()
local text=run.disk.text
for _,spoil in ipairs({
  function(c) c.trainers[3]=9999 end,function(c) c.mine.sets[1]=951 end,function(c) c.mine=nil end,
  function(c) c.battle=7 end,function(c) c.theirs.pids[2]="x" end,function(c) c.type=2 end,function(c) c.level=1.5 end,
}) do
  local p=assert(Encoder.decode(text))
  check(Factory.waiting(cart,p),"what was kept can be used")
  spoil(Save.of(p).challenge)
  check(not Factory.waiting(cart,p),"but not if it is broken")
end

-- ------- a loss
run=S.run(cart,F.player(cart))
run:desk()
F.wins=function() return #F.fights<10 end
run.heard,run.messages={},{}
run:desk()
F.wins=true
eq(#F.fights,10,"it ends with the first loss")
eq(Save.stat(run.p,11),9,"the streak ended at 9")
eq(Save.stat(run.p,10),9,"which is the record")
check(not Save.going(run.p,"factory",0),"no streak goes on")
eq(Save.points(run.p),5,"no prize for a loss")
free(run)
run:desk()
eq(Save.stat(run.p,11),7,"a new streak")
eq(Save.stat(run.p,10),9,"below the record")

-- ------- switched off in the middle
local first=#F.fights
F.wins=function() if #F.fights-first==3 then error("switched off",0) end return true end
check(not pcall(run.desk,run),"the power goes in the third battle")
run.game.pc,run.game.frontier=nil,nil
F.wins=true
local fought=#F.fights
run.messages={}
run.resume()
eq(#F.fights,fought,"the challenge is over")
check(next(run.messages)~=nil,"the guide has noticed")
eq(Save.stat(run.p,11),0,"and the streak with it")
eq(Save.stat(run.p,10),9,"not the record")
check(not Save.going(run.p,"factory",0),"nothing goes on")
free(run)

-- ------- retiring
run=S.run(cart,F.player(cart))
run.pick=function(_,_,list) return list[4]=="RETIRE" and 3 or 0 end
run:desk()
eq(#F.fights,1,"retiring after a battle")
eq(Save.stat(run.p,11),1,"counts what was won")
check(not Save.going(run.p,"factory",0),"and ends the streak")
free(run)

-- ------- the four other streaks
for i,how in ipairs({{"SINGLE","OPEN",14,100,false},{"DOUBLE","LEVEL 50",18,50,true},{"DOUBLE","OPEN",22,100,true}}) do
  run=S.run(cart,F.player(cart),how[1],how[2])
  local label=how[1].." "..how[2]
  for set=1,3 do run:desk() end
  eq(#F.fights,21,label.." has seven battles a set")
  eq(Save.stat(run.p,how[3]+1),21,label.." has a streak of its own")
  eq(Save.stat(run.p,11),0,"apart from the first")
  for n,fight in ipairs(F.fights) do
    eq(fight.double and true or false,how[5],label.." has the right size")
    for _,mon in ipairs(fight.party) do eq(mon.level,how[4],label.." has the right level") end
    if how[5] then check(fight.trainer.id<300,"there is no Factory Head in double battles")
    elseif n==21 then eq(fight.trainer.id,309,"Thorton comes in Open Level too") end
  end
  eq(Save.points(run.p),how[5] and 15 or 30,label.." is worth its points")
  eq(run:var(PRINT),how[5] and 0 or 2,label.." and the print")
end

-- ------- the row with RECORD goes away once it was used
run=S.run(cart,F.player(cart))
run.pick=function(_,_,list) return list[2]=="RECORD" and #F.fights==1 and 1 or 0 end
run:desk()
local rows
for i,text in ipairs(run.menus) do if text=="CONTINUE|RECORD|REST|RETIRE" and not rows then rows=i end end
local after
for i=rows+1,#run.menus do if run.menus[i]=="CONTINUE|REST|RETIRE" then after=i break end end
check(after,"the row is gone after that")
eq(#F.fights,7,"and all seven are fought")

-- ------- everyone else in the hall, and the rows of the desk without a challenge
run=S.run(cart,F.player(cart))
for _,at in ipairs({{16,6,"up"},{15,11,"down"},{14,12,"right"},{25,10,"up"},{25,8,"down"},{2,12,"left"},{2,11,"left"},{18,10,"up"},{22,12,"up"}}) do
  run.messages={}
  run:go(275,unpack(at))
  check(next(run.messages) or run.game.pc,"an answer at "..at[1].." "..at[2])
end
for _,word in ipairs({"INFO","CANCEL"}) do
  run.messages={}
  local first=true
  run.choose=function(_,list)
    if not first then return #list.items end
    first=false
    for i,item in ipairs(list.items) do if item.text==word then return i end end
  end
  run:desk()
  check(run.messages[word=="INFO" and "107/2" or "107/6"],word.." at the desk")
  free(run)
end
run.choose=function(_,list) return #list.items end
run:go(275,23,7,"up")
check(run.messages["107/3"] and run.messages["107/6"],"the desk for two systems can be left")

-- ------- whom the tables let come, for every round
local function dice(seed) return function() seed=(seed*1103515245+12345)%2147483648 return math.floor(seed/65536) end end
for level=0,1 do
  for round=0,8 do
    for seed=1,6 do
      local roll=dice(seed*977+round*31+level)
      local p=F.player(cart)
      Save.setStat(p,10+4*level+1,round*7) Save.setGoing(p,"factory",level*4,true)
      Save.setStat(p,10+4*level+3,seed*6)
      local self=Factory.new({p=p,cart=cart,roll=function() return roll() end},false,0,level)
      self:begin()
      eq(self.round,round,"round "..round)
      eq(#self.trainers,14,"fourteen can come")
      eq(#self.rentals,6,"six are for rent")
      local own=row(level==0 and "factory.sets50" or "factory.rentals100",math.min(7,round))
      local above=row(level==0 and "factory.sets50" or "factory.rentals100",math.min(7,round)+1)
      local better=0
      for _,mon in ipairs(self.rentals) do
        if mon.set<own[2] or mon.set>own[3] then
          better=better+1
          check(mon.set>=above[2] and mon.set<=above[3],"a rental of round "..round)
        end
      end
      check(better<=5,"not all are better for many trades")
      if seed==1 then eq(better,0,"none for six trades") end
      local low,high,iv=sets(self.trainers[1],level==1)
      for _,mon in ipairs(self.next) do
        check(mon.set>=low and mon.set<=high,"the opponent's are of round "..round)
        eq(mon.iv,iv,"with their IVs")
        for _,own in ipairs(self.rentals) do
          check(own.species~=mon.species and own.item~=mon.item,"and none like the rentals")
        end
      end
    end
  end
end

-- ------- the type most of them have
local self=setmetatable({cart=cart,level=0,next={}},Factory)
local function of(...)
  for i,species in ipairs({...}) do
    for set=1,949 do if Trainers.set(cart,set).species==species then self.next[i]=Trainers.mon(cart,set,{iv=0,otId=1},dice(1)) break end end
  end
  return self:favorite()
end
eq(of(130,134,26),11,"two of WATER")
eq(of(134,136,135),255,"three different ones")
T.finish()
