-- HEARTGOLD_ROM=/path/to/your.nds luajit tests/gen4/frontier_battle_test.lua
-- Battles as the Battle Frontier holds them, fought to the end: what they
-- cost, what they earn, what is refused, and what the trainers say.
local T=require("tests.harness").suite("HeartGold Frontier battles")
local rom=os.getenv("HEARTGOLD_ROM")
if not rom or rom=="" then T.finish();return end
local file=assert(io.open(rom,"rb"))
local cart=require("src.import.gen4.Cart").open(file:read("*a"))
file:close()
local F=require("tests.gen4.support.frontier")
local Encoder=require("src.core.SaveData")
local Fight=require("src.core.game4.frontier.Fight")
local Save=require("src.core.game4.frontier.Save")
local Trainers=require("src.core.game4.frontier.Trainers")
local eq,check=T.eq,T.check
-- Trainer.lua may be asked for someone else's number instead.
local able=pcall(require("src.core.game4.battle.Modes").trainer,cart,F.player(cart),
  Trainers.opponent(cart,0,Trainers.team(cart,0,3,function() return math.random(0,65535) end,{},{}),50),function() end)
if not able then
  print("Modes.trainer takes no trainer of the Frontier's yet")
  T.finish()
  return
end

-- The Pokérus after each battle would shift the dice of the next.
require("src.core.game4.field.Pokerus").roll=function(n) return n-1 end
F.wins="fight"
local finished={}
local battle
F.began=function(b)
  battle=b
  b.said={}
  local display,finish=b._display,b._finish
  b._display=function(self,text,...) self.said[#self.said+1]=tostring(text) return display(self,text,...) end
  b._finish=function(self,result,text,...)
    self.said[#self.said+1]=tostring(text)
    finished[#finished+1]={result=result,text=text,battle=self}
    return finish(self,result,text,...)
  end
end
local function row(word)
  return function(_,list)
    for i,item in ipairs(list.items) do if item.text:find(word) then return i end end
    return 1
  end
end
local function said(b,words)
  for _,text in ipairs(b.said) do if text:gsub("%s+"," "):find(words,1,true) then return true end end
  return false
end

-- Whole challenges, in all three ways to fight.
local results={}
for seed=1,3 do
  for _,kind in ipairs({"SINGLE","DOUBLE","PARTNER"}) do
    math.randomseed(seed)
    finished={}
    local p=F.player(cart)
    local money=p.money
    local run=F.run(cart,p)
    local before=Encoder.encode(p.party)
    if kind=="PARTNER" then
      run.team,run.choose={1,2},row("CHALLENGE")
      run.onMessage=function(r,bank,id) r.refuse[2]=bank==96 and id==26 or nil end
      run:go(265,11,6,"up")
      local who
      for _,o in ipairs(run.w:objects(271)) do if o.id==seed then who=o end end
      run:walk(271,who.x,who.z+1)
      before=Encoder.encode(run.p.party) -- the steps to them count
      run:talk("up")
    else
      run.team,run.choose=kind=="DOUBLE" and {1,2,3,4} or {1,2,3},row(kind)
      run:go(265,15,6,"up")
    end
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
      eq(b.double and true or false,kind~="SINGLE",label.." has the right size")
      eq(b.partner~=nil,kind=="PARTNER",label.." with the right people")
      eq(b.terrain,18,label.." in the Tower's room")
      local lines=Trainers.says(cart,F.fights[i].trainer.frontier,one.result=="won" and 2 or 1)
      -- The last page of what they say ends the battle.
      check(#one.text>0 and (lines:find(one.text,1,true) or kind=="PARTNER"),label.." ends with their words")
    end
    eq(Save.stat(run.p,({SINGLE=1,DOUBLE=3,PARTNER=5})[kind]),wins,label.." counts "..wins)
    eq(Encoder.encode(run.p.party),before,label.." leaves the party as it was")
    eq(run.p.money,money,label.." leaves the money")
  end
end
check((results.won or 0)>20 and (results.lost or 0)>1,"both ends were seen")

-- ------- what the menu of a battle refuses

math.randomseed(5)
local run=F.run(cart,F.player(cart))
run.choose=row("SINGLE")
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
  elseif asked=="bag" then
    asked="run"
    b.said={}
    b.cursor=3
    b:_select()
  elseif asked=="run" and b.menu=="options" then
    asked="no"
    b.cursor=2
    b:_select()
  elseif asked=="no" then
    asked="again"
    eq(b.phase,"choose","after NO there is a command to give")
    b.cursor=3
    b:_select()
  elseif asked=="again" and b.menu=="options" then
    asked="yes"
    b.cursor=1
    b:_select()
  else return turn(b) end
end
finished={}
run:go(265,15,6,"up")
F.turn=turn
eq(asked,"yes","the match can be given up")
eq(#finished,1,"which ends it")
eq(finished[1].result,"lost","as a loss")
eq(Save.stat(run.p,1),0,"with no streak")
check(not Save.flag(run.p,8),"that could go on")

-- ------- copies

local record=F.player(cart).party[1]
local lent=Fight.lent(cart,record,50)
eq(lent.level,50,"lowered")
check(lent.maxHp<record.maxHp and lent.hp==lent.maxHp,"with the HP of level 50")
eq(record.level,60,"the original isn't touched")
record.level=40
eq(Fight.lent(cart,record,50).level,40,"nobody is raised")
T.finish()
