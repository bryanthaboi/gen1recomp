-- HEARTGOLD_ROM=/path/to/your.nds luajit tests/gen4/frontier_arcade_battle_test.lua
-- Challenges of the Battle Arcade whose battles are fought to the end, and
-- every event of the board as it is found in the battle that follows.
local T=require("tests.harness").suite("HeartGold Battle Arcade battles")
local rom=os.getenv("HEARTGOLD_ROM")
if not rom or rom=="" then T.finish();return end
local file=assert(io.open(rom,"rb"))
local cart=require("src.import.gen4.Cart").open(file:read("*a"))
file:close()
local F=require("tests.gen4.support.frontier")
local A=require("tests.gen4.support.arcade")
local Encoder=require("src.core.SaveData")
local Save=require("src.core.game4.frontier.Save")
local Trainers=require("src.core.game4.frontier.Trainers")
local eq,check=T.eq,T.check

local finished,begun={},{}
F.began=function(b)
  local one={battle=b,weather=b.weather,room=b.field.trickRoom,own={},foes={}}
  for i,record in ipairs(b.player.party) do
    one.own[i]={species=record.species,level=record.level,hp=record.hp,maxHp=record.maxHp,status=record.status,sleep=record.sleep,item=record.item or 0}
  end
  for i,mon in ipairs(b.trainer.party) do
    one.foes[i]={species=mon.species,level=mon.level,hp=mon.hp,maxHp=mon.maxHp,status=mon.status,sleep=mon.sleep,item=mon.item or 0}
  end
  begun[#begun+1]=one
  local finish=b._finish
  b._finish=function(self,result,text,...)
    finished[#finished+1]={result=result,text=tostring(text),battle=self}
    return finish(self,result,text,...)
  end
end

local results={won=0,lost=0}
local function challenge(seed,kind,setup)
  math.randomseed(seed)
  finished,begun={},{}
  local p=F.player(cart)
  if setup then setup(p) end
  local type=kind=="DOUBLE" and 1 or 0
  local money,streak=p.money,Save.stat(p,95+type*2)
  local run=A.run(cart,p,kind)
  run.team=({{1,2,3},{4,2,1},{3,4,2}})[seed%3+1]
  local before=Encoder.encode(p.party)
  run:desk()
  local label=kind.." "..seed
  eq(#finished,#F.fights,label.." ends every battle")
  local wins,skipped=0,0
  for _,board in ipairs(A.boards) do if board.event==29 then skipped=skipped+1 end end
  for i,one in ipairs(finished) do
    results[one.result]=(results[one.result] or 0)+1
    if one.result=="won" then wins=wins+1 end
    local b,trainer=one.battle,F.fights[i].trainer
    check(one.result=="won" or i==#finished,label.." goes on only after a win")
    eq(b.double and true or false,type==1,label.." has the right size")
    eq(b.terrain,20,label.." in the Arcade")
    local lines=Trainers.says(cart,trainer.frontier,one.result=="won" and 2 or 1)
    check(#one.text>0 and lines:find(one.text,1,true),label.." ends with their words")
  end
  local lost=#finished>0 and finished[#finished].result~="won"
  wins=wins+skipped
  eq(#A.boards,wins+(lost and 1 or 0),label.." has a board for each")
  check(wins==7 or lost,label.." has seven battles or a loss")
  eq(Save.stat(run.p,95+type*2),streak+wins,label.." counts "..wins)
  eq(Save.going(run.p,"arcade",type),not lost,label.." goes on only without a loss")
  eq(Encoder.encode(run.p.party),before,label.." leaves the party as it was")
  eq(run.p.money,money,label.." leaves the money")
  return run,wins
end

-- ------- whatever the board brings

F.wins="fight"
local seen={}
for seed=1,10 do
  for _,kind in ipairs({"SINGLE","DOUBLE"}) do
    challenge(seed,kind,function(p) Save.setStat(p,95,seed%4*7) Save.setStat(p,97,seed%4*7)
      Save.setGoing(p,"arcade",0,seed%4>0) Save.setGoing(p,"arcade",1,seed%4>0) end)
    for _,board in ipairs(A.boards) do seen[board.event]=true end
  end
end
check(results.won>30 and results.lost>1,("both ends were seen (%d, %d)"):format(results.won,results.lost))
local kinds=0
for _ in pairs(seen) do kinds=kinds+1 end
check(kinds>15,"with many events ("..kinds..")")

-- ------- each event in the first battle. The second has no event, so that
-- what lasts can be told from what doesn't.

local weathers={[18]="sun",[19]="rain",[20]="sand",[21]="hail",[22]="fog"}
local ills={"poison","paralyze","burn","sleep","freeze"}
local species={157,130,65}
for id=0,31 do
  A.want=function(board) return board==A.boards[1] and id or 30 end
  F.wins=function() return #F.fights<2 end
  math.randomseed(id+100)
  local p=F.player(cart)
  local run=A.run(cart,p)
  -- The battles are begun for real and then decided.
  local launch=F.launch
  begun={}
  local decided={}
  F.wins="fight"
  local began=F.began
  F.began=function(b)
    began(b)
    local fighter=b
    decided[#decided+1]=fighter
    local update=b.update
    b.update=function(self,...)
      if self.phase=="choose" and not self.settled then
        self.settled=true
        self:_finish(#decided<2 and "won" or "lost","")
        return
      end
      return update(self,...)
    end
  end
  local turn=F.turn
  F.turn=function(b) return b:update(2) end
  run:desk()
  F.turn,F.began,F.launch=turn,began,launch
  local label="event "..id
  if id==29 then
    eq(#A.boards,3,"the first opponent was skipped")
    eq(#begun,2,"and only the next two came")
    eq(Save.stat(run.p,95),2,"which counts as a win")
    eq(Save.points(run.p),0,"without points")
  else
    eq(#begun,2,label..": two battles were begun")
    local one,two=begun[1],begun[2]
    eq(one.weather,weathers[id],label..": the weather")
    eq(one.room,id==23 and 5 or nil,label..": Trick Room")
    eq(two.weather,nil,label..": the weather is over") eq(two.room,nil,label..": as is Trick Room")
    local own,foes=one.own,one.foes
    if id==27 then own,foes=foes,own end
    for i=1,3 do eq(own[i].species,species[i],label..": who fights for whom, "..i) end
    for side=0,1 do
      local team=side==0 and foes or own
      local what=id<18 and math.floor(id/9)==side and id%9 or -1
      local hit=0
      for _,mon in ipairs(team) do
        eq(mon.level,what==8 and 53 or 50,label..": level")
        local full=mon.maxHp
        local left=mon.hp or full
        eq(left,what==0 and full-(math.floor(full*1.2)-full) or full,label..": HP")
        check((mon.item>0)==(what==6 or what==7),label..": item")
        if mon.status then
          hit=hit+1
          eq(mon.status,ills[what],label..": condition")
          check((mon.sleep~=nil)==(what==4),label..": only sleep has an end")
        end
      end
      if what>=1 and what<=3 then check(hit>0,label..": conditions") elseif what>=4 and what<=5 then eq(hit,1,label..": one of them") else eq(hit,0,label..": well") end
    end
    for i,mon in ipairs(two.own) do
      eq(mon.species,species[i],label..": the same three again")
      check(not mon.status and (mon.hp or mon.maxHp)==mon.maxHp and mon.level==50,label..": all is well again")
      eq(mon.item,(id==15 or id==16) and own[i].item or 0,label..": items stay")
    end
    for _,mon in ipairs(two.foes) do check(mon.item==0 and not mon.status and mon.level==50,label..": nothing for the next") end
    eq(Save.points(run.p),id==28 and 1 or id==31 and 3 or 0,label..": points")
  end
end

-- ------- Dahlia in earnest, for both prints. The six before her are decided.

-- Now and then the board is of help.
local help
A.want=function(board) return board==A.boards[7] and help or 30 end
local met,beaten=0,0
for seed=1,16 do
  local before=seed%2==1 and 14 or 42
  help=({30,30,3,3,27,27,5,5})[(seed-1)%8+1]
  math.randomseed(seed)
  finished,begun={},{}
  local p=F.player(cart)
  Save.setStat(p,94,before) Save.setStat(p,95,before) Save.setGoing(p,"arcade",0,true)
  local print=before==14 and 0 or 2 -- the silver one comes first
  p.vars["16465"]=print
  local run=A.run(cart,p)
  run.team=({{1,2,3},{4,2,1},{3,4,2}})[seed%3+1]
  F.wins=true
  local press=A.press
  A.press=function(board) F.wins=#F.fights==6 and "fight" or true return board.time>0 end
  run:desk()
  A.press=press
  eq(#F.fights,7,"the seventh battle")
  eq(#finished,1,"is fought")
  local one,trainer=finished[1],F.fights[7].trainer
  met=met+1
  eq(trainer.frontier,before==14 and 311 or 312,"against Dahlia")
  check(Trainers.says(cart,trainer.frontier,one.result=="won" and 2 or 1):find(one.text,1,true),"who has the last word")
  if one.result=="won" then
    beaten=beaten+1
    eq(run:var(16465),before==14 and 2 or 4,"and gave her print")
    eq(Save.points(run.p),20,"with 20 points")
  else
    eq(run:var(16465),print,"and kept her print")
    eq(Save.stat(run.p,94),before+6,"the streak ends before her")
    eq(Save.points(run.p),0,"without points")
  end
end
check(beaten>1 and beaten<met,("she was met %d times and beaten %d times"):format(met,beaten))
T.finish()
