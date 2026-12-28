-- HEARTGOLD_ROM=/path/to/your.nds luajit tests/gen4/frontier_factory_battle_test.lua
-- Battles of the Battle Factory, fought to the end with rented Pokémon:
-- whole challenges, Thorton with both teams, and giving up.
local T=require("tests.harness").suite("HeartGold Battle Factory battles")
local rom=os.getenv("HEARTGOLD_ROM")
if not rom or rom=="" then T.finish();return end
local file=assert(io.open(rom,"rb"))
local cart=require("src.import.gen4.Cart").open(file:read("*a"))
file:close()
local F=require("tests.gen4.support.frontier")
local S=require("tests.gen4.support.factory")
local Encoder=require("src.core.SaveData")
local Save=require("src.core.game4.frontier.Save")
local Trainers=require("src.core.game4.frontier.Trainers")
local eq,check=T.eq,T.check

F.wins="fight"
local finished={}
F.began=function(b)
  b.said={}
  local display,finish=b._display,b._finish
  b._display=function(self,text,...) self.said[#self.said+1]=tostring(text) return display(self,text,...) end
  b._finish=function(self,result,text,...)
    self.said[#self.said+1]=tostring(text)
    finished[#finished+1]={result=result,text=text,battle=self}
    return finish(self,result,text,...)
  end
end
local function said(b,words)
  for _,text in ipairs(b.said) do if text:gsub("%s+"," "):find(words,1,true) then return true end end
  return false
end
S.trade=function() return {math.random(0,2),math.random(0,2)} end
S.rent=function()
  local list={0,1,2,3,4,5}
  for i=6,2,-1 do local k=math.random(i) list[i],list[k]=list[k],list[i] end
  return {list[1],list[2],list[3]}
end

local results={}
for seed=1,4 do
  for n,how in ipairs({{"SINGLE","LEVEL 50",10},{"SINGLE","OPEN",14},{"DOUBLE","LEVEL 50",18},{"DOUBLE","OPEN",22}}) do
    math.randomseed(seed)
    finished={}
    local p=F.player(cart)
    local run=S.run(cart,p,how[1],how[2])
    local money,before=p.money,Encoder.encode(p.party)
    run:desk()
    local label=how[1].." "..how[2].." "..seed
    eq(#finished,#F.fights,label.." ends every battle")
    local wins=0
    for i,one in ipairs(finished) do
      results[one.result]=(results[one.result] or 0)+1
      if one.result=="won" then wins=wins+1 end
      local b=one.battle
      check(one.result=="won" or i==#finished,label.." goes on only after a win")
      check(not said(b,"EXP. Points") and not said(b,"grew to"),label.." earns no EXP")
      check(not said(b,"for winning") and not said(b,"blacked out"),label.." isn't about money")
      eq(b.double and true or false,how[1]=="DOUBLE",label.." has the right size")
      eq(b.terrain,19,label.." in the Factory's room")
      eq(b.player.party[1].level,n%2==1 and 50 or 100,label.." at the right level")
      local lines=Trainers.says(cart,F.fights[i].trainer.frontier,one.result=="won" and 2 or 1)
      check(#one.text>0 and lines:find(one.text,1,true),label.." ends with their words")
    end
    eq(Save.stat(run.p,how[3]+1),wins,label.." counts "..wins)
    eq(Save.points(run.p),wins==7 and 5 or 0,label.." has its points")
    eq(Encoder.encode(run.p.party),before,label.." leaves the party as it was")
    eq(run.p.money,money,label.." leaves the money")
  end
end
print("won "..(results.won or 0)..", lost "..(results.lost or 0))
check((results.won or 0)>5 and (results.lost or 0)>1,"both ends were seen")

-- The move that should do the most. What comes first would never beat him.
local Estimate=require("src.core.game4.battle.Estimate")
local first=F.turn
local function best(b)
  if b.phase=="choose" and b.menu=="moves" and not b.panel then
    local foe,mine=b.foe,b.ally
    local top,at=-1,1
    for i,move in ipairs(b.moves) do
      local power=(move.power or 0)*(move.type==mine.primary and 1.5 or 1)*Estimate.typed(move.type,foe.primary,foe.secondary)
      if (move.pp or 1)>0 and power>top then top,at=power,i end
    end
    b.cursor,b.emptyPP,b.blockedNotice=at,nil,nil
    return b:_select()
  end
  return first(b)
end

-- ------- Thorton, fought for real until he is beaten and until he wins
for _,at in ipairs({{14,309,2,1},{42,310,4,3}}) do
  local ends={}
  for seed=1,30 do
    if ends.won and ends.lost then break end
    math.randomseed(seed)
    finished={}
    local p=F.player(cart)
    p.vars["16462"]=at[4]-1
    Save.setStat(p,11,at[1]) Save.setStat(p,10,at[1]) Save.setGoing(p,"factory",0,true)
    local run=S.run(cart,p)
    -- Only the seventh is fought here.
    F.wins=function() return true end
    local launch=require("src.core.game4.frontier.Fight").launch
    require("src.core.game4.frontier.Fight").launch=function(app,how,done)
      F.wins=how.trainer.id>=309 and "fight" or true
      return launch(app,how,done)
    end
    F.turn=best
    run:desk()
    F.turn,F.wins=first,"fight"
    local fight=F.fights[7]
    eq(fight.trainer.frontier,at[2],"battle "..(at[1]+7).." is with Thorton")
    eq(#finished,1,"which is fought")
    local result=finished[1].result
    ends[result]=true
    local won=result=="won"
    eq(run:var(16462),won and at[3] or at[4]-1,"the print is for those who win")
    eq(Save.points(run.p),won and 20 or 0,"and so are the points")
    eq(Save.stat(run.p,10),at[1]+(won and 7 or 6),"the record")
  end
  check(ends.won,"he can be beaten")
  check(ends.lost,"and he can win")
end

-- ------- giving up
math.randomseed(5)
finished={}
F.wins="fight"
local run=S.run(cart,F.player(cart))
run.p.inventory["23"]=5
local asked
local turn=F.turn
F.turn=function(b)
  if b.phase~="choose" or b.menu~="command" and b.menu~="field" and b.menu~="options" then return turn(b) end
  if b.menu=="field" then return b:_select() end
  if not asked then
    asked="bag"
    b.cursor=2
    b:_select()
    check(not b.panel,"no Bag opens")
  elseif asked=="bag" then asked="run" b.cursor=3 b:_select()
  elseif asked=="run" and b.menu=="options" then asked="yes" b.cursor=1 b:_select()
  else return turn(b) end
end
run:desk()
F.turn=turn
eq(asked,"yes","the match can be given up")
eq(finished[1].result,"lost","as a loss")
eq(#finished,1,"which ends it")
eq(Save.stat(run.p,11),0,"with no streak")
check(not Save.going(run.p,"factory",0),"that could go on")
T.finish()
