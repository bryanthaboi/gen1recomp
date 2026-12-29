-- Local single, double and multi trains. Save a level-50 copy of the entrants.
-- Each battle receives another copy so temporary changes never reach a
-- trainer's original party or carry over to the next car.
local Binary=require("src.import.gen5.Binary")
local Inventory=require("src.core.game5.Inventory")
local Recording=require("src.core.game5.battle.Recording")
local Platform=require("src.core.game5.activities.SubwayPlatform")
local Car=require("src.core.game5.activities.SubwayCar")
local Stop=require("src.core.game5.script.SubwayStop")
local Wifi=require("src.core.game5.activities.WifiTrain")
local Subway={}
local sizes={[67]=3,[68]=3,[69]=4,[70]=4,[71]=2,[72]=2,[73]=3}
local qualifying={[68]=67,[70]=69,[72]=71}
local bosses={[67]=307,[68]=308,[69]=309,[70]=310}
-- Overlay 21 +0x021cbe26: the second boss of each pair is Ingo.
local pairsOfBosses={[71]={312,311},[72]={314,313}}
local recorder=465
local WifiDesk=setmetatable({},{__index=function(_,key) return require("src.core.game5.activities.WifiDesk")[key] end})

-- Gear Station rule records a/1/0/5 members 20 and 21 use the same
-- exclusion masks at +10 and +92. Species restrictions cover all forms.
local excluded={}
for _,id in ipairs({150,151,249,250,251,382,383,384,385,386,483,484,487,
    489,490,491,492,493,494,643,644,646,647,648,649}) do excluded[id]=true end

local function restricted(mon)
  return excluded[mon.id] or mon.item==225
end

function Subway.limit(platform)
  if platform==Wifi.platform then return Wifi.cars end
  if sizes[platform] then return qualifying[platform] and 65535 or 21 end
end

-- Single and Double runs saved before draws were replayed hold no seed.
local function unseeded(run) return run.seed==nil and (run.platform==67 or run.platform==69) end

local function copy(t)
  local out={}
  for k,v in pairs(t) do out[k]=type(v)=="table" and copy(v) or v end
  return out
end

local function duplicate(team,mon)
  for _,other in ipairs(team) do
    if other.id==mon.id then return true end
    if mon.item and mon.item~=0 and mon.item==other.item then return true end
  end
  return false
end

Subway.restricted,Subway.duplicate=restricted,duplicate

function Subway.team(data,p,platform,slots)
  if not sizes[platform] or #slots~=sizes[platform] then return nil,"Wrong team size." end
  local team={}
  for _,slot in ipairs(slots) do
    local mon=p.party[slot]
    if not mon or mon.egg then return nil,"Choose a Pokémon from the party." end
    if restricted(mon) then
      return nil,excluded[mon.id] and "That species cannot enter." or "Remove the held Soul Dew first."
    end
    if duplicate(team,mon) then return nil,"Choose different species and held items." end
    local entry=copy(mon)
    entry.level,entry.exp=50,data:personal(mon.id,mon.form).exp[50]
    entry.maxHp=data:stat(entry,1)
    team[#team+1]=entry
  end
  require("src.core.game5.Party").heal(data,{party=team})
  return team
end

-- The set specifies the trained stats, not separate point values. Divide
-- the budget evenly among them. An empty mask leaves the set untrained.
local function train(data,mon,mask)
  assert(mask<64,"Bad Subway training mask")
  if mask==0 then return end
  local stats,n={},0
  for i=1,6 do
    stats[i]=mask%2
    n=n+stats[i]
    mask=math.floor(mask/2)
  end
  local amount=math.min(255,math.floor(510/n))
  for i=1,6 do stats[i]=stats[i]*amount end
  mon.evs=stats
  mon.maxHp=data:stat(mon,1)
  mon.hp=mon.maxHp
end

function Subway.trainer(source,id,platform)
  local r=Binary.reader(source.cart:member("a/2/1/5",id))
  -- Bank 184 has the greeting, the line of a winner and that of a loser.
  return {id=id,name=source.text:get(11,id-1),class=r.u16(0),quotes={},party={},
    won=source.text:get(184,3*id-2),lost=source.text:get(184,3*id-1),
    format=sizes[platform]==3 and 0 or 1},r
end

local function named(team,mon)
  for _,other in ipairs(team) do if other.id==mon.id then return true end end
end

-- a/2/1/5 gives the class followed by a list of set IDs. A set contains
-- species, four moves, a training mask, nature, held item and form.
-- Overlay 10 +0x02168924 also keeps clear of the team beside this one,
-- giving up on distinct items after 50 clashes.
local function opponent(g,id,platform,draw,iv,beside)
  local trainer,r=Subway.trainer(g,id,platform)
  local data=g.battle.data
  local count=r.u16(2)
  assert(count<=512 and r.size==4+2*count,"Bad Subway roster")
  beside=beside or {}
  local pool={}
  for i=1,count do pool[i]=r.u16(2+2*i) end
  local clashes={}
  while #pool>0 and #trainer.party<sizes[platform] do
    local set=table.remove(pool,draw(#pool))
    local row=Binary.reader(g.cart:member("a/2/1/4",set))
    assert(row.size==16,"Bad Subway set")
    local mon=data:mon(row.u16(0),50,iv,row.u16(14))
    mon.nature,mon.item=row.u8(11),row.u16(12)
    train(data,mon,row.u8(10))
    mon.moves={}
    for i=1,4 do
      local move=row.u16(i*2)
      if move~=0 then mon.moves[#mon.moves+1]={id=move,pp=data:move(move).pp} end
    end
    assert(data:valid(mon),"Bad Subway team member")
    if not duplicate(trainer.party,mon) and not duplicate(beside,mon) then trainer.party[#trainer.party+1]=mon
    else clashes[#clashes+1]=mon end
  end
  for _,mon in ipairs(clashes) do
    if #trainer.party==sizes[platform] then break end
    if not named(trainer.party,mon) and not named(beside,mon) then trainer.party[#trainer.party+1]=mon end
  end
  assert(#trainer.party==sizes[platform],"Incomplete Subway team")
  return trainer
end

-- Overlay 21 +0x43e90 selects six opponents and a separate last car.
-- +0x534e4 and +0x534f4 are zero-based. Trainer archive member 0 is
-- reserved. From set five onward both draws use trainers 201..300.
local ordinaryPools={{1,50,51,70},{31,70,71,90},{51,110}}
local superPools={{111,160,161,180},{141,180,181,200},
  {161,200,201,220},{181,220,221,240},{201,300,201,300}}

-- Those of a Wi-Fi Train that not enough players have boarded.
function Subway.pool(rank)
  return ordinaryPools[rank] or superPools[math.min(rank-#ordinaryPools,#superPools)]
end

-- Overlay 10 +0x136dc, indexed by the zero-based trainer number.
local function potential(id)
  return id<=50 and 3 or id<=70 and 6 or id<=90 and 9 or id<=110 and 12 or id<=160 and 15
    or id<=180 and 18 or id<=200 and 21 or 31
end

local function nextOpponent(g,run)
  -- Keep the local draw reproducible after Rest or an interrupted fight.
  -- Replay at most seven picks, without changing the battle RNG.
  local seed=run.seed
  local function draw(count)
    seed=seed*48271%2147483647
    return seed%count+1
  end
  local group=math.floor(run.wins/7)+1
  local pools=qualifying[run.platform] and superPools or ordinaryPools
  local pool=pools[math.min(group,#pools)]
  local pair=pairsOfBosses[run.platform]
  local finale=qualifying[run.platform] and 7 or 3
  local seen,ids={}
  for car=1,run.wins%7+1 do
    ids={}
    if car==7 and group==finale then ids=pair or {bosses[run.platform]} end
    while #ids<(pair and 2 or 1) do
      local start=car==7 and 3 or 1
      local choices={}
      for i=pool[start],pool[start+1] do
        if not seen[i] then choices[#choices+1]=i end
      end
      local id=choices[draw(#choices)]
      ids[#ids+1],seen[id]=id,true
    end
  end
  local trainer=opponent(g,ids[1],run.platform,draw,potential(ids[1]))
  if pair then
    trainer.second=opponent(g,ids[2],run.platform,draw,potential(ids[2]),trainer.party)
  end
  trainer.car=run.wins+1
  return trainer
end

function Subway.opponent(g,id,platform,draw)
  return opponent(g,id,platform,draw,potential(id))
end

local missing="Missing or damaged Battle Subway data. Please re-import Black."
function Subway.next(g,run)
  if run.platform==Wifi.platform then
    local ok,result=pcall(Wifi.next,g,require("src.core.game5.activities.MusicalRecords").state(g.player),run)
    if not ok then return nil,missing end
    return result
  end
  if unseeded(run) then run.seed=math.random(1,2147483646) end
  local ok,result=pcall(nextOpponent,g,run)
  if not ok then return nil,missing end
  return result
end

-- Overlay 21 +0x021c9934: Hilda partners a boy and Hilbert a girl.
-- Style 1 is attack, 2 defense and 3 balance.
function Subway.partner(g,team,style)
  local id=(g.player.gender=="girl" and 300 or 303)+style
  local ok,result=pcall(opponent,g,id,71,math.random,potential(id),team)
  if not ok then return nil,missing end
  return {id=id,party=result.party}
end

function Subway.car(g,state,trainer)
  local run=assert(state.run)
  local super=qualifying[run.platform]
  if trainer.car~=run.wins+1 then return "stop" end
  if run.platform==Wifi.platform then return Wifi.car(g,state,trainer) end
  local party=g.player.party
  g.player.party=copy(run.team)
  local options={facilityTrainer=trainer,facilityPartner=trainer.second}
  if run.partner then
    options.allyTrainer=Subway.trainer(g,run.partner.id,run.platform)
    options.allyTrainer.party=copy(run.partner.party)
  end
  options.tape=Recording.start(g.player,run.platform,run.wins+1,options)
  local ok,result=pcall(g.fight,g,"trainer",options)
  g.player.party=party
  if not ok then error(result) end
  g.lastBattle=options.tape.done
  if result=="lose" then state.run=nil return "lose" end
  if result~="win" then return "stop" end
  run.wins=run.wins+1
  state.best[run.platform]=math.max(state.best[run.platform] or 0,run.wins)
  if run.wins==Subway.limit(run.platform) then state.run=nil end
  if run.wins%7~=0 then return "win" end
  local award=run.wins==21 and 10 or 3
  if super then
    -- Overlay 21 +0x41f54 overrides the set payout (+0x52ddc) once
    -- for the boss. The challenge continues after the seventh set.
    award=run.wins==49 and 30 or math.min(10,4+run.wins/7)
  end
  run.seed=math.random(1,2147483646)
  award=math.min(9999-state.points,award)
  state.points=state.points+award
  return "set",award
end

local function save(g,rollback)
  if Car.outside(g,function() return require("src.core.game5.Lifecycle").write(g) end) then return true end
  rollback()
  g:say("Could not save your challenge.")
  return false
end

local function choose(g,title,options)
  return require("src.core.game5.menu.Services").choose(g,title,options)
end

-- The banks print a name in slot 0100 and numbers in slots 02xx.
local function fill(g,text,...)
  local values={...}
  return (text:gsub("{be01:0}\n?","\f"):gsub("{be00:0}",""):gsub("\f$","")
    :gsub("{0100:0}",function() return g.player.name end)
    :gsub("{02%x%x:(%d+)}",function(n) return tostring(values[tonumber(n)+1]) end))
end
local function line(g,bank,id,...) return fill(g,g.text:get(bank,id,true),...) end

-- Hilda or Hilbert asks what to focus on.
function Subway.ask(g,team,question)
  local other=g.player.gender=="girl" and 0 or 1
  if question then g:say(line(g,9,question+other)) end
  local style=choose(g,g.text:get(11,302+other*3-1),{line(g,9,71),line(g,9,72),line(g,9,73)})
  if not style then return g:say(line(g,9,80+other)) end
  local partner,err=Subway.partner(g,team,style)
  if not partner then return g:say(err) end
  g:say(line(g,9,73+style+other*3))
  return partner
end

-- Bank 9 holds the platform's lines. Each pair is Hilbert's, then Hilda's.
local function meet(g,state,team)
  local other=g.player.gender=="girl" and 0 or 1
  Platform.approach(g)
  g:say(line(g,9,(state.met and 67 or 65)+other))
  g:say(line(g,9,69+other))
  local partner=Subway.ask(g,team)
  if not partner then return Platform.clear(g) end
  Platform.turnBack(g)
  return partner
end

-- One Battle Video is kept, as on the cartridge. Bank 80 asks before an
-- older one is replaced.
local function record(g,state)
  if not g.lastBattle then return g:say(g.text:get(19,15)) end
  if state.video and not g:ask(line(g,80,8)) then return end
  local old=state.video
  state.video=g.lastBattle
  if save(g,function() state.video=old end) then
    g.lastBattle=nil
    g:say(line(g,80,13))
  end
end

local function offerRecord(g,state)
  if g.lastBattle and Inventory.count(g.player,recorder)>0 and g:ask(line(g,80,14)) then record(g,state) end
end

local function retire(g,state)
  local run,wifi=state.run,state.wifi
  if run.platform==Wifi.platform then Wifi.over(state,run) else state.run=nil end
  save(g,function() state.run,state.wifi=run,wifi end)
end

-- The menu between cars (+0xd48). Returns true to go on to the next one.
local function between(g,state)
  while true do
    g:say(line(g,80,0,state.run.wins,state.run.wins+1))
    local rows,acts={line(g,80,1)},{"continue"}
    if g.lastBattle and Inventory.count(g.player,recorder)>0 then
      rows[2],acts[2]=line(g,80,2),"record"
    end
    rows[#rows+1],acts[#acts+1]=line(g,80,3),"rest"
    rows[#rows+1],acts[#acts+1]=line(g,80,4),"retire"
    local act=acts[choose(g,"Streak  "..state.run.wins,rows)]
    if act=="continue" then return true end
    if act=="record" then record(g,state)
    elseif act=="retire" then
      if g:ask(line(g,80,5)) then
        retire(g,state)
        return
      end
    else return end
  end
end

-- +0x2860.
local function farewell(g)
  g:say(line(g,9,46))
  Platform.aside(g)
end

local function home(g,run,back)
  Platform.leave(g,run.partner,function() g:say(line(g,9,g.player.gender=="girl" and 95 or 96)) end,back)
  local state=require("src.core.game5.activities.MusicalRecords").state(g.player)
  if state.run then g:say(line(g,9,43))
  elseif run.platform==Wifi.platform then WifiDesk.after(g,state,run) end
  farewell(g)
end

-- Fights car after car until the train stops after seven wins, the
-- challenge ends or the player rests.
local function ride(g,state,platform,trainer,back)
  local run=state.run
  Car.enter(g,run,trainer,back)
  while true do
    Car.challenge(g,trainer)
    g.lastBattle=nil
    local wins,seed,best,bp=run.wins,run.seed,state.best[platform],state.points
    local wifi,tally=state.wifi,run.tally
    local result,points=Subway.car(g,state,trainer)
    if result=="stop" then return home(g,run) end
    if not save(g,function()
      state.run,run.wins,run.seed,state.best[platform],state.points=run,wins,seed,best,bp
      state.wifi,run.tally=wifi,tally
    end) then return home(g,run) end
    if result=="lose" then
      offerRecord(g,state)
      return home(g,run)
    end
    if points then
      offerRecord(g,state)
      Car.leave(g)
      local boss=run.wins==(qualifying[platform] and 49 or 21)
      local stop={platform=platform,wins=run.wins,points=points,boss=boss or nil,
        scored=run.scored,promoted=run.promoted or nil}
      if Stop.arrive(g,stop) then return end
      return Platform.clear(g)
    end
    Car.pass(g)
    if not between(g,state) then return home(g,run) end
    local err
    trainer,err=Subway.next(g,run)
    if not trainer then
      g:say(err)
      return home(g,run)
    end
    Car.proceed(g,run,trainer)
  end
end

-- The attendant at the stop leads on to the next seven cars or back.
function Subway.resume(g,platform)
  local state=require("src.core.game5.activities.MusicalRecords").state(g.player)
  local trainer,err=Subway.next(g,state.run)
  if trainer then return ride(g,state,platform,trainer,true) end
  g:say(err)
  Subway.home(g,platform)
end

function Subway.home(g,platform)
  home(g,{partner=pairsOfBosses[platform]~=nil},platform)
end

function Subway.pick(g,n)
  return require("src.core.game5.menu.Entry").pick(g,n,function(mon) return mon.egg or restricted(mon) end)
end

-- Bank 10 lines 10 to 12, by how many Pokémon the train takes.
local short={[2]=12,[3]=10,[4]=11}
local function ready(g,platform)
  local n,party=sizes[platform],g.player.party
  local function fits(slots,from)
    if #slots==n then return Subway.team(g.battle.data,g.player,platform,slots)~=nil end
    for i=from,#party do
      slots[#slots+1]=i
      if fits(slots,i+1) then return true end
      slots[#slots]=nil
    end
    return false
  end
  return fits({},1)
end

-- +0x16d3: back to the platform where the challenge stopped.
local function guide(g,platform)
  local p=g.player
  g:say(line(g,9,42))
  if p.map=="zone:"..platform then return end
  local Scenes=require("src.core.game5.Scenes")
  Scenes.cover(g,"field",8)
  g:place({map="zone:"..platform,x=p.x,y=p.y,dir=p.dir})
  Scenes.reveal(g,8)
end

-- Member 882 +0x18d3 picks the welcome in bank 9, +0x1b1e the question,
-- +0x1c09 the two pages about the train and +0x1d6c the call to board.
local lines={
  [67]={welcome=1,info=13,ask=21,go=32},[69]={welcome=2,info=15,ask=22,go=33},
  [71]={welcome=3,info=17,ask=23,go=34},[73]={early=100},
  [68]={welcome=5,info=13,ask=25,go=36,locked=92,early=97},
  [70]={welcome=7,info=15,ask=26,go=37,locked=93,early=98},
  [72]={welcome=9,info=17,ask=27,go=38,locked=94,early=99},
}

-- +0x18d3 and +0x069b.
local function welcome(g,state,platform)
  local own=lines[platform]
  if own.early and not g.player.flags[0x960] then return g:say(line(g,9,own.early)) end
  local required=qualifying[platform]
  if required and state.best[required]~=21 then return g:say(line(g,9,own.locked)) end
  g:say(line(g,9,own.welcome))
  while true do
    g:say(line(g,9,own.ask))
    local act=choose(g,"",{line(g,9,47),line(g,9,48),line(g,9,49)})
    if act~=2 then return act==1 end
    g:say(line(g,9,own.info))
    g:say(line(g,9,own.info+1))
  end
end

function Subway.board(g,state,platform)
  state.stop=nil
  local run=state.run
  local scored
  if run then
    if not g:ask(line(g,9,40)) then
      if g:ask(line(g,80,5)) then
        retire(g,state)
        platform=run.platform
        if platform==Wifi.platform and not state.run then WifiDesk.after(g,state,run) end
      end
      return farewell(g)
    end
    platform=run.platform
    guide(g,platform)
  else
    if platform==Wifi.platform then
      if not g.player.flags[0x960] then return g:say(line(g,9,lines[platform].early)) end
      scored=WifiDesk.welcome(g,state)
      if scored==nil then return farewell(g) end
    elseif not welcome(g,state,platform) then return farewell(g) end
    local n=sizes[platform]
    if not ready(g,platform) then return g:say(line(g,10,short[n])) end
    g:say(line(g,9,31))
    local slots=Subway.pick(g,n)
    if not slots then return farewell(g) end
    local team=Subway.team(g.battle.data,g.player,platform,slots)
    if not team then return g:say(line(g,10,short[n])) end
    if scored and not WifiDesk.enter(g,state) then return farewell(g) end
    run={platform=platform,team=team,wins=0}
    run.seed=math.random(1,2147483646)
    if scored~=nil then run.scored,run.tally=scored or nil,{turns=0,fainted=0,damage=0} end
    if pairsOfBosses[platform] then
      run.partner=meet(g,state,team)
      if not run.partner then return farewell(g) end
    end
  end
  local trainer,err=Subway.next(g,run)
  if not trainer then
    Platform.clear(g)
    return g:say(err)
  end
  if not state.run and scored~=nil then
    local act=WifiDesk.ready(g)
    state.run=run
    if not save(g,function() state.run=nil end) then return end
    if act=="rest" then return farewell(g) end
  elseif not state.run then
    local met=state.met
    local saved=require("src.core.game5.SaveWindow").ask(g,function()
      state.run,state.met=run,run.partner and true or met
      return save(g,function() state.run,state.met=nil,met end)
    end)
    if saved==nil then
      Platform.clear(g)
      return farewell(g)
    elseif not saved then return Platform.clear(g) end
    g:say(line(g,9,lines[platform].go))
  else
    if run.partner then
      Platform.approach(g)
      Platform.turnBack(g)
    end
  end
  Platform.board(g,run.partner)
  ride(g,state,platform,trainer)
end

function Subway.valid(state,battle)
  if not Wifi.valid(state,battle) then return false end
  for id,required in pairs(qualifying) do
    if state.best[id]~=nil and state.best[required]~=21 then return false end
  end
  local run=state.run
  if not run then return run==nil end
  if type(run)~="table" or not sizes[run.platform] or type(run.team)~="table"
    or #run.team~=sizes[run.platform] or type(run.wins)~="number"
    or run.wins%1~=0 or run.wins<0 or run.wins>=Subway.limit(run.platform) then return false end
  local required=qualifying[run.platform]
  if required and state.best[required]~=21 then return false end
  local wifi=run.platform==Wifi.platform
  if wifi and not Wifi.riding(state,run) then return false end
  if not unseeded(run) and (not wifi and (state.best[run.platform] or 0)<run.wins
    or type(run.seed)~="number" or run.seed%1~=0 or run.seed<1 or run.seed>=2147483647) then return false end
  local seen={}
  for slot in pairs(run.team) do
    if type(slot)~="number" or slot%1~=0 or slot<1 or slot>#run.team then return false end
  end
  for i=1,#run.team do
    local mon=run.team[i]
    -- Older ordinary runs were admitted before the exclusion masks were
    -- enforced. Keep their saved copies playable until loss or retirement.
    if not battle:valid(mon) or mon.egg or mon.level~=50 or required and restricted(mon)
      or duplicate(seen,mon) then return false end
    seen[#seen+1]=mon
  end
  local partner=run.partner
  if not pairsOfBosses[run.platform] then return partner==nil end
  if type(partner)~="table" or type(partner.id)~="number" or partner.id%1~=0 or partner.id<301 or partner.id>306
    or type(partner.party)~="table" or #partner.party~=sizes[run.platform] then return false end
  for slot in pairs(partner.party) do
    if type(slot)~="number" or slot%1~=0 or slot<1 or slot>#partner.party then return false end
  end
  for _,mon in ipairs(partner.party) do
    if not battle:valid(mon) or mon.level~=50 or named(seen,mon) then return false end
    seen[#seen+1]=mon
  end
  return true
end

Subway.line,Subway.fill=line,fill
return Subway
