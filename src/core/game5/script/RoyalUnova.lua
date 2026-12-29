-- Members 78 and 104 own the fare, daily flag, dialogue, warps and item
-- award. Only the ship's live field state belongs to this activity.
local Clock=require("src.core.game5.Clock")
local Royal={}
local interval=45*30
local duration=4*interval

-- IRBO overlay 36 +0x48c, +0x3d8 and +0x52c. Rows contain the field
-- model, dialogue index and (for opponents only) trainer number.
local trainers={
  {52,17,169},{30,21,206},{31,25,205},{11,29,146},{15,34,207},
  {13,38,208},{17,42,209},{44,47,211},{45,52,210},{65,57,543},
}
local long={{52,15},{15,32},{44,45},{45,50},{20,55}}
local short={
  {52,14},{30,19},{30,20},{31,23},{31,24},{11,27},{11,28},{15,31},
  {13,36},{13,37},{17,40},{17,41},{44,44},{45,49},{20,54},
}
local totals={7,4,3,4,5,4,6} -- Sunday first
local function take(pool,i)
  local v=pool[i]
  pool[i]=pool[#pool]
  pool[#pool]=nil
  return v
end

-- +0x2c0 draws a room from the six aft slots, then one on the
-- opposite side. All subsequent draws swap the tail into the hole.
local function rooms()
  local pool,order={},{}
  for i=1,15 do pool[i]=i-1 end
  local function selectRoom(id)
    for i,v in ipairs(pool) do
      if v==id then order[#order+1]=take(pool,i) return end
    end
  end
  local first=math.random(6)
  selectRoom(first+8)
  local side=first<=4 and {4,5,6,7,8,13,14} or {0,1,2,3,9,10,11,12}
  selectRoom(side[math.random(#side)])
  while #pool>0 do order[#order+1]=take(pool,math.random(#pool)) end
  return order
end

local function start(s)
  local p=s.g.player
  assert(s.entry==29 and not p.royal and p.flags[0xac2],"invalid Royal Unova departure")
  local count=totals[Clock.date(p).wday]
  local trip={slots={},stats={0,0,0,0,count,0},ticks=0,horns=0,partial=0,previous=s.previous}
  local order=rooms()
  local nextSlot=1
  local function draw(rows,n,kind)
    local pool={unpack(rows)}
    for _=1,n do
      local row=take(pool,math.random(#pool))
      local id=order[nextSlot]
      nextSlot=nextSlot+1
      trip.slots[id+1]={model=row[1],message=row[2],trainer=row[3],kind=kind}
      if kind==0 then
        local side=(id<4 or id>=9 and id<13) and 1 or 2
        local deck=id<9 and 3 or 4
        trip.stats[side]=trip.stats[side]+1
        trip.stats[deck]=trip.stats[deck]+1
      end
      -- The init hook (entry 27) can run before the session exists.
      s:write(0x4020+id,row[1])
    end
  end
  draw(trainers,count,0)
  draw(long,2,2)
  draw(short,13-count,1)
  p.royal=trip
end

local function clear(p)
  local trip=p.royal
  if not trip then return end
  for i=0,14 do p.vars[0x4020+i]=trip.previous and trip.previous[i] or nil end
  p.royal=nil
end

local function session(s)
  assert(s.member==104 and s.zone.id==52,"unexpected Royal Unova command")
  return assert(s.g.player.royal,"Royal Unova session unavailable")
end

local function query(s)
  local index,kind,part,dest=s:value(),s:word(),s:value(),s:word()
  assert(s.member==104 and index<15,"invalid passenger index")
  local trip=s.g.player.royal
  if not trip and s.entry==27 and kind==4 and dest==0x4020+index then
    -- Overlay 10 +0x114f8 returns model 10 before allocation.
    s.previous=s.previous or {}
    s.previous[index]=s.g.player.vars[dest]
    return s:write(dest,10)
  end
  local slot=session(s).slots[index+1]
  local value
  if kind==4 then value=slot.model
  elseif kind==5 then value=slot.kind
  elseif kind==6 then value=slot.trainer or 0
  elseif kind==7 and part<=1 then value=slot.message+(slot.kind==1 and 0 or part)
  elseif kind==8 then value=slot.won and 1 or 0 end
  s:write(dest,assert(value,"unsupported passenger query"))
end

local function victory(s)
  local index,kind,part,won=s:value(),s:word(),s:word(),s:value()
  local trip=session(s)
  local slot=trip.slots[index+1]
  assert(kind==8 and part==0 and won==1 and slot and slot.kind==0 and
    slot.trainer==s.trainer and s.result=="win" and not slot.won,"invalid cruise battle result")
  slot.won=true
  trip.stats[6]=trip.stats[6]+1
end

-- Overlay 21 +0x407e8. A short conversation can consume at most the
-- remaining time before a horn. A long one sounds that horn in the script.
local function delay(s)
  local trip=session(s)
  local seconds,pending=s:word(),s:word()
  assert(seconds==10 and pending==1 or seconds==45 and pending==0,"invalid cruise delay")
  local boundary=(trip.horns+1)*interval
  trip.ticks=math.min(trip.ticks+seconds*30,boundary-pending)
  if trip.ticks==boundary then trip.horns=trip.horns+1 end
end

local function play(s,id)
  local trip=session(s)
  local view=require("src.core.game5.field.Cruise")
  local ok,elapsed,status=pcall(view.play,s.g,id,trip.ticks)
  if not ok or not elapsed then
    view.release(s.g)
    error(ok and (status or "Royal Unova scene failed") or elapsed)
  end
  if id==1 then
    assert(elapsed>=trip.ticks and elapsed%1==0,"invalid deck timer")
    trip.ticks=elapsed
    trip.horns=math.max(trip.horns,math.floor(elapsed/interval))
    return status==2 and 1 or 0
  end
end

local function timeout(g)
  local zone=g.field:zone(g.player.map)
  local ok,reason=require("src.core.game5.script.Script").run(g,zone,1)
  g.scriptError=reason
  if not ok then
    -- Script.run restores the ship before reporting a failed return.
    -- Leave the attendant available without a per-frame retry loop.
    g.player.royal.returnFailed=true
    g:say(reason)
  end
end

-- Overlay 21 +0x1d0e advances in field control, +0x9ae consumes a
-- pending horn. Expiration invokes entry 1 on the following tick.
function Royal.update(g,dt)
  local p=g.player
  local trip=p.royal
  if not trip then return end
  if p.map~="zone:52" then clear(p) return end
  if g.mode~="field" or g.script or dt<=0 or trip.stopped or trip.returnFailed then return end
  trip.partial=trip.partial+dt*30
  while trip.partial>=1 do
    trip.partial=trip.partial-1
    if trip.ticks>=duration and trip.horns>=4 then
      if g.motion then return end
      g.pending=nil
      g:event(timeout)
      return true
    end
    trip.ticks=trip.ticks+1
    if trip.ticks%interval==0 then
      trip.horns=trip.horns+1
      g.audio:effect(0x6dd)
    end
  end
end

-- Restrict shared opcodes to the two ship scripts. Other uses retain
-- their existing handlers, including the rejection of unknown variants.
local function hook(C,op,member,fn)
  local prior=C[op]
  C[op]=function(s)
    if s.member~=member then return assert(prior,"unsupported command")(s) end
    return fn(s,prior)
  end
end

local function ticket(C)
  hook(C,0x40,78,function(s)
    assert(s:word()==31 and s:word()==1,"unexpected money window")
    s.balance=s.g.player.money
  end)
  hook(C,0x41,78,function(s) s.balance=nil end)
  hook(C,0x42,78,function(s) s.balance=s.g.player.money end)
  hook(C,0xb0,78,function(s)
    local m=assert(s.menu)
    assert(#m==3 and m.dest==0x8023,"unexpected ticket menu")
    local rows={m[1].label,m[2].label,m[3].label}
    local choice=require("src.core.game5.menu.Services").choose(s.g,"$"..s.balance,rows,m.default+1)
    s:write(m.dest,m[choice or 3].value)
    s.menu=nil
  end)
  hook(C,0xfb,78,function(s)
    local dest,fare=s:word(),s:value()
    s:write(dest,s.g.player.money>=fare and 1 or 0)
  end)
  hook(C,0xfa,78,function(s)
    local p,fare=s.g.player,s:value()
    assert(fare==1000 and p.money>=fare and not p.royal,"invalid cruise fare")
    assert(require("src.core.game5.field.Cruise").available(s.g.cart))
    p.money=p.money-fare
  end)
  hook(C,0x25d,78,function(s) s:write(s:word(),s.g.player.cgearActive and 1 or 0) end)
  hook(C,0x25e,78,function(s) s.g.player.cgearActive=false end)
end

function Royal.install(C)
  ticket(C)
  hook(C,0x1a5,104,start)
  hook(C,0x1a6,104,function(s)
    assert(session(s).stopped,"cruise still active")
    clear(s.g.player)
  end)
  hook(C,0x1a7,104,function(s)
    local n=s:word()
    s:write(s:word(),assert(session(s).stats[n+1],"invalid cruise statistic"))
  end)
  hook(C,0x1a8,104,delay)
  hook(C,0x1a9,104,query)
  hook(C,0x1aa,104,victory)
  hook(C,0x1ab,104,function(s)
    assert(s.app and s.entry==28,"unexpected deck scene")
    s:write(s:word(),play(s,1))
  end)
  hook(C,0x1ac,104,function(s) session(s).stopped=true end)
  hook(C,0x154,104,function(s)
    assert(s.app and s.entry==29 and s:value()==2 and s:value()==0,"unexpected departure")
    play(s,2)
  end)
  hook(C,0x06,104,function(s)
    local key=s:word()
    assert(key==0x8025 or key==0x8027 or key==0x802b,"unexpected passenger trace")
    s.lastDebugValue=s:read(key)
  end)
  hook(C,0x8c,104,function(s,blackout)
    clear(s.g.player)
    blackout(s)
  end)
  hook(C,0xc4,104,function(s)
    local zone,x,height,y,dir=s:value(),s:value(),s:value(),s:value(),s:value()
    assert(not s.g.player.royal and s.nextEntry==1 and zone==39 and x==19 and height==0
      and y==16 and dir==2,"unexpected cruise landing")
    local map=s.g.field:mapName(zone)
    s.target=assert(s.g.field:zone(map),"missing cruise pier")
    s.g:place({map=map,x=x,y=y,dir="left"})
  end)
  hook(C,0xb4,78,function(s) C[0x1b1](s) end)
  hook(C,0xb4,104,function(s)
    assert(s.entry==29,"unexpected cruise fade")
    -- Both fades have already waited on 0x1b1.
    if s.g.reveal then require("src.core.game5.Scenes").timed(s.g,"wipe",s.g.reveal.duration) end
  end)
end

return Royal
