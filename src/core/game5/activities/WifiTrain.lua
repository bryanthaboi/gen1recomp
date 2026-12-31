-- The Wi-Fi Train's records, in the activities' wifi:
--   rank, streak   the rank, 1 to 10, and the losses in a row at it
--   room           {rank=,room=,trainers=} as last downloaded. A trainer is what
--                  the server sent or {id=,seed=} of the Subway's own
--   marks          {day=,rooms=} the rooms visited on a day, by UTC
--   result         what the last scored ride came to, until it is sent
--   leaders        {rank=,room=,list=}
local Species = require("src.core.game5.Species")
local Phrases=require("src.core.game5.script.Phrases")
local Recording=require("src.core.game5.battle.Recording")
local Standing=require("src.online.global.Standing")
local Train={platform=73,ranks=Standing.ranks,cars=Standing.trainers}

-- Overlay 21 +0x52dd0 and +0x52e18.
local losses={0,5,4,4,3,3,2,2,1,1}
local paid,practice=10,5
-- ARM9 +0x9bb18. The first eight are men.
local classes={2,50,24,17,52,74,57,15,3,49,25,18,46,65,62,14}

local function whole(n,low,high) return type(n)=="number" and n%1==0 and n>=low and n<=high end
local function copy(t)
  local out={}
  for k,v in pairs(t) do out[k]=type(v)=="table" and copy(v) or v end
  return out
end

local function each(list,low,high,check)
  if type(list)~="table" or #list<low or #list>high then return false end
  local n=0
  for _ in pairs(list) do n=n+1 end
  if n~=#list then return false end
  for _,one in ipairs(list) do if not check(one) then return false end end
  return true
end

function Train.of(state)
  state.wifi=state.wifi or {}
  return state.wifi
end

function Train.rank(state) return state.wifi and state.wifi.rank or 1 end

-- ------- what the save holds

local function line(v)
  return type(v)=="table" and whole(v.bank,0,6) and whole(v.number,0,20)
    and each(v.words,0,2,function(word) return whole(word,0,65535) end)
end
local function named(v) return type(v)=="table" and type(v.name)=="string" and #v.name<=48 and whole(v.look,0,15) end
local function person(v) return named(v) and whole(v.gender,0,1) end
local function spoken(v) return v.lines==nil or each(v.lines,3,3,line) end
local function place(v) return type(v)=="table" and whole(v.rank,1,Train.ranks) and whole(v.room,1,Standing.rooms) end

local function fighter(battle)
  return function(mon) return type(mon)=="table" and battle:valid(mon) and not mon.egg and mon.level==50 end
end

local checks={
  rank=function(v) return whole(v,1,Train.ranks) end,
  streak=function(v) return whole(v,0,255) end,
  room=function(v,battle)
    return place(v) and each(v.trainers,Train.cars,Train.cars,function(one)
      if type(one)=="table" and one.id then return whole(one.id,1,300) and whole(one.seed,1,2147483646) end
      return person(one) and spoken(one) and each(one.team,3,3,fighter(battle))
    end)
  end,
  marks=function(v) return type(v)=="table" and whole(v.day,0,1e7) and type(v.rooms)=="table" end,
  result=function(v,battle)
    return place(v) and whole(v.wins,0,Train.cars) and whole(v.score,v.wins*1000,v.wins*1000+983)
      and each(v.team,3,3,fighter(battle))
  end,
  leaders=function(v)
    return place(v) and each(v.list,0,Standing.leaders,function(one)
      return person(one) and (one.line==nil or line(one.line))
    end)
  end,
}

function Train.met(v) return named(v) and spoken(v) end

function Train.valid(state,battle)
  local own=state.wifi
  if own==nil then return true end
  if type(own)~="table" then return false end
  for key,check in pairs(checks) do if own[key]~=nil and not check(own[key],battle) then return false end end
  return true
end

function Train.riding(state,run)
  local tally=run.tally
  return state.wifi~=nil and state.wifi.room~=nil and (run.scored==nil or run.scored==true)
    and type(tally)=="table" and whole(tally.turns,0,65535) and whole(tally.fainted,0,255)
    and whole(tally.damage,0,65535)
end

-- ------- ranks

-- Overlay 21 +0x42264.
function Train.won(own)
  local rank=own.rank or 1
  own.streak=nil
  if rank==Train.ranks then return false end
  own.rank=rank+1
  return true
end

function Train.lost(own)
  local rank=own.rank or 1
  own.streak=math.min(255,(own.streak or 0)+1)
  if rank==1 or own.streak<losses[rank] then return false end
  own.rank,own.streak=rank-1,nil
  return true
end

-- ------- the trainers

local kept={"id","form","item","pid","otId","otSecret","friendship","ability","abilitySlot","gender","nature",
  "nickname","language"}

-- One that somebody sent as this game can fight it, or nil.
function Train.build(data,entry,level)
  if type(entry)~="table" or not Species.stored(entry.id) or type(entry.moves)~="table" then return end
  local species=data:personal(entry.id)
  if entry.form~=nil and not whole(entry.form,0,(species.forms or 1)-1) then return end
  species=data:personal(entry.id,entry.form)
  local mon={level=level,exp=species.exp[level],shiny=entry.shiny==true or nil,moves={}}
  for _,key in ipairs(kept) do mon[key]=entry[key] end
  mon.ivs=type(entry.ivs)=="table" and copy(entry.ivs) or nil
  mon.evs=type(entry.evs)=="table" and copy(entry.evs) or nil
  mon.iv=mon.ivs and mon.ivs[1] or entry.iv or 0
  if mon.ability==0 then mon.ability=nil end
  if mon.ability then
    -- ARM9 0x0201761c.
    local own=false
    for i=1,3 do own=own or species.abilities[i]==mon.ability or data:personal(entry.id).abilities[i]==mon.ability end
    if not own then return end
  end
  for i,move in ipairs(entry.moves) do
    if type(move)~="table" or not whole(move.id,1,559) or move.ppUps~=nil and not whole(move.ppUps,0,3) then return end
    local ups=move.ppUps~=0 and move.ppUps or nil
    mon.moves[i]={id=move.id,ppUps=ups}
    mon.moves[i].pp=data:pp(mon.moves[i])
  end
  mon.maxHp=data:stat(mon,1)
  mon.hp=mon.maxHp
  if data:valid(mon) then return mon end
end

function Train.clean(data,entry)
  local mon=Train.build(data,entry,50)
  if mon and not require("src.core.game5.activities.Subway").restricted(mon) then return mon end
end

function Train.says(g,entry,slot)
  local own=entry.lines and entry.lines[slot]
  local ran,said=pcall(Phrases.text,g.text,own and {kind=own.bank,id=own.number,own.words[1],own.words[2]})
  return ran and said or Phrases.text(g.text,Phrases.saved({},slot))
end

-- What a player says before a battle, after winning and after losing, and at
-- the top of a train.
function Train.line(p,slot)
  local s=Phrases.saved(p,slot)
  return {bank=s.kind,number=s.id,words={s[1],s[2]}}
end

function Train.look(p) return (p.trainerId or 0)%8+(p.gender=="girl" and 8 or 0) end
function Train.class(look) return classes[look+1] end

local function distinct(team)
  local Subway=require("src.core.game5.activities.Subway")
  local seen={}
  for _,mon in ipairs(team) do
    if Subway.duplicate(seen,mon) then return false end
    seen[#seen+1]=mon
  end
  return true
end

-- Seven of them: the Subway's own come first where a train isn't full, and the
-- best of the players last.
function Train.fill(rank,visitors)
  local Subway=require("src.core.game5.activities.Subway")
  local pool=Subway.pool(rank)
  local out,met,players={},{},{}
  for _,entry in ipairs(visitors) do
    if #players<Train.cars and distinct(entry.team) then players[#players+1]=entry end
  end
  for car=1,Train.cars-#players do
    local at=car==Train.cars and pool[3] and 3 or 1
    local id
    repeat id=math.random(pool[at],pool[at+1]) until not met[id]
    met[id],out[car]=true,{id=id,seed=math.random(1,2147483646)}
  end
  for i=#players,1,-1 do out[#out+1]=players[i] end
  return out
end

-- One of the players, without the team.
function Train.visitor(g,entry)
  return {id=0,name=entry.name,look=entry.look,lines=entry.lines,class=Train.class(entry.look),quotes={},party={},format=0,
    greeting=Train.says(g,entry,1),won=Train.says(g,entry,2),lost=Train.says(g,entry,3)}
end

function Train.next(g,state,run)
  local Subway=require("src.core.game5.activities.Subway")
  local entry=state.wifi.room.trainers[run.wins+1]
  local trainer
  if entry.id then
    local seed=entry.seed
    trainer=Subway.opponent(g,entry.id,Train.platform,function(count)
      seed=seed*48271%2147483647
      return seed%count+1
    end)
  else
    trainer=Train.visitor(g,entry)
    trainer.party=copy(entry.team)
  end
  trainer.car=run.wins+1
  return trainer
end

-- ------- a ride

local Judge={}
Judge.__index=Judge
function Judge:hit() end
function Judge:watch(b)
  for i,mon in ipairs(b.p.party) do
    local before=self.left[i]
    if before and mon.hp<before then self.damage=self.damage+before-mon.hp end
    self.left[i]=mon.hp
  end
end

function Train.judge() return setmetatable({damage=0,switches=0,left={}},Judge) end

local function count(g,run,judge,party)
  local fainted=0
  for _,mon in ipairs(party) do if mon.hp==0 then fainted=fainted+1 end end
  local tally=copy(run.tally)
  Standing.add(tally,{turns=math.max(0,(g.battle.turn or 1)-1),fainted=fainted,damage=judge.damage})
  run.tally=tally
end

-- battle counts one more than was won.
local function finish(own,run,battle)
  own.result=Standing.result(own.room,battle,run.tally,copy(run.team))
end

function Train.over(state,run)
  state.run=nil
  if not run.scored then return end
  local own=copy(state.wifi)
  finish(own,run,run.wins+1)
  run.demoted=Train.lost(own)
  state.wifi=own
end

-- Fights one car. Answers as Subway.car does.
function Train.car(g,state,trainer)
  local run=state.run
  local party,judge=g.player.party,Train.judge()
  g.player.party=copy(run.team)
  local options={facilityTrainer=trainer,judge=judge}
  options.tape=Recording.start(g.player,run.platform,run.wins+1,options)
  local ok,result=pcall(g.fight,g,"trainer",options)
  local fought=g.player.party
  g.player.party=party
  if not ok then error(result,0) end
  g.lastBattle=options.tape.done
  if result~="win" and result~="lose" then return "stop" end
  count(g,run,judge,fought)
  if result=="lose" then
    Train.over(state,run)
    return "lose"
  end
  run.wins=run.wins+1
  if run.wins<Train.cars then return "win" end
  state.run=nil
  if run.scored then
    local own=copy(state.wifi)
    finish(own,run,run.wins+1)
    run.promoted=Train.won(own)
    state.wifi=own
  end
  local award=math.min(9999-state.points,run.scored and paid or practice)
  state.points=state.points+award
  return "set",award
end

return Train
