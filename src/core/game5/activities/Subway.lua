-- Local single and double trains. Save a level-50 copy of the entrants.
-- Each battle receives another copy so temporary changes never reach a
-- trainer's original party or carry over to the next car.
local Binary=require("src.import.gen5.Binary")
local Inventory=require("src.core.game5.Inventory")
local Subway={}
local sizes={[67]=3,[69]=4}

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

function Subway.team(data,p,platform,slots)
  if not sizes[platform] or #slots~=sizes[platform] then return nil,"Wrong team size." end
  local team={}
  for _,slot in ipairs(slots) do
    local mon=p.party[slot]
    if not mon or mon.egg then return nil,"Choose a Pokémon from the party." end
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

-- a/2/1/5 gives the class followed by a list of set IDs. A set contains
-- species, four moves, a training mask, nature, held item and form.
local function opponent(g,id,platform)
  local r=Binary.reader(g.cart:member("a/2/1/5",id))
  local data=g.battle.data
  local count=r.u16(2)
  assert(count<=512 and r.size==4+2*count,"Bad Subway roster")
  local trainer={id=id,name=g.text:get(11,id-1),class=r.u16(0),quotes={},party={},
    format=platform==67 and 0 or 1}
  local pool={}
  for i=1,count do pool[i]=r.u16(2+2*i) end
  while #pool>0 and #trainer.party<sizes[platform] do
    local set=table.remove(pool,math.random(#pool))
    local row=Binary.reader(g.cart:member("a/2/1/4",set))
    assert(row.size==16,"Bad Subway set")
    local mon=data:mon(row.u16(0),50,nil,row.u16(14))
    mon.nature,mon.item=row.u8(11),row.u16(12)
    train(data,mon,row.u8(10))
    mon.moves={}
    for i=1,4 do
      local move=row.u16(i*2)
      if move~=0 then mon.moves[#mon.moves+1]={id=move,pp=data:move(move).pp} end
    end
    assert(data:valid(mon),"Bad Subway team member")
    if not duplicate(trainer.party,mon) then trainer.party[#trainer.party+1]=mon end
  end
  assert(#trainer.party==sizes[platform],"Incomplete Subway team")
  return trainer
end

function Subway.next(g,run)
  -- The three opening roster groups use sets 1..66, 67..132 and 133..170.
  local id
  if run.wins==20 then id=run.platform==67 and 307 or 309
  elseif run.wins<7 then id=math.random(1,50)
  elseif run.wins<14 then id=math.random(51,70)
  else id=math.random(71,90) end
  local ok,result=pcall(opponent,g,id,run.platform)
  if not ok then return nil,"Missing or damaged Battle Subway data. Please re-import Black." end
  return result
end

function Subway.car(g,state,trainer)
  local run=assert(state.run)
  local party=g.player.party
  g.player.party=copy(run.team)
  local ok,result=pcall(g.fight,g,"trainer",{facilityTrainer=trainer})
  g.player.party=party
  if not ok then error(result) end
  if result=="lose" then state.run=nil return "lose" end
  if result~="win" then return "stop" end
  run.wins=run.wins+1
  state.best[run.platform]=math.max(state.best[run.platform] or 0,run.wins)
  if run.wins%7~=0 then return "win" end
  local award=run.wins==21 and 10 or 3
  state.points=math.min(9999,state.points+award)
  if run.wins==21 then state.run=nil end
  return "set",award
end

local function save(g)
  if require("src.core.game5.Lifecycle").write(g) then return true end
  g:say("Could not save your challenge.")
  return false
end

local function choose(g,title,options)
  return require("src.core.game5.menu.Services").choose(g,title,options)
end

function Subway.board(g,state,platform)
  local run=state.run
  if run then
    if run.platform~=platform then return g:say("Return to your challenge at the other platform.") end
    local action=choose(g,"Streak  "..run.wins,{"Resume","Retire"})
    if not action then return end
    if action==2 then
      if g:ask("End this challenge?") then
        state.run=nil
        if not save(g) then state.run=run end
      end
      return
    end
  else
    local n=sizes[platform]
    if #g.player.party<n then return g:say("Bring "..n.." Pokémon to this platform.") end
    local names,slots={},{}
    for i,mon in ipairs(g.player.party) do names[i]=g.battle:label(mon) end
    for i=1,n do
      local slot=choose(g,"Choose "..i.." of "..n,names)
      if not slot then return end
      slots[i]=slot
    end
    local team,err=Subway.team(g.battle.data,g.player,platform,slots)
    if not team then return g:say(err) end
    run={platform=platform,team=team,wins=0}
  end
  local trainer,err=Subway.next(g,run)
  if not trainer then return g:say(err) end
  if not state.run then
    if not g:ask("Save and board the train?") then return end
    state.run=run
    if not save(g) then state.run=nil return end
  end
  while trainer do
    local result,points=Subway.car(g,state,trainer)
    if result=="stop" then return end
    if result=="lose" then
      g:say("Your winning streak has ended.")
      save(g)
      return
    end
    if points then g:say("You earned "..points.." BP.") end
    if not save(g) or not state.run then return end
    if choose(g,"Streak  "..run.wins,{"Continue","Rest"})~=1 then return end
    trainer,err=Subway.next(g,run)
    if not trainer then return g:say(err) end
  end
end

function Subway.exchange(g,state)
  if state.points<1 then return g:say("You need 1 BP.") end
  if not g:ask("Exchange 1 BP for "..g.text:get(54,46).."?") then return end
  local ok,reason=Inventory.add(g.player,46)
  if not ok then return g:say(reason) end
  state.points=state.points-1
end

function Subway.valid(state,battle)
  local run=state.run
  if not run then return run==nil end
  if type(run)~="table" or not sizes[run.platform] or type(run.team)~="table"
    or #run.team~=sizes[run.platform] or type(run.wins)~="number"
    or run.wins%1~=0 or run.wins<0 or run.wins>=21 then return false end
  local seen={}
  for slot in pairs(run.team) do
    if type(slot)~="number" or slot%1~=0 or slot<1 or slot>#run.team then return false end
  end
  for i=1,#run.team do
    local mon=run.team[i]
    if not battle:valid(mon) or mon.egg or mon.level~=50 or duplicate(seen,mon) then return false end
    seen[#seen+1]=mon
  end
  return true
end

return Subway
