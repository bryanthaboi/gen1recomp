-- HEARTGOLD_ROM=/path/to/your.nds luajit tests/gen4/frontier_hall_test.lua
-- Challenges of the Battle Hall from the desk to the prize, with the real
-- scripts and the board: 170 wins in a row with both battles against Argenta,
-- a rest and Continue, a loss, giving up, switching off, and two of a kind.
-- Who wins a battle is decided here; frontier_hall_battle_test fights them.
local T=require("tests.harness").suite("HeartGold Battle Hall")
local rom=os.getenv("HEARTGOLD_ROM")
if not rom or rom=="" then T.finish();return end
local file=assert(io.open(rom,"rb"))
local cart=require("src.import.gen4.Cart").open(file:read("*a"))
file:close()
local F=require("tests.gen4.support.frontier")
local H=require("tests.gen4.support.hall")
local Encoder=require("src.core.SaveData")
local Fight=require("src.core.game4.frontier.Fight")
local Hall=require("src.core.game4.frontier.Hall")
local Save=require("src.core.game4.frontier.Save")
local Binary=require("src.import.gen5.Binary")
local eq,check=T.eq,T.check
local STATE,PRINT=16709,16463
local ARGENTA={[50]=307,[170]=308}

local function free(run)
  eq(run:var(STATE),0,"nothing is left at the desk")
  check(not run.game.pc,"the Frontier's screen is gone")
  check(not run:flag(0x966),"and Continue goes where the player stands")
end

-- ------- 170 in a row, the types taking turns

math.randomseed(11)
local p=F.player(cart)
p.party[1].item=nil
local run=H.run(cart,p)
run.team={1}
local before=Encoder.encode(run.p.party)
-- The lowest rank next, so that all of them rise.
H.pick=function(board)
  local at=0
  for i=1,16 do if board.ranks[i]<board.ranks[at] then at=i end end
  return at
end
local points,expected=Binary.reader(cart:table("hall.points")),0
for round=1,17 do
  run.messages={}
  run:desk()
  local wins=round*10
  expected=expected+((wins==50 or wins==170) and 20 or points.u8(round))
  eq(Save.stat(run.p,35),wins,"the streak after round "..round)
  eq(Save.stat(run.p,34),wins,"which is the last one")
  eq(Save.species(run.p,0,157),wins,"and Typhlosion's record")
  eq(Save.points(run.p),expected,"the Battle Points after round "..round)
  eq(#F.fights,wins,"ten battles each")
  check(Save.going(run.p,"hall",0),"the streak goes on")
  check(run:at(276,7,9),"and the player is back at the desk")
  if round==1 then eq(Encoder.encode(run.p.party),before,"the party itself is as before") end
  if round==4 then check(not H.heard(run,"Argenta"),"nobody has heard of her yet") end
  if round==5 then
    check(H.heard(run,"Argenta: My Battle Hall allows Trainers"),"she says who she is")
    check(H.heard(run,"you’re an excellent Trainer!"),"and admits it")
    eq(run:var(PRINT),2,"the silver print was handed over")
    check(run.messages["108/15"],"with some words")
  end
  if round==6 then check(not run.messages["108/15"],"only once") end
  if round==17 then
    check(H.heard(run,"Argenta: Well! My goodness"),"she comes back")
    check(H.heard(run,"You must never forget"),"and has to admit it again")
    eq(run:var(PRINT),4,"the gold print was handed over")
    check(run.messages["108/14"],"with other words")
  end
  free(run)
end
local cells=Binary.reader(cart:table("hall.cells"))
local ranges=Binary.reader(cart:table("hall.ranks"))
local types=Binary.reader(cart:table("hall.types"))
local met={}
for i,fight in ipairs(F.fights) do
  local board,trainer=H.screens[i],fight.trainer
  if i%10==1 then met={} end
  check(not met[trainer.id],"nobody comes twice in a round")
  met[trainer.id]=true
  eq(#fight.party,1,"one against")
  eq(#trainer.party,1,"one")
  eq(fight.party[1].level,60,"at its own level")
  eq(fight.backdrop,22,"in the Hall")
  check(not fight.double,"in single battles")
  if ARGENTA[i] then
    eq(trainer.id,ARGENTA[i],"battle "..i.." is Argenta's")
    eq(trainer.name,"Argenta","by her name")
    eq(trainer.party[1].level,60,"with the player's level")
    eq(trainer.party[1].iv,31,"and the best of its kind")
    eq(trainer.flags,7,"and all she has learned")
    check(board.met and board.result~=19,"she took the place of another")
  else
    check(trainer.id<300,"battle "..i.." is with an ordinary trainer")
    check(trainer.party[1].level<=60,"of the player's level at most")
    check(not board.met,"nobody interrupts")
  end
end
eq(Save.stat(run.p,36),157,"the species that did it")
eq(run.p.records["59"],17,"rounds begun, for the Trainer Card")
eq(run.p.records["60"],2,"battles with a Brain")
eq(run.p.records["63"],170,"battles won here")
check((run.p.records["67"] or 0)>0,"types brought to rank 10")
eq(run.p.records["69"],expected,"points earned")

-- ------- a rest after three battles, and Continue

math.randomseed(3)
H.pick=nil
run=H.run(cart,F.player(cart))
run.team={2}
run.pick=function(_,_,list) return list[3]=="REST" and #F.fights>=3 and 2 or 0 end
run:desk()
check(run.game.title~=nil and run.game.player==nil,"after a rest the title comes back")
eq(#F.fights,3,"three battles were fought")
local kept=Encoder.decode(run.disk.text)
eq(Save.of(kept).challenge.battle,3,"three are behind it")
eq(Save.of(kept).challenge.slots[1],1,"with the second of the party")
eq(Save.stat(kept,35),3,"a streak of 3")
eq(Save.stat(kept,37),3,"and a rank of 3")
eq(Save.stat(kept,34),0,"but no record yet")
check(not Save.going(kept,"hall",0),"which nobody could go on with")
check(Hall.waiting(cart,kept),"the challenge can be taken up")
run.pick=function() return 0 end
run.messages={}
run.resume()
eq(#F.fights,10,"seven more battles")
eq(F.fights[4].party[1].species,130,"with the same Pokémon")
check(run.messages["108/11"],"Continue goes on at once")
met={}
for i=1,10 do
  check(not met[F.fights[i].trainer.id],"nobody comes again after the rest")
  met[F.fights[i].trainer.id]=true
end
eq(Save.stat(run.p,35),10,"ten in a row")
eq(Save.species(run.p,0,130),10,"on Gyarados's record")
eq(Save.species(run.p,0,157),0,"and nobody else's")
check(not Save.challenge(run.p,"hall"),"nothing waits any more")
free(run)

-- What was changed by hand is refused and a new challenge begins.
for _,spoil in ipairs({function(k) k.type=2 end,function(k) k.battle=10 end,function(k) k.slots={7} end,
    function(k) k.slots={1,1} end,function(k) k.trainers={} end,function(k) k.sets[3]=478 end,function(k) k.sets=nil end}) do
  local copy=Encoder.decode(Encoder.encode(kept))
  spoil(Save.of(copy).challenge)
  check(not Hall.waiting(cart,copy),"a spoiled challenge isn't used")
  local new=Hall.new(cart,copy,true,0,{0})
  eq(new.battle,0,"but a new one can be")
  check(new:mon(),"with somebody")
end

-- ------- a loss with a streak behind it

local first=#F.fights
F.wins=function() return #F.fights-first<4 end
run.messages={}
run:desk()
eq(#F.fights,first+4,"the fourth battle is lost")
eq(Save.stat(run.p,35),13,"the streak ended at 13")
eq(Save.stat(run.p,34),13,"which is the last one")
eq(Save.species(run.p,0,130),13,"and the record")
eq(Save.stat(run.p,37),0,"the ranks are gone")
check(not Save.going(run.p,"hall",0),"no streak goes on")
eq(Save.points(run.p),1,"no prize for a loss")
free(run)
-- The next begins at the bottom. The record of the species stays.
F.wins=true
first=#F.fights
run:desk()
eq(Save.stat(run.p,35),10,"a new streak")
eq(Save.stat(run.p,34),10,"is the last one, though it is shorter")
eq(Save.species(run.p,0,130),13,"the record stays")
check(F.fights[first+1].trainer.party[1].level<F.fights[10].trainer.party[1].level,"weak opponents again")

-- ------- giving up after two

first=#F.fights
run.pick=function(_,_,list) return list[4]=="RETIRE" and #F.fights-first>=2 and 3 or 0 end
run:desk()
eq(#F.fights,first+2,"two battles were fought")
eq(Save.stat(run.p,35),12,"the streak ended at 12")
check(not Save.going(run.p,"hall",0),"and doesn't go on")
free(run)
run.pick=function() return 0 end

-- ------- switched off in the middle, on the way to a print

p=F.player(cart)
Save.setStat(p,35,40) Save.setStat(p,34,40) Save.setGoing(p,"hall",0,true)
Save.raiseSpecies(p,0,157,40)
Save.setStat(p,36,157) Save.setStat(p,37,9+9*16)
run=H.run(cart,p)
run.team={1}
F.wins=function() if #F.fights==3 then error("switched off",0) end return true end
check(not pcall(run.desk,run),"the power goes in the third battle")
run.game.pc,run.game.frontier=nil,nil
F.wins=true
run.messages={}
run.resume()
eq(#F.fights,3,"the challenge is over")
check(run.messages["108/12"],"the guide has noticed")
eq(Save.stat(run.p,35),0,"the streak of 40 is lost")
check(not Save.going(run.p,"hall",0),"nothing goes on")
eq(Save.species(run.p,0,157),40,"not the record")
free(run)
run:desk()
eq(Save.stat(run.p,37),10,"and the ranks begin again")

-- ------- two of a kind

p=F.player(cart)
p.party[3]=Fight.copy(p.party[1])
p.party[3].pid,p.party[3].level=4321,55
run=H.run(cart,p,"DOUBLE")
run.team={3,1}
run:desk()
eq(#F.fights,10,"ten double battles")
for _,fight in ipairs(F.fights) do
  local a,b=unpack(fight.trainer.party)
  check(fight.double,"two on each side")
  eq(#fight.party,2,"both of the player's")
  check(fight.party[1].level==55 and fight.party[2].level==60,"in the order they were entered")
  check(a.species==b.species and a.item==b.item and a.pid~=b.pid and a.pid%25==b.pid%25,"against two of a kind")
end
eq(Save.stat(run.p,47),10,"a streak of its own")
eq(Save.stat(run.p,35),0,"apart from the other")
eq(Save.species(run.p,1,157),10,"and a record of its own")
-- The matron stays away from these.
Save.setStat(run.p,47,40)
F.fights={}
run:desk()
for _,fight in ipairs(F.fights) do check(fight.trainer.id<300,"no Argenta in double battles") end
eq(Save.points(run.p),1+points.u8(5),"nor her points")

-- Without two of a kind there is nothing to enter.
run=H.run(cart,F.player(cart),"DOUBLE")
run:desk()
eq(#F.fights,0,"no challenge without a pair")
check(run.messages["108/36"],"as the guide explains")
free(run)
-- Two different ones are refused.
p=F.player(cart)
p.party[3]=Fight.copy(p.party[1])
run=H.run(cart,p,"DOUBLE")
run.team={1,2}
run:desk()
eq(#F.fights,0,"nor with two different ones")

-- ------- what the desk asks first

local function streak()
  local with=F.player(cart)
  Save.setStat(with,34,40) Save.setStat(with,35,40) Save.setStat(with,36,157) Save.setGoing(with,"hall",0,true)
  Save.setStat(with,37,5)
  return with
end
local function row(run,answer)
  local choose=run.choose
  run.choose=function(_,list)
    for i,item in ipairs(list.items) do if item.text==answer then return i end end
    return choose(_,list)
  end
end
run=H.run(cart,streak())
run.team={2}
row(run,"NO")
run:desk()
check(run.messages["108/34"],"another species would end the streak")
eq(#F.fights,0,"which the player can think better of")
check(Save.going(run.p,"hall",0) and Save.stat(run.p,35)==40,"then it goes on")
row(run,"YES")
run:desk()
eq(#F.fights,10,"or not")
eq(Save.stat(run.p,35),10,"then a new one begins")
eq(Save.stat(run.p,36),130,"of that species")
run=H.run(cart,F.player(cart))
for _,mon in ipairs(run.p.party) do mon.level=29 end
run:desk()
check(run.messages["108/35"],"nobody below level 30 may enter")
eq(#F.fights,0,"nor fights")

-- ------- the desk for two systems lets nobody in alone

run=H.run(cart,F.player(cart),"MULTI")
run:go(276,7,10,"left")
eq(#F.fights,0,"nobody to fight with")
check(run.messages["108/3"],"but a welcome")
free(run)

T.finish()
