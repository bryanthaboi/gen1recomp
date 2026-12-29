-- A battle against another player. Each game sees its own team below, so
-- whatever draws a number goes through both teams in the order of the seats.
local Random=require("src.core.game5.battle.Random")
local Recording=require("src.core.game5.battle.Recording")
local Rules=require("src.core.game5.battle.Rules")
local Events=require("src.core.game5.BattleEvents")
local Formation=require("src.core.game5.battle.Formation")
local Duel={}
Duel.__index=Duel
Duel.turns=200
Duel.message=1.2
local at,bench,send,order=Formation.at,Formation.bench,Formation.send,Formation.order

local function whole(n,low,high) return type(n)=="number" and n%1==0 and n>=low and n<=high end

local function numbers(seed)
  local roll=Random.new(seed)
  local tape={drawn=0,last=0}
  function tape.roll(...)
    tape.drawn,tape.last=tape.drawn+1,roll(...)
    return tape.last
  end
  function tape.answer() end
  function tape.finish(_,b) b.tape=nil end
  return tape
end

-- format: 0 single, 1 double, 2 triple, 3 rotation.
function Duel.options(exchange,seed,rival,format,limit)
  return {facilityTrainer=rival,format=format,tape=numbers(seed),script=Duel.play,
    duel=setmetatable({exchange=exchange,seat=exchange.seat,limit=limit,clock=0,late=0},Duel)}
end

-- The seats in order: {mine,theirs} or {theirs,mine}.
function Duel:seats(mine,theirs)
  if self.seat==0 then return {mine,theirs} end
  return {theirs,mine}
end

local function swap(b,choice)
  local d=b.duel
  local teams=d:seats(b.p.party,b.foes)
  local sum=Recording.measure(b.tape.drawn%65536*8191+math.floor(b.tape.last*1000)%8191,
    {turn=b.turn,weather=b.weather,stages=b.stages,p={party=teams[1]},foes=teams[2]})
  d.exchange:put(sum,choice)
  d.clock,d.late=0,0
  b.mode,b.message,b.duration,b.elapsed="wait",b:msg(210,43),0,0
  local answer=coroutine.yield()
  b.message=nil
  if not answer then error({over=d.exchange.over}) end
  if d.exchange.late then error({late=true}) end
  return answer
end

function Duel:poll(b)
  local answer,why=self.exchange:take()
  if answer or why~="waiting" then b:advance(answer) end
end

-- One who takes too long has everything chosen.
function Duel:tick(b,dt)
  if self.exchange.link.beat then self.exchange.link:beat() end
  if b.mode=="wait" then return self:poll(b) end
  if b.mode=="message" then return end
  self.clock=self.clock+dt
  if not self.limit or self.clock<self.limit then return end
  self.late=self.late+1
  b:advance(b.mode=="commands" and 1 or b.mode=="ask" and 2 or b.mode~="bag" and (self.late-1)%b.count+1 or nil)
end

function Duel:left()
  return self.limit and math.max(0,math.ceil(self.limit-self.clock))
end

local function bad(b)
  b.duel.exchange.over="bad"
  error({over="bad"})
end

local function width(b) return ({[0]=1,2,3,3})[b.format] end

local function index(list,mon)
  for i,one in ipairs(list) do if one==mon then return i end end
end

-- ------- filling empty places

local function vacant(b,side,team)
  local places,fit={},0
  for i,mon in ipairs(team) do if mon.hp>0 and not index(side,mon) then fit=fit+1 end end
  for lane=1,width(b) do
    if #places<fit and not at(b,side,lane) then places[#places+1]=lane end
  end
  return places
end

local function choose(b,places)
  local picked,reserved={},{}
  for i in ipairs(places) do
    local mon=Formation.replacement(b,reserved,true)
    reserved[mon],picked[i]=true,index(b.p.party,mon)
  end
  return picked
end

local function named(b,places,picked)
  local taken={}
  if type(picked)~="table" or #picked~=#places then bad(b) end
  for _,i in ipairs(picked) do
    local mon=whole(i,1,#b.foes) and b.foes[i]
    if not mon or mon.hp<=0 or taken[i] or index(b.enemies,mon) then bad(b) end
    taken[i]=true
  end
  return picked
end

local function clear(b)
  local gone={}
  for _,side in ipairs({b.allies,b.enemies}) do
    for i=#side,1,-1 do
      if side[i].hp==0 then
        gone[side]=gone[side] or {}
        gone[side][b.lanes[side[i]]]=Events.leaving(b,side[i])
        b.lanes[table.remove(side,i)]=nil
      end
    end
  end
  return gone
end

local function front(b)
  b.hero,b.foe=b.allies[1] or b.hero,b.enemies[1] or b.foe
end

local function fill(b,opening)
  local gone=clear(b)
  while true do
    local mine,theirs=vacant(b,b.allies,b.p.party),vacant(b,b.enemies,b.foes)
    if #mine+#theirs==0 then break end
    local own,other={},{}
    if opening then
      local function first(places,team,out)
        for i,mon in ipairs(team) do
          if mon.hp>0 and #out<#places then out[#out+1]=i end
        end
      end
      first(mine,b.p.party,own)
      first(theirs,b.foes,other)
    else
      own=choose(b,mine)
      other=named(b,theirs,swap(b,{fill=own}).fill)
    end
    opening=false
    local rows=b.duel:seats({b.allies,b.p.party,mine,own},{b.enemies,b.foes,theirs,other})
    for _,row in ipairs(rows) do
      for i,lane in ipairs(row[3]) do
        send(b,row[1],lane,row[2][row[4][i]],gone[row[1]] and gone[row[1]][lane])
        Events.faints(b)
      end
    end
    for _,row in ipairs(rows) do
      for _,mon in ipairs(row[1]) do
        if mon.hp==0 then b:notify(mon,0,{kind="faint",target=mon}) end
      end
    end
    gone=clear(b)
  end
  if b.format~=3 then
    for _,side in ipairs({b.allies,b.enemies}) do
      table.sort(side,function(a,c) return b.lanes[a]<b.lanes[c] end)
    end
  end
  front(b)
  if b.format==2 and #b.allies==1 and #b.enemies==1 then
    b.lanes[b.hero],b.lanes[b.foe]=2,2
  end
end

local function verdict(b)
  local mine,theirs=bench(b.p.party),bench(b.foes)
  if mine and theirs then return end
  return mine and "win" or theirs and "lose" or "draw"
end

-- After too many turns the team with more Pokémon left wins, then the one with more HP.
local function count(b)
  local function left(team)
    local n=0
    for _,mon in ipairs(team) do
      if mon.hp>0 then n=n+10000+math.floor(1000*mon.hp/mon.maxHp) end
    end
    return n
  end
  local mine,theirs=left(b.p.party),left(b.foes)
  return mine>theirs and "win" or mine<theirs and "lose" or "draw"
end

-- ------- choosing what to do

function Duel.forfeit(b)
  b:say(b:msg(15,77))
  b.picks={{label=b:msg(210,31)},{label=b:msg(210,32)}}
  local sure=b:choose("ask",2,2)==1
  b.picks=nil
  return sure and {run=true} or nil
end

local function pack(b,action)
  local source=action.source
  if action.run then return {k="run"} end
  if action.forced then return {k="forced"} end
  if action.shift then return {k="shift"} end
  if action.switch then return {k="switch",i=index(b.p.party,action.switch)} end
  return {k="move",i=action.slot and index(source.moves,action.slot) or 0,turned=action.turned,
    lane=action.target and b.lanes[action.target],own=action.target and b.used[action.target]==true or nil}
end

local function decide(b)
  local queue,reserved,out={},{},{}
  local own=b.format==3 and 1 or #b.allies
  b.choosing=true
  while #queue<own do
    local action=Formation.command(b,#queue+1,reserved)
    if action==false then
      local old=table.remove(queue)
      if old.switch then reserved[old.switch]=nil end
    elseif action then
      queue[#queue+1]=action
      if action.run then break end
    end
  end
  b.choosing=false
  for i,action in ipairs(queue) do out[i]=pack(b,action) end
  front(b)
  return queue,out
end

local function unpackOne(b,said,source,reserved)
  if type(said)~="table" then bad(b) end
  local kind=said.k
  if kind=="run" then return {source=source,run=true} end
  if (kind=="forced")~=(Rules.forced(b,source)~=nil) then bad(b) end
  if kind=="forced" then return {source=source,forced=true} end
  if kind=="shift" then
    if b.format~=2 or b.lanes[source]==2 then bad(b) end
    return {source=source,shift=true}
  end
  if kind=="switch" then
    local mon=whole(said.i,1,#b.foes) and b.foes[said.i]
    if not mon or mon.hp<=0 or index(b.enemies,mon) or reserved[mon] or Rules.trapped(b,source) then bad(b) end
    reserved[mon]=true
    return {source=source,switch=mon}
  end
  if kind~="move" then bad(b) end
  if said.turned~=nil then
    if b.format~=3 or not whole(said.turned,1,#b.enemies) then bad(b) end
    source=b.enemies[said.turned]
    b.enemies[1],b.enemies[said.turned]=source,b.enemies[1]
    if Rules.forced(b,source) then bad(b) end
  end
  local slot=source.moves[said.i]
  if slot and not b:canUse(source,slot) then bad(b) end
  if not slot then
    if said.i~=0 then bad(b) end
    for _,one in ipairs(source.moves) do if b:canUse(source,one) then bad(b) end end
  end
  local choices=Formation.targets(b,source,b:move(slot and slot.id or 165))
  local target
  for _,mon in ipairs(choices) do
    if b.lanes[mon]==said.lane and (index(b.enemies,mon)~=nil)==(said.own==true) then target=mon end
  end
  if b.format==3 then return {source=source,slot=slot} end
  if #choices>0 and not target or #choices==0 and said.lane~=nil then bad(b) end
  return {source=source,slot=slot,target=target}
end

local function read(b,list)
  local queue,reserved={},{}
  local count=b.format==3 and 1 or #b.enemies
  if type(list)~="table" or #list<1 or #list>count then bad(b) end
  local sources={unpack(b.enemies)}
  for i,said in ipairs(list) do queue[i]=unpackOne(b,said,sources[i],reserved) end
  if #queue<count and not queue[#queue].run then bad(b) end
  return queue
end

local function final(b,raw)
  local source=raw.source
  if raw.forced then return Formation.forced(b,source) end
  if raw.shift then return Formation.shift(b,source) end
  if raw.switch then
    local action=Formation.shift(b,source)
    action.shift,action.switch,action.priority=nil,raw.switch,7
    return action
  end
  local target=raw.target
  if b.format==3 then target=Formation.targets(b,source,b:move(raw.slot and raw.slot.id or 165))[1] end
  return order(b,source,target,raw.slot)
end

local function collect(b)
  local mine,said=decide(b)
  local answer=swap(b,{turn=said})
  local theirs=read(b,answer.turn)
  front(b)
  local quits,left=mine[#mine].run,theirs[#theirs].run
  if quits or left then return nil,quits and left and "draw" or quits and "lose" or "win" end
  local queue={}
  for _,list in ipairs(b.duel:seats(mine,theirs)) do
    for _,raw in ipairs(list) do
      local action=final(b,raw)
      action.nth=#queue
      queue[#queue+1]=action
    end
  end
  table.sort(queue,function(a,c)
    if a.priority~=c.priority then return a.priority>c.priority end
    if a.speed~=c.speed then return a.speed>c.speed end
    if a.tie~=c.tie then return a.tie>c.tie end
    return a.nth<c.nth
  end)
  return queue
end

-- ------- a turn

local function pivot(b)
  local mon,forced=Rules.switchRequest(b)
  if not mon or not b.lanes[mon] or mon.hp==0 then return end
  local mine=index(b.allies,mon)~=nil
  local side,team=mine and b.allies or b.enemies,mine and b.p.party or b.foes
  local i=bench(team,side)
  if not i then
    b.sides[mine and 1 or 2].pass=nil
    return
  end
  local coming=team[i]
  if not forced then
    local own=mine and choose(b,{b.lanes[mon]}) or {}
    local said=swap(b,{fill=own}).fill
    coming=mine and team[own[1]] or team[named(b,{b.lanes[mon]},said)[1]]
  end
  send(b,side,b.lanes[mon],coming,nil,forced and "force" or nil)
  Events.faints(b)
end

local function rest(b)
  local hit={}
  local sides=b.duel:seats(b.allies,b.enemies)
  for _,team in ipairs(sides) do
    for i,mon in ipairs(team) do if i==1 or b.format~=3 then hit[#hit+1]=mon end end
  end
  Rules.fieldResidual(b,hit)
  for _,team in ipairs(sides) do
    for i,mon in ipairs(team) do
      if team==b.allies then b.hero=mon else b.foe=mon end
      if i==1 or b.format~=3 then Rules.residual(b,mon) end
      b.stages[mon].protect=nil
      Events.faints(b)
      if mon.hp==0 then b:notify(mon,0,{kind="faint",target=mon}) end
    end
  end
end

local function turn(b)
  local queue,quit=collect(b)
  if not queue then return quit,true end
  Events.turnStarted(b,queue)
  local flinch={}
  for _,action in ipairs(queue) do
    Formation.act(b,action,flinch)
    pivot(b)
    if verdict(b) then break end
  end
  rest(b)
  Events.turnEnded(b)
  local result=verdict(b)
  if result then return result end
  if b.turn>=Duel.turns then return count(b) end
  b.turn=b.turn+1
  Rules.tick(b)
  fill(b,false)
  return verdict(b)
end

local function fight(b)
  b:say(b:msg(15,7,b.class,b.trainer),{kind="challenge"})
  b.allies,b.enemies,b.lanes={},{},{}
  fill(b,true)
  local result,quit
  repeat result,quit=turn(b) until result
  if quit then b:say(b:msg(15,198)) end
  if result=="win" and b.audio then b.audio:play(b.theme.win,true) end
  b:say(b:msg(15,({win=44,lose=46,draw=47})[result],b.class,b.trainer),{kind="victory"})
  local quote=result=="win" and b.opponent.lost or result=="lose" and b.opponent.won
  if quote then b:say(quote,{kind="victory"}) end
  return result
end

-- Answers "win", "lose" or "draw", or why the battle broke off.
function Duel.play(b)
  local runner=coroutine.create(fight)
  local answer=b
  while true do
    local ok,result=coroutine.resume(runner,answer)
    if not ok then
      if type(result)=="table" and result.over then return result.over end
      if type(result)=="table" and result.late then return count(b) end
      error(debug.traceback(runner,tostring(result)),0)
    end
    if coroutine.status(runner)=="dead" then return result end
    answer=coroutine.yield()
  end
end

return Duel
