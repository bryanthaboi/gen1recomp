-- The Battle Institute's tests, member 890, and overlay 220's result screen.
local T=require("tests.harness")
love=require("tests.love_stub")
require("tests.gen5._black_entry")
local Institute=require("src.core.game5.script.Institute")

local clean={won=true,beaten=3,fainted=0,switches=0,super=0,weak=0,useless=0,blocked=0,resisted=0,turns=3,hp=100,maxHp=100}
local function five(changes)
  local list={}
  for i=1,5 do
    list[i]={}
    for k,v in pairs(clean) do list[i][k]=v end
    if i==1 then for k,v in pairs(changes or {}) do list[i][k]=v end end
  end
  return list
end
T.eq(Institute.score(five()),6050,"five clean three-turn wins")
for _,case in ipairs({{"won",false,-1000},{"beaten",2,-80},{"fainted",1,-80},{"switches",2,10},{"super",4,4},
    {"weak",3,-6},{"useless",1,-10},{"blocked",2,10},{"resisted",3,6},{"turns",5,-20},{"hp",33,-67}}) do
  T.eq(Institute.score(five({[case[1]]=case[2]}))-6050,case[3],"points for "..case[1])
end
local lost={}
for i=1,5 do lost[i]={won=false,beaten=0,fainted=3,switches=0,super=0,weak=0,useless=0,blocked=0,resisted=0,turns=3,hp=0,maxHp=90} end
T.eq(Institute.score(lost),0,"no negative points")
for score,rank in pairs({[0]=0,[999]=0,[1000]=1,[2999]=2,[3000]=3,[4500]=4,[5999]=5,[6000]=6,[9999]=6}) do
  T.eq(Institute.rank(score),rank,"rank at "..score)
end
for battle,range in pairs({[0]={50,69},{110,159},{160,179},{240,269},{270,299}}) do
  T.eq(Institute.opponent(battle,function() return 1 end),range[1],"first trainer of battle "..battle)
  T.eq(Institute.opponent(battle,function(n) return n end),range[2],"last trainer of battle "..battle)
end
T.eq(Institute.model(2),11,"a trainer's field model")
T.eq(Institute.model(999),10,"any other class")
local judge=Institute.judge()
for _,hit in ipairs({{true,2},{true,4},{true,0.5},{true,0},{true,1},{false,2},{false,0},{false,0.25},{false,1}}) do
  judge:hit(hit[1],hit[2])
end
T.eq(judge.super*1000+judge.weak*100+judge.useless*10+judge.blocked,2111,"type matches")
T.eq(judge.resisted,1,"a resisted hit")
T.check(Institute.valid(nil),"older saves have no tests")
T.check(Institute.valid({rank=2,score=2500,last={double=false,score=2500,party={1,2,3}}}),"a saved result")
for _,bad in ipairs({{rank=-1,score=0},{rank=7,score=0},{rank=0,score=10000},
    {rank=0,score=0,last={double=true,score=1,party={1,2,3}}},
    {rank=0,score=0,last={double=false,score=1,party={1,2,700}}}}) do
  T.check(not Institute.valid(bad),"damaged results are refused")
end

local path=os.getenv("BLACK_ROM")
if not path then
  print("Black Battle Institute scripts skipped (set BLACK_ROM)")
  T.finish("Black Battle Institute")
  return
end
local Script=require("src.core.game5.script.Script")
local Scenes=require("src.core.game5.Scenes")
local Services=require("src.core.game5.menu.Services")
local file=assert(io.open(path,"rb"))
local cart=require("src.import.gen5.Cart").open(file:read("*a"))
file:close()
local g
local function start(species)
  local player=require("src.core.game5.Profile").new()
  player.stage,player.starter,player.name=5,498,"Metro"
  player.map,player.x,player.y,player.dir="zone:93",7,9,"up"
  player.vars,player.flags={},{[0x960]=true}
  g={player=player,cart=cart,time=0,said={},picks={},fights={},sounds={},
    field=require("src.core.game5.Field").new(cart),battle=require("src.core.game5.Battle").new(cart),
    text=require("src.core.game5.Text").new(cart)}
  g.audio=setmetatable({fanfare=function(_,id) g.sounds[#g.sounds+1]=id end,
    fanfarePlaying=function() return false end},{__index=function() return function() end end})
  g.player.party={}
  for _,id in ipairs(species) do table.insert(g.player.party,g.battle:mon(id,20)) end
  function g:say(line) self.said[#self.said+1]=line end
  function g:ask(line) self.said[#self.said+1]=line return true end
  function g:music() end
  function g:scene() end
  function g:fight(kind,options)
    T.eq(kind,"trainer","a trainer battle")
    self.fights[#self.fights+1]={trainer=options.facilityTrainer,party=self.player.party}
    self.battle.format,self.battle.turn=options.facilityTrainer.format,4
    if #self.fights==2 then
      for _,mon in ipairs(self.player.party) do mon.hp=0 end
      return "lose"
    end
    for _,mon in ipairs(options.facilityTrainer.party) do mon.hp=0 end
    return "win"
  end
  g.walks=require("tests.gen5._black_scenes")(g)
  Scenes.timed=function(self,_,duration) self.time=self.time+duration end
end
Services.choose=function(_,title,rows)
  local pick=table.remove(g.picks,1)
  g.menus=g.menus or {}
  g.menus[#g.menus+1]={title=title,rows=rows}
  return pick
end
local function run(entry)
  local zone=g.field:zone(g.player.map)
  local actor=entry==10430 and zone.actors[0] or nil
  local ok,err
  local co=coroutine.create(function() ok,err=Script.run(g,zone,entry,actor) end)
  local shown
  repeat
    local alive,why=coroutine.resume(co)
    assert(alive,why)
    if g.mode=="testResult" and coroutine.status(co)~="dead" then
      shown=g.testResult.last
      g.time=g.time+1
      T.check(Institute.ready(g),"the result waits for a button")
    end
  until coroutine.status(co)=="dead"
  return ok,err,shown
end
local function heard(id)
  local line=g.text:get(461,id,true):match("^[^{]+"):gsub("%s+$","")
  for _,said in ipairs(g.said) do if said:find(line,1,true) then return true end end
  return false
end

start({498,501,504,506,509})
g.picks={}
local ok,err=run(10431)
T.check(ok,err)
T.check(heard(27),"the machine has nothing to show")

for _,double in ipairs({false,true}) do
  start({498,501,504,506,509})
  local party=g.player.party
  g.picks=double and {1,2,5,4,3,1} or {1,1,5,4,3}
  local shown
  ok,err,shown=run(10430)
  T.check(ok,err)
  local size=double and 4 or 3
  T.eq(#g.fights,5,"five battles in a row, a loss included")
  T.check(g.player.party==party and party[5].level==20 and party[1].hp>0,"the team comes back unchanged")
  for i,fight in ipairs(g.fights) do
    T.eq(#fight.party,size,"entrants in battle "..i)
    T.eq(#fight.trainer.party,size,"opponents in battle "..i)
    T.eq(fight.party[1].id,509,"the chosen order")
    T.check(fight.party[1].level==50 and (i==2 or fight.party[1].hp>0),"healed at level 50")
  end
  local state=Institute.state(g.player)
  T.eq(g.player.services.postgame.records[0x79],1,"one test taken")
  local turns=double and 4 or 3
  T.eq(state.last.score,4000+4*80*size-80*size-50*turns-500+400,"the score")
  T.eq(state.rank,Institute.rank(state.last.score),"the best rank")
  T.check(shown==state.last and shown.double==double,"the result is shown")
  T.eq(#g.sounds,5,"four healings and the rank's fanfare")
  T.check( heard(15-state.rank),"the rank is told")
  T.eq(g.battleTest,nil,"the test is over")
  T.check(require("src.core.game5.activities.Desk").valid(g.player.services.activities,g.battle),"the save accepts it")
  g.said={}
  g.picks={}
  ok,err,shown=run(10431)
  T.check(ok,err)
  T.check(shown==state.last,"the machine shows it again")
end

start({498,498,501})
g.picks={1,1}
ok,err=run(10430)
T.check(ok,err)
T.eq(#g.fights,0,"two of one species cannot enter")
start({498,501,504})
g.player.flags[0x960]=nil
g.picks={1}
ok,err=run(10430)
T.check(ok,err)
T.check(heard(2),"only after the journey")
T.finish("Black Battle Institute")
