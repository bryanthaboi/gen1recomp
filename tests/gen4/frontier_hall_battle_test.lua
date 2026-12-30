-- HEARTGOLD_ROM=/path/to/your.nds luajit tests/gen4/frontier_hall_battle_test.lua
-- Challenges of the Battle Hall whose battles are fought to the end.
local T=require("tests.harness").suite("HeartGold Battle Hall battles")
local rom=os.getenv("HEARTGOLD_ROM")
if not rom or rom=="" then T.finish();return end
local file=assert(io.open(rom,"rb"))
local cart=require("src.import.gen4.Cart").open(file:read("*a"))
file:close()
local F=require("tests.gen4.support.frontier")
local H=require("tests.gen4.support.hall")
local Encoder=require("src.core.SaveData")
local Fight=require("src.core.game4.frontier.Fight")
local Save=require("src.core.game4.frontier.Save")
local Trainers=require("src.core.game4.frontier.Trainers")
local eq,check=T.eq,T.check

F.wins="fight"
local finished={}
F.began=function(b)
  local finish=b._finish
  b._finish=function(self,result,text,...)
    finished[#finished+1]={result=result,text=tostring(text),battle=self}
    return finish(self,result,text,...)
  end
end
local results={won=0,lost=0}
local function challenge(seed,kind,setup)
  math.randomseed(seed)
  finished={}
  local p=F.player(cart)
  if kind=="DOUBLE" then
    p.party[3]=Fight.copy(p.party[1])
    p.party[3].pid=99
  end
  if setup then setup(p) end
  local money,streak=p.money,Save.stat(p,kind=="DOUBLE" and 47 or 35)
  local run=H.run(cart,p,kind)
  run.team=kind=="DOUBLE" and {1,3} or {(seed-1)%3+1}
  local before=Encoder.encode(p.party)
  run:desk()
  local label=kind.." "..seed
  eq(#finished,#F.fights,label.." ends every battle")
  local wins=0
  for i,one in ipairs(finished) do
    results[one.result]=(results[one.result] or 0)+1
    if one.result=="won" then wins=wins+1 end
    local b,trainer=one.battle,F.fights[i].trainer
    check(one.result=="won" or i==#finished,label.." goes on only after a win")
    eq(b.double and true or false,kind=="DOUBLE",label.." has the right size")
    eq(b.terrain,22,label.." in the Hall")
    local lines=Trainers.says(cart,trainer.frontier,one.result=="won" and 2 or 1)
    check(#one.text>0 and lines:find(one.text,1,true),label.." ends with their words")
  end
  check(wins==10 or finished[#finished].result~="won",label.." has ten battles or a loss")
  eq(Save.stat(run.p,kind=="DOUBLE" and 47 or 35),streak+wins,label.." counts "..wins)
  eq(Save.going(run.p,"hall",kind=="DOUBLE" and 1 or 0),wins==10,label.." goes on only without a loss")
  eq(Encoder.encode(run.p.party),before,label.." leaves the party as it was")
  eq(run.p.money,money,label.." leaves the money")
  return run,wins
end
for seed=1,6 do
  challenge(seed,"SINGLE")
  challenge(seed,"DOUBLE")
end
check(results.won>30 and results.lost>1,("both ends were seen (%d, %d)"):format(results.won,results.lost))

-- Argenta in earnest, for both prints. The nine before her are decided.
local met,beaten=0,0
H.pick=function(board)
  F.wins=board.brain and "fight" or true
  return H.open(board)
end
for seed=1,16 do
  local before=seed%2==1 and 40 or 160
  math.randomseed(seed)
  finished={}
  local p=F.player(cart)
  Save.setStat(p,34,before) Save.setStat(p,35,before) Save.setStat(p,36,p.party[seed%3+1].species)
  Save.setGoing(p,"hall",0,true)
  local print=before==40 and 0 or 2 -- the silver one comes first
  p.vars["16463"]=print
  local run=H.run(cart,p)
  run.team={seed%3+1}
  run:desk()
  eq(#F.fights,10,"the tenth battle")
  eq(#finished,1,"is fought")
  local one,trainer=finished[1],F.fights[10].trainer
  met=met+1
  eq(trainer.frontier,before==40 and 307 or 308,"against Argenta")
  check(Trainers.says(cart,trainer.frontier,one.result=="won" and 2 or 1):find(one.text,1,true),"who has the last word")
  if one.result=="won" then
    beaten=beaten+1
    eq(run:var(16463),before==40 and 2 or 4,"and gave her print")
    eq(Save.points(run.p),20,"with 20 points")
  else
    eq(run:var(16463),print,"and kept her print")
    eq(Save.stat(run.p,34),before+9,"the streak ends before her")
    eq(Save.points(run.p),0,"without points")
  end
end
check(beaten>1 and beaten<met,("she was met %d times and beaten %d times"):format(met,beaten))
T.finish()
