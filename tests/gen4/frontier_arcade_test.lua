-- HEARTGOLD_ROM=/path/to/your.nds luajit tests/gen4/frontier_arcade_test.lua
-- Challenges of the Battle Arcade from the desk to the prize, with the real
-- scripts and the board: 49 wins in a row with both battles against Dahlia, a
-- rest and Continue, a loss, giving up, switching off, and double battles. Who
-- wins a battle is decided here; frontier_arcade_battle_test fights them.
local T=require("tests.harness").suite("HeartGold Battle Arcade")
local rom=os.getenv("HEARTGOLD_ROM")
if not rom or rom=="" then T.finish();return end
local file=assert(io.open(rom,"rb"))
local cart=require("src.import.gen4.Cart").open(file:read("*a"))
file:close()
local F=require("tests.gen4.support.frontier")
local A=require("tests.gen4.support.arcade")
local Arcade=require("src.core.game4.frontier.Arcade")
local Binary=require("src.import.gen5.Binary")
local Encoder=require("src.core.SaveData")
local Save=require("src.core.game4.frontier.Save")
local Scripts=require("tests.gen4.support.scripts")
local World=require("src.core.game4.World")
local eq,check=T.eq,T.check
local STATE,PRINT=16714,16465
local DAHLIA={[21]=311,[49]=312}

local function free(run)
  eq(run:var(STATE),0,"nothing is left at the desk")
  check(not run.game.pc,"the Frontier's screen is gone")
  check(not run:flag(0x966),"and Continue goes where the player stands")
  check(run:at(278,14,6),"at the desk")
end

-- Everybody in the hall can be talked to.
local world=World.new(cart)
world:setPlayer(F.player(cart))
local read=0
for _,one in ipairs(Scripts.of(world,cart,278)) do
  local ops,unknown=Scripts.read(cart,278,one.id)
  check(not next(unknown or {}),"nothing unknown in "..one.what)
  if ops then read=read+1 end
end
check(read>=12,"scripts of the hall ("..read..")")

-- ------- 49 in a row

math.randomseed(21)
local run=A.run(cart,F.player(cart))
run.team={2,4,1}
local before=Encoder.encode(run.p.party)
local points,expected=Binary.reader(cart:table("arcade.points")),0
local last
-- No battle is skipped here and no points come from the board, so that all of
-- them can be counted.
A.want=function(board)
  for i,id in pairs(board.panels or {}) do if id==28 or id==29 or id==31 then board.panels[i]=30 end end
end
for round=1,7 do
  run.messages,run.heard={},{}
  run:desk()
  local wins=round*7
  local bp=(wins==21 or wins==49) and 20 or points.u8(round)
  expected=expected+bp
  eq(Save.stat(run.p,95),wins,"the streak after round "..round)
  eq(Save.stat(run.p,94),wins,"which is the best one")
  eq(Save.points(run.p),expected,"the Battle Points after round "..round)
  check(A.heard(run,"Ethan received "..bp.." BP!"),"as is said")
  eq(#F.fights,wins,"seven battles each")
  check(Save.going(run.p,"arcade",0),"the streak goes on")
  check(not Save.challenge(run.p,"arcade"),"nothing waits any more")
  eq(run:var(PRINT),round<3 and 0 or round<7 and 2 or 4,"the print after round "..round)
  if round==1 then eq(Encoder.encode(run.p.party),before,"the party itself is as before") end
  if round==3 then
    check(A.heard(run,"our Frontier Brain is demanding a match"),"she is announced")
    check(A.heard(run,"Dahlia: How fabulous of you!"),"and admits it")
    check(run.messages["110/37"],"with the silver print")
  elseif round==7 then
    check(A.heard(run,"Dahlia: Truly, it was so very fabulous"),"she admits it again")
    check(run.messages["110/36"],"with the gold print")
  else check(not A.heard(run,"Dahlia"),"nobody speaks of her in round "..round) end
  free(run)
end
local speeds={3,3,3,3,4,4,4}
eq(#A.boards,49,"a board before each battle")
for i,fight in ipairs(F.fights) do
  local trainer,board=fight.trainer,A.boards[i]
  if i%7==1 then
    last={}
    eq(board.before.speed,speeds[(i+6)/7],"the board starts a round at its speed, "..i)
    eq(table.concat(board.before.items,","),"0,0,0","and nobody holds a thing")
  end
  check(not last[trainer.id],"nobody comes twice in a round")
  last[trainer.id]=true
  eq(board.before.streak,i-1,"the board knows the streak")
  eq(#fight.party,3,"three against")
  eq(#trainer.party,3,"three")
  eq(fight.backdrop,20,"in the Arcade")
  check(not fight.double,"in single battles")
  local round=math.floor((i-1)/7)
  if DAHLIA[i] then
    eq(trainer.id,DAHLIA[i],"battle "..i.." is Dahlia's")
    eq(trainer.name,"Dahlia","by her name")
    eq(trainer.flags,7,"with all she has learned")
  else
    local ranges=Binary.reader(cart:table("arcade.trainers"))
    local at=round*8+(i%7==0 and 4 or 0)
    check(trainer.id>=ranges.u16(at) and trainer.id<ranges.u16(at+2),"battle "..i.." is with one for this round")
    eq(trainer.flags,round<2 and 0 or round<4 and 1 or 7,"who thinks as is usual there")
  end
  local species={}
  for _,mon in ipairs(trainer.party) do
    eq(mon.level,board.event==8 and 53 or 50,"at level 50 but for one event")
    check(not species[mon.species],"no species twice")
    species[mon.species]=true
    check(not mon.item or board.event==6 or board.event==7,"what they hold comes from the board")
  end
  if board.event~=27 then
    eq(fight.party[1].species,130,"the player's three")
    eq(fight.party[1].level,board.event==17 and 53 or 50,"are at level 50 as well")
  end
end
eq(run.p.records["59"],7,"rounds begun, for the Trainer Card")
eq(run.p.records["60"],2,"battles with a Brain")
eq(run.p.records["64"],49,"battles won here")
eq(run.p.records["69"],expected,"points earned")

-- The streak goes on with the next round, at full speed.
run:desk()
eq(Save.stat(run.p,95),56,"round 8")
eq(A.boards[50].before.speed,5,"the board is as fast as it starts")
eq(Save.points(run.p),expected+points.u8(8),"and the prize as high as it gets")

-- ------- a rest after three battles, and Continue

math.randomseed(3)
A.want=function() return ({15,24,26})[#F.fights+1] or 30 end
run=A.run(cart,F.player(cart))
run.team={3,2,1}
run.pick=function(_,_,list) return list[3]=="REST" and #F.fights>=3 and 2 or 0 end
run:desk()
check(run.game.title~=nil and run.game.player==nil,"after a rest the title comes back")
eq(#F.fights,3,"three battles were fought")
local held=F.fights[3].party[1].item
check((held or 0)>0,"with what the board gave")
local kept=Encoder.decode(run.disk.text)
local saved=Save.of(kept).challenge
eq(saved.battle,3,"three are behind it")
eq(table.concat(saved.slots,","),"2,1,0","with the same three")
eq(table.concat(saved.items,","),table.concat({held,held,held},","),"and what they hold")
eq(saved.speed,4,"the board has got faster")
eq(saved.random,1,"and will jump about")
eq(Save.stat(kept,95),3,"a streak of 3")
eq(Save.stat(kept,94),0,"but no record yet")
check(not Save.going(kept,"arcade",0),"which nobody could go on with")
check(Arcade.waiting(cart,kept),"the challenge can be taken up")
run.pick=function() return 0 end
run.messages={}
run.resume()
eq(#F.fights,7,"four more battles")
eq(F.fights[4].party[1].species,65,"with the same Pokémon")
eq(F.fights[4].party[1].item,held,"which still hold it")
eq(A.boards[4].before.speed,4,"a board as fast")
check(A.boards[4].before.random,"that jumps about")
check(not A.boards[5].before.random,"only once")
local met={}
for i=1,7 do
  check(not met[F.fights[i].trainer.id],"nobody comes again after the rest")
  met[F.fights[i].trainer.id]=true
end
check(run.messages["110/33"],"Continue goes on at once")
eq(Save.stat(run.p,95),7,"seven in a row")
free(run)

-- What was changed by hand is refused and a new challenge begins.
for _,spoil in ipairs({function(k) k.type=2 end,function(k) k.battle=7 end,function(k) k.slots={7,1,2} end,
    function(k) k.slots={1,1,2} end,function(k) k.trainers={} end,function(k) k.trainers[3]=900 end,
    function(k) k.sets=nil end,function(k) k.sets[1]=-1 end,function(k) k.items[2]=600 end,function(k) k.speed=8 end,
    function(k) k.random="x" end}) do
  local copy=Encoder.decode(Encoder.encode(kept))
  spoil(Save.of(copy).challenge)
  check(not Arcade.waiting(cart,copy),"a spoiled challenge isn't used")
  local new=Arcade.new({cart=cart,p=copy},true,0,{0,1,2})
  eq(new.battle,0,"but a new one can be")
end
-- Two rests in a row: the second is taken before anybody new was met.
run=A.run(cart,F.player(cart))
run.disk.text=Encoder.encode(kept)
run.pick=function(_,_,list) return list[2]=="REST" and 1 or list[3]=="REST" and 2 or 0 end
run.resume()
check(run.game.title~=nil,"a rest at once")
eq(#F.fights,0,"without a battle")
eq(Encoder.encode(Save.of(Encoder.decode(run.disk.text)).challenge),Encoder.encode(saved),"leaves everything as it was")

-- ------- a loss with a streak behind it

A.want=function() return 30 end
local p=F.player(cart)
Save.setStat(p,94,40) Save.setStat(p,95,14) Save.setGoing(p,"arcade",0,true)
run=A.run(cart,p)
F.wins=function() return #F.fights<4 end
run:desk()
eq(#F.fights,4,"the fourth battle is lost")
eq(Save.stat(run.p,95),17,"the streak ended at 17")
eq(Save.stat(run.p,94),40,"below the record")
check(not Save.going(run.p,"arcade",0),"it doesn't go on")
eq(Save.points(run.p),0,"no prize for a loss")
check(run.messages["110/6"],"the guide hopes for another time")
free(run)
F.wins=true
run:desk()
eq(Save.stat(run.p,95),7,"a new streak begins at none")
eq(A.boards[5].before.speed,3,"and slowly")

-- ------- giving up after two

local first=#F.fights
run.pick=function(_,_,list) return list[4]=="RETIRE" and #F.fights-first>=2 and 3 or 0 end
run:desk()
eq(#F.fights,first+2,"two battles were fought")
eq(Save.stat(run.p,95),9,"the streak ended at 9")
check(not Save.going(run.p,"arcade",0),"and doesn't go on")
free(run)
run.pick=function() return 0 end

-- ------- a battle video can't be kept, but the challenge goes on

run=A.run(cart,F.player(cart))
run.pick=function(_,_,list) return list[2]=="RECORD" and #F.fights==1 and 1 or 0 end
run:desk()
eq(run.menus[1],"CONTINUE|RECORD|REST|RETIRE","it is offered")
check(A.heard(run,"The Battle Video couldn’t be saved"),"and fails")
eq(run.menus[3],"CONTINUE|REST|RETIRE","then the same question comes again")
eq(#F.fights,7,"all seven battles are fought")

-- ------- switched off in the middle, on the way to a print

p=F.player(cart)
Save.setStat(p,94,14) Save.setStat(p,95,14) Save.setGoing(p,"arcade",0,true)
run=A.run(cart,p)
F.wins=function() if #F.fights==3 then error("switched off",0) end return true end
check(not pcall(run.desk,run),"the power goes in the third battle")
run.game.pc,run.game.frontier=nil,nil
F.wins=true
run.messages={}
run.resume()
eq(#F.fights,3,"the challenge is over")
check(run.messages["110/34"],"the guide has noticed")
eq(Save.stat(run.p,95),0,"the streak of 14 is lost")
eq(Save.stat(run.p,94),14,"not the record")
check(not Save.going(run.p,"arcade",0),"nothing goes on")
free(run)

-- ------- double battles have a streak of their own, and no Dahlia

p=F.player(cart)
Save.setStat(p,96,14) Save.setStat(p,97,14) Save.setGoing(p,"arcade",1,true)
run=A.run(cart,p,"DOUBLE")
run:desk()
eq(#F.fights,7,"seven of them")
for _,fight in ipairs(F.fights) do
  check(fight.double,"two on each side")
  eq(#fight.party,3,"and one behind")
  check(fight.trainer.id<300,"no Dahlia")
end
eq(Save.stat(run.p,97),21,"the streak of 21")
eq(Save.stat(run.p,95),0,"apart from the other")
eq(Save.points(run.p),points.u8(3),"without her points")
eq(run:var(PRINT),0,"or her print")

-- ------- what the desk asks first

run=A.run(cart,F.player(cart))
run.p.party={run.p.party[1],run.p.party[2],run.p.party[5]}
run:desk()
eq(#F.fights,0,"two are not enough")
check(run.messages["110/8"],"as the guide explains")
free(run)
-- The desk for two systems lets nobody in alone.
run=A.run(cart,F.player(cart),"MULTI")
run:go(278,15,6,"up")
eq(#F.fights,0,"nobody to fight with")
check(run.messages["110/3"] or run.messages["110/1"],"but a welcome")

T.finish()
