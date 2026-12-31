-- Battle Institute tests. Member 890 and overlays 10 and 21, commands
-- 0x1f9 to 0x208. The result screen is overlay 220.
local Species = require("src.core.game5.Species")
local Scenes=require("src.core.game5.Scenes")
local Institute={}
local art="a/2/0/1"
local bank=461

local function integer(n,low,high)
  return type(n)=="number" and n%1==0 and n>=low and n<=high
end

function Institute.state(p)
  local activities=require("src.core.game5.activities.MusicalRecords").state(p)
  activities.institute=activities.institute or {rank=0,score=0}
  return activities.institute
end

function Institute.valid(s)
  if s==nil then return true end
  if type(s)~="table" or not integer(s.rank,0,6) or not integer(s.score,0,9999) then return false end
  local last=s.last
  if last==nil then return true end
  if type(last)~="table" or type(last.double)~="boolean" or not integer(last.score,0,9999)
    or type(last.party)~="table" or #last.party~=(last.double and 4 or 3) then return false end
  for _,id in ipairs(last.party) do if not Species.stored(id) then return false end end
  for key,high in pairs({forms=31,genders=2}) do
    local list=last[key]
    if list~=nil and (type(list)~="table" or #list~=#last.party) then return false end
    for _,n in ipairs(list or {}) do if not integer(n,0,high) then return false end end
  end
  return true
end

-- Overlay 21 +0x48ebe. A loss still leaves the points of the battle.
function Institute.score(battles)
  local score=-500
  for _,b in ipairs(battles) do
    score=score+(b.won and 1000 or 0)+80*b.beaten+5*b.switches+b.super+5*b.blocked+2*b.resisted
      -10*b.turns-10*b.useless-2*b.weak-80*b.fainted+math.floor(100*b.hp/b.maxHp)
  end
  return math.max(0,math.min(9999,score))
end

function Institute.rank(score)
  return math.min(6,math.floor(score/1000))
end

-- Overlay 21 +0x48bfa: the zero-based trainers of the five battles.
local pools={[0]={50,20},{110,50},{160,20},{240,30},{270,30}}
function Institute.opponent(battle,roll)
  local pool=assert(pools[battle],"invalid test battle")
  return pool[1]+roll(pool[2])-1
end

-- Overlay 10 +0x1cf2c: the field model of each trainer class.
local models={[2]=11,[3]=15,[4]=12,[5]=16,[41]=13,[42]=17,[15]=153,[14]=154,[27]=48,[28]=49,[8]=42,[9]=43,
  [59]=24,[60]=26,[61]=50,[62]=51,[90]=38,[91]=39,[76]=44,[75]=45,[17]=34,[18]=35,[52]=73,[46]=74,[35]=183,
  [36]=184,[51]=46,[64]=47,[24]=36,[25]=37,[50]=30,[49]=31,[70]=32,[71]=33,[29]=63,[74]=64,[44]=67,[26]=155,
  [32]=54,[33]=28,[86]=72,[57]=61,[72]=62,[58]=69,[83]=68,[43]=71,[66]=52,[67]=52,[65]=84,[34]=66,[13]=23,
  [87]=65,[48]=53}
function Institute.model(class) return models[class] or 10 end

-- Overlay 93 +0x4778 fills these counters when a battle ends. Overlay 93
-- +0x11b24 sorts each hit by its attacker and its type match.
local Judge={}
Judge.__index=Judge
function Institute.judge()
  return setmetatable({switches=0,super=0,weak=0,useless=0,blocked=0,resisted=0},Judge)
end

function Judge:hit(own,effectiveness)
  local key
  if own then key=effectiveness==0 and "useless" or effectiveness>1 and "super" or effectiveness<1 and "weak"
  else key=effectiveness==0 and "blocked" or effectiveness<1 and "resisted" end
  if key then self[key]=self[key]+1 end
end

function Judge:finish(battle,party,foes,result)
  local function standing(team)
    local n,hp,most=0,0,0
    for _,mon in ipairs(team) do
      n,hp,most=n+(mon.hp>0 and 1 or 0),hp+mon.hp,most+mon.maxHp
    end
    return n,hp,most
  end
  local n
  n,self.hp,self.maxHp=standing(party)
  self.fainted=#party-n
  self.beaten=#foes-standing(foes)
  self.turns=battle.format==0 and battle.turn-1 or battle.turn
  self.won=result=="win"
  return self
end

local function subway() return require("src.core.game5.activities.Subway") end

-- ARM9 0x0201a090 and overlay 21 +0x2d9b0: is there any legal team?
local function eligible(party,size)
  local Subway=subway()
  local function extend(team,from)
    if #team==size then return true end
    for i=from,#party do
      local mon=party[i]
      if not mon.egg and not Subway.restricted(mon) and not Subway.duplicate(team,mon) then
        team[#team+1]=mon
        if extend(team,i+1) then return true end
        team[#team]=nil
      end
    end
  end
  return extend({},1)==true
end
Institute.eligible=eligible

local function choose(g,double)
  local Subway=subway()
  while true do
    local slots=Subway.pick(g,double and 4 or 3)
    if not slots then return end
    local team,err=Subway.team(g.battle.data,g.player,double and 69 or 67,slots)
    if team then return team end
    g:say(err)
  end
end

local function copy(t)
  local out={}
  for k,v in pairs(t) do out[k]=type(v)=="table" and copy(v) or v end
  return out
end

local function fight(s,test)
  local g=s.g
  local judge=Institute.judge()
  local party=g.player.party
  g.player.party=copy(test.team)
  local ok,result=pcall(g.fight,g,"trainer",{facilityTrainer=test.trainer,judge=judge})
  local fought=g.player.party
  g.player.party=party
  if not ok then error(result,0) end
  assert(result=="win" or result=="lose","the test battle did not finish")
  test.battles[#test.battles+1]=judge:finish(g.battle,fought,test.trainer.party,result)
end

-- Overlay 220 +0xe48, best rank first: message, stars, rank and fanfare.
local ranks={[0]={43,1,0x51f},{44,2,0x51f},{45,3,0x520},{46,4,0x521},{47,5,0x522},{48,6,0x523},{49,7,0x524}}

local function show(g,fresh)
  local last=assert(Institute.state(g.player).last,"missing test result")
  g.mode,g.testResult="testResult",{at=g.time,last=last}
  if fresh then
    Scenes.timed(g,"testResult",16/60)
    g.audio:fanfare(ranks[Institute.rank(last.score)][3])
    for _=1,600 do
      if not g.audio:fanfarePlaying() then break end
      Scenes.timed(g,"testResult",1/60)
    end
  end
  g.testResult.open=true
  coroutine.yield()
  g.testResult.close=g.time
  Scenes.timed(g,"testResult",16/60)
  g.testResult=nil
end

function Institute.ready(g)
  local r=g.testResult
  return r and r.open and not r.close and g.time-r.at>=16/60
end

-- Overlay 220 +0xd78, +0xd88 and +0xd98: icon and star centers.
local icons={[3]={88,128,168},[4]={80,112,144,176}}
local stars={{48,114},{69,107},{92,103},{116,101},{140,103},{163,107},{184,114}}
function Institute.draw(g,index)
  local Art=require("src.core.game4.UiArt")
  local r,lg=g.testResult,love.graphics
  if not r then return end
  if index==2 then
    g.menu:idle(g.player)
  else
    if not r.layers then
      r.layers={Art.screen(g.cart,art,2,4,0,{opaque=true}),Art.screen(g.cart,art,2,5,0)}
      r.star=Art.cell(g.cart,art,3,6,0,1)
      r.icons={}
      for i,id in ipairs(r.last.party) do
        r.icons[i]=require("src.core.game5.Icons").cell(g.cart,
          {id=id,form=r.last.forms and r.last.forms[i],gender=r.last.genders and r.last.genders[i]})
      end
    end
    lg.setColor(1,1,1,1)
    for _,image in ipairs(r.layers) do lg.draw(image) end
    local function line(y,left,right)
      local a,b=g.font:width(left),g.font:width(right)
      local x=8+math.floor((240-(a+8+b))/2)
      g.font:draw(left,x,y)
      g.font:draw(right,x+a+8,y)
    end
    local function text(id) return g.text:get(bank,id,true) end
    local rank=ranks[Institute.rank(r.last.score)]
    line(32,text(r.last.double and 39 or 38),text(40))
    line(64,tostring(r.last.score),text(41))
    g.font:draw(text(rank[1]),128,112,{align="center"})
    lg.setColor(1,1,1,1)
    for i=1,rank[2] do r.star(stars[i][1],stars[i][2]) end
    for i,x in ipairs(icons[#r.last.party]) do r.icons[i](x,152) end
  end
  local t=(r.close and 16/60-(g.time-r.close) or g.time-r.at)*60
  lg.setColor(0,0,0,1-math.max(0,math.min(16,math.floor(t)))/16)
  lg.rectangle("fill",0,0,256,192)
  lg.setColor(1,1,1,1)
end

function Institute.install(C)
  local function test(s) return assert(s.g.battleTest,"no test in progress") end
  C[0x35]=C[0x34]
  C[0x37]=function(s) s:value() end
  C[0x13a]=function(s) s:write(s:word(),0) end
  C[0x139]=function() error("unexpected link session") end
  C[0x13c]=function() end
  C[0x1b9]=function(s)
    local kind,dest=s:value(),s:word()
    if kind>=15 and kind<=19 then
      local banned=require("src.core.game5.global.Matchup").banned(s.g,kind)
      for i,id in ipairs(banned) do s.slots[i-1]=s.g.battle:name(id) end
      return s:write(dest,#banned)
    end
    assert(kind==20 or kind==21,"unsupported entry rules")
    local seen,n=s.g.player.seen or {},0
    for id=1,649 do
      if subway().restricted({id=id}) and (seen[tostring(id)] or seen[id]) then
        s.slots[n],n=s.g.battle:name(id),n+1
      end
    end
    s:write(dest,n)
  end
  C[0x1ba]=function(s)
    local kind,dest=s:value(),s:word()
    assert(kind==20 or kind==21,"unsupported entry rules")
    s:write(dest,eligible(s.g.player.party,kind==21 and 4 or 3) and 0 or 3)
  end
  C[0x1f9]=function(s) s.g.battleTest={battles={}} end
  C[0x1fa]=function(s) s.g.battleTest=nil end
  C[0x1fb]=function(s) test(s).double=s:value()==1 end
  C[0x1fc]=function(s)
    local kind,box,dest=s:value(),s:value(),s:word()
    assert(box==0 and kind==(test(s).double and 21 or 20),"unsupported entry rules")
    test(s).team=choose(s.g,test(s).double)
    s:write(dest,test(s).team and 1 or 0)
  end
  C[0x1fd]=function(s)
    local battle,dest=s:value(),s:word()
    local id=Institute.opponent(battle,math.random)
    local trainer=subway().opponent(s.g,id+1,test(s).double and 69 or 67,math.random)
    test(s).trainer,test(s).id=trainer,id
    s:write(dest,Institute.model(trainer.class))
  end
  C[0x1fe]=function(s)
    local kind,actor=s:value(),s:value()
    assert(kind==0 and actor==251,"unsupported opponent line")
    s.g:say(s.g.text:get(184,3*test(s).id))
  end
  C[0x1ff]=function(s) fight(s,test(s)) end
  C[0x200]=function(s) assert(s:value()==0,"unsupported downloaded test") end
  C[0x201]=function(s)
    local state=Institute.state(s.g.player)
    state.rank=math.max(state.rank,s:value())
  end
  C[0x202]=function(s) s:write(s:word(),Institute.state(s.g.player).rank) end
  C[0x203]=function(s) s:write(s:word(),0) end
  C[0x204]=function(s)
    local rankDest,scoreDest=s:word(),s:word()
    local run,state=test(s),Institute.state(s.g.player)
    assert(#run.battles==5,"unfinished test")
    local score=Institute.score(run.battles)
    local rank=Institute.rank(score)
    s:write(rankDest,rank)
    s:write(scoreDest,score)
    local party={}
    local forms,genders={},{}
    for i,mon in ipairs(run.team) do party[i],forms[i],genders[i]=mon.id,mon.form or 0,mon.gender or 2 end
    state.last={double=run.double,score=score,party=party,forms=forms,genders=genders}
    state.rank,state.score=math.max(state.rank,rank),math.max(state.score,score)
  end
  C[0x205]=function(s) s:write(s:word(),0) end
  C[0x206]=function() error("unsupported downloaded test") end
  C[0x207]=function(s)
    local kind,fresh=s:value(),s:value()
    assert(kind==0,"unsupported downloaded test")
    show(s.g,fresh==1)
  end
  C[0x208]=function(s) s:write(s:word(),Institute.state(s.g.player).last and 1 or 0) end
end

return Institute
