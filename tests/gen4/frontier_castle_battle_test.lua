-- HEARTGOLD_ROM=/path/to/your.nds luajit tests/gen4/frontier_castle_battle_test.lua
-- Battles of the Battle Castle, fought to the end: whole challenges with what
-- is left of the team each time, Darach with both teams, and giving up.
local T=require("tests.harness").suite("HeartGold Battle Castle battles")
local rom=os.getenv("HEARTGOLD_ROM")
if not rom or rom=="" then T.finish();return end
local file=assert(io.open(rom,"rb"))
local cart=require("src.import.gen4.Cart").open(file:read("*a"))
file:close()
local F=require("tests.gen4.support.frontier")
local S=require("tests.gen4.support.castle")
local Encoder=require("src.core.SaveData")
local Save=require("src.core.game4.frontier.Save")
local Trainers=require("src.core.game4.frontier.Trainers")
local eq,check=T.eq,T.check

F.wins="fight"
local finished={}
F.began=function(b)
  F.fights[#F.fights].start=require("src.core.game4.frontier.Fight").copy(b.player.party)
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
-- The move that should do the most. What comes first would seldom win
-- without a rest in between.
local Estimate=require("src.core.game4.battle.Estimate")
local Rules=require("src.core.game4.battle.Rules")
local first=F.turn
local function best(b)
  if b.phase=="choose" and b.menu=="moves" and not b.panel then
    local foe,mine=b.foe,b.ally
    local top,at=-1,1
    for i,move in ipairs(b.moves) do
      local power=(move.power or 0)*(move.type==mine.primary and 1.5 or 1)*Estimate.typed(move.type,foe.primary,foe.secondary)
      if (mine.pp[move.key] or 1)>0 and not Rules.moveBlocked(mine,move) and power>top then top,at=power,i end
    end
    b.cursor,b.emptyPP,b.blockedNotice=at,nil,nil
    return b:_select()
  end
  return first(b)
end

-- Heals whoever can be healed, as long as there are points.
local healed=0
local function heal(screen)
  local plan,points={},screen.challenge:points()
  for i,mon in ipairs(screen.mons) do
    if points>=10 and mon.hp<mon.maxHp/2 then
      points,healed=points-10,healed+1
      for _,step in ipairs({i-1,"a","a","a","a","a"}) do plan[#plan+1]=step end
    end
  end
  return plan
end
F.turn=best

local results,carried,eaten={},0,0
for seed=1,6 do
  for n,kind in ipairs({"SINGLE","DOUBLE"}) do
    math.randomseed(seed)
    finished={}
    local p=F.player(cart)
    local run=S.run(cart,p,kind)
    local money,before=p.money,Encoder.encode(p.party)
    local turn=0
    -- Every other set goes without help, but for two Sitrus Berries.
    S.party=seed%2==0 and heal or function()
      local rent={"a","down","a","a","left","right","a","a","a"}
      local plan={}
      for i=0,1 do
        plan[#plan+1]=i
        for _,step in ipairs(rent) do plan[#plan+1]=step end
      end
      return plan
    end
    S.pick=function(_,lines)
      if lines[1]=="SELF" and (seed%2==0 or turn==0) and turn~=#F.fights+1 then turn=#F.fights+1 return "SELF" end
    end
    run:desk()
    local label=kind.." "..seed
    eq(#finished,#F.fights,label.." ends every battle")
    local wins=0
    for i,one in ipairs(finished) do
      results[one.result]=(results[one.result] or 0)+1
      if one.result=="won" then wins=wins+1 end
      local b=one.battle
      check(one.result=="won" or i==#finished,label.." goes on only after a win")
      check(not said(b,"EXP. Points") and not said(b,"grew to"),label.." earns no EXP")
      check(not said(b,"for winning") and not said(b,"blacked out"),label.." isn't about money")
      eq(b.double and true or false,kind=="DOUBLE",label.." has the right size")
      eq(b.terrain,21,label.." in the Castle's room")
      eq(b.player.party[1].level,50,label.." at the right level")
      local lines=Trainers.says(cart,F.fights[i].trainer.frontier,one.result=="won" and 2 or 1)
      check(#one.text>0 and lines:find(one.text,1,true),label.." ends with their words")
      -- fights hold the party as it was at the start.
      if i>1 and seed%2==1 then
        for k,record in ipairs(finished[i-1].battle.player.party) do
          local now=F.fights[i].start[k]
          eq(now.hp,math.max(1,record.hp),label.." heals nobody before battle "..i)
          check(not now.status,label.." cures all")
          eq(now.item,record.item,label.." leaves them what they still hold")
          if k<3 and i==2 then eq(F.fights[1].start[k].item,158,label.." rents Berries") end
          if k<3 and not now.item then eaten=eaten+1 end
          if now.hp<now.maxHp then carried=carried+1 end
        end
      end
    end
    local at=70+8*(n-1)
    eq(Save.stat(run.p,at+1),wins,label.." counts "..wins)
    eq(Save.points(run.p),wins==7 and 3 or 0,label.." has its points")
    eq(Encoder.encode(run.p.party),before,label.." leaves the party as it was")
    eq(run.p.money,money,label.." leaves the money")
  end
end
print("won "..(results.won or 0)..", lost "..(results.lost or 0)..", healed "..healed..", went on hurt "..carried)
check((results.won or 0)>5 and (results.lost or 0)>1,"both ends were seen")
check(healed>2 and carried>2,"with and without help")
check(eaten>0,"a Berry is gone once it is eaten")

-- ------- Darach, fought for real until he is beaten and until he wins
for _,at in ipairs({{14,313,2,1},{42,314,4,3}}) do
  local ends={}
  for seed=1,30 do
    if ends.won and ends.lost then break end
    math.randomseed(seed)
    finished={}
    local p=F.player(cart)
    p.vars["16464"]=at[4]-1
    Save.setStat(p,71,at[1]) Save.setStat(p,70,at[1]) Save.setGoing(p,"castle",0,true)
    local run=S.run(cart,p)
    -- Only the seventh is fought here.
    F.wins=function() return true end
    local launch=require("src.core.game4.frontier.Fight").launch
    require("src.core.game4.frontier.Fight").launch=function(app,how,done)
      F.wins=how.trainer.id>=313 and "fight" or true
      return launch(app,how,done)
    end
    run:desk()
    F.wins="fight"
    local fight=F.fights[7]
    eq(fight.trainer.frontier,at[2],"battle "..(at[1]+7).." is with Darach")
    eq(#finished,1,"which is fought")
    local result=finished[1].result
    ends[result]=true
    local won=result=="won"
    eq(run:var(16464),won and at[3] or at[4]-1,"the print is for those who win")
    eq(Save.points(run.p),won and 20 or 0,"and so are the points")
    eq(Save.stat(run.p,70),at[1]+(won and 7 or 6),"the record")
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
eq(Save.stat(run.p,71),0,"with no streak")
check(not Save.going(run.p,"castle",0),"that could go on")
T.finish()
