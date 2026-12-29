-- The platform where a Battle Subway train stops after seven wins,
-- zone 76 and member 152 of a/0/5/7.
local Scenes=require("src.core.game5.Scenes")
local Train=require("src.core.game5.field.SubwayTrain")
local Stop={}
local zone=76
local map="zone:"..zone

-- Overlay 21 +0x52e88 pairs the nine kinds of challenge with a zone.
local kinds={[67]=0,[69]=1,[71]=2,[73]=4,[68]=5,[70]=6,[72]=7}
local double={[71]=true,[72]=true}
local super={[68]=true,[70]=true,[72]=true}

local function state(p)
  return p.services and p.services.activities
end

function Stop.state(p)
  local s=state(p)
  return s and s.stop
end

local function integer(n,low,high)
  return type(n)=="number" and n%1==0 and n>=low and n<=high
end

function Stop.valid(s)
  if s.trophies~=nil then
    if type(s.trophies)~="table" then return false end
    for id,won in pairs(s.trophies) do if not kinds[id] or won~=true then return false end end
  end
  local stop=s.stop
  if stop==nil then return true end
  if type(stop)~="table" or not kinds[stop.platform] or not integer(stop.points,0,30) then return false end
  if stop.platform==73 then
    return stop.wins==7 and not stop.boss and s.run==nil
      and (stop.scored==nil or stop.scored==true) and (stop.promoted==nil or stop.promoted==true)
  end
  local advanced=super[stop.platform]
  if not integer(stop.wins,7,advanced and 65535 or 21) or stop.wins%7~=0
      or stop.boss~=(stop.wins==(advanced and 49 or 21) and true or nil)
      or (s.best[stop.platform] or 0)<stop.wins then return false end
  if not advanced and stop.wins==21 then return s.run==nil end
  return type(s.run)=="table" and s.run.platform==stop.platform and s.run.wins==stop.wins
end

-- Overlay 21 +0x52fbc lists 80 passengers: model, sets won, place and
-- gift. +0x43bc8 adds three to the sets won on a Super train. Their lines
-- follow each other in bank 81, with a second one for those with a gift.
local passengers={
  {11,1,71,17},{11,4,62,14},{15,1,66,14},{15,4,50,16},{12,1,23,16},{12,4,41,14},{16,1,35,16},{16,4,40,14},
  {48,1,61,13},{48,2,31,14},{48,4,58,15},{48,9,22,13},{48,15,42,17},{49,2,67,17},{49,4,12,16},{49,8,38,14},
  {49,12,28,16},{72,2,44,15},{72,3,19,16},{72,5,50,16},{72,11,68,14},{28,1,43,14},{28,2,22,14},{28,3,58,15},
  {28,5,61,16},{28,6,21,14,51},{28,8,20,16},{28,12,67,14},{53,3,67,15},{53,4,82,17},{53,6,60,16},
  {53,11,34,15},{68,3,45,14},{68,5,12,15},{68,6,78,15},{68,7,19,16},{68,8,62,14},{68,15,61,17},{68,18,67,15},
  {13,4,32,15},{17,1,55,17},{71,17,59,15},{30,9,69,17},{30,10,81,14},{30,12,49,14},{30,14,63,16},
  {30,46,70,17},{31,7,67,17,50},{31,9,45,15},{31,11,23,16},{31,16,17,16},{31,32,45,15,207},{61,1,83,17},
  {61,2,50,16},{61,5,43,13},{69,3,39,16,51},{69,5,35,16},{69,7,58,15},{69,146,50,14},{32,7,39,14},
  {32,9,62,16},{32,11,53,14},{32,13,59,15},{32,15,55,14},{33,8,57,16},{33,10,39,13},{33,13,60,15},
  {33,16,68,15},{33,24,64,14},{45,3,25,14},{45,5,82,15},{45,8,50,15},{44,3,26,14},{44,6,44,14},{44,7,48,16},
  {44,10,58,16},{52,6,66,14},{52,7,55,13},{52,10,20,16},{52,18,28,14,206},
}
do
  local line=32
  for _,row in ipairs(passengers) do
    row.line,line=line,line+1
    if row[5] then row.after,line=line,line+1 end
  end
end

local facing={[0]="up","down","left","right"}
function Stop.append(field,p,list)
  local stop=Stop.state(p)
  if not stop then return end
  local set=stop.wins/7+(super[stop.platform] and 3 or 0)
  local id=0x80
  for i,row in ipairs(passengers) do
    if row[2]==set then
      list[#list+1]={id=id,kind="actor",model=row[1],texture=field.models[row[1]],script=5,flag=0,lift=0,
        dir=facing[(i-1)%4],x=row[3],y=row[4],passenger=row}
      id=id+1
    end
  end
end

local function passenger(s,id)
  for _,a in ipairs(s.g.field:actors(s.g.player)) do
    if a.id==id and a.passenger then return a.passenger end
  end
  error("missing passenger "..id)
end

-- Riders stay out of sight until movement command 70 shows them.
local function hide(s,id)
  if id==255 then s.g.field.unseen=map return end
  local at=s.g.player
  for _,a in ipairs(s.g.field:actors(at)) do if a.id==id then at=a end end
  Scenes.field(s.g,{script=s.r,commands={{id=id,x=at.x,y=at.y,dir=at.dir,hidden=true}}})
end

local function release(g)
  g.field.unseen=nil
  Train.park(g)
  g.field:clearAnimation()
end

local commands={}
-- +0x42dca, +0x431b0 and +0x431c4.
commands[0x15]=function(s,stop) return kinds[stop.platform] end
commands[0x136]=commands[0x15]
commands[0x138]=function(s,stop) return stop.boss and 1 or 0 end
commands[0x6]=function(s,stop) return math.min(9999,stop.wins) end
commands[0x166]=commands[0x6]
commands[0x139]=function(s,stop) return stop.points end
-- The Wi-Fi Train's rank was settled when the last car was won.
commands[0x6d]=function(_,stop) return stop.scored and 1 or 0 end
commands[0x1c]=function(_,stop) return stop.promoted and 1 or 0 end
commands[0x1b]=function(s) return require("src.core.game5.activities.WifiTrain").rank(state(s.g.player)) end
commands[0x146]=function(s,stop) return super[stop.platform] and 1 or 0 end
-- No other player rides along.
commands[0x14b]=function() return 0 end
commands[0xe]=function(s,stop)
  local won=state(s.g.player).trophies
  return won and won[stop.platform] and 1 or 0
end
commands[0xf]=function(s,stop)
  local activities=state(s.g.player)
  activities.trophies=activities.trophies or {}
  activities.trophies[stop.platform]=true
end
-- +0x42e10: Hilda rides with a boy and Hilbert with a girl.
local function partner(s) return s.g.player.gender=="girl" and 1 or 4 end
commands[0x1f]=partner
commands[0x24]=function(s,stop,id)
  assert(double[stop.platform] and id==2,"unsupported Subway partner")
  s.g.player.vars[0x4020]=partner(s)
end
commands[0xd]=function(s,_,id,hidden)
  assert(hidden==1,"unsupported rider")
  s.riders=s.riders or {}
  s.riders[id]=true
  hide(s,id)
end
commands[0x23]=function(s,_,id,dir)
  for _,a in ipairs(s.g.field:actors(s.g.player)) do
    if a.id==id then return Stop.place(s,id,a.x,0,a.y,dir) end
  end
  error("missing actor "..id)
end
-- +0x4834c and +0x4838c.
commands[0x13]=function(s,_,clip) Train.play(s.g,clip) end
commands[0x14]=function(s,_,hidden) Train.hide(s.g,hidden==1) end
commands[0x1a]=function(s,_,id) return passenger(s,id).line end
commands[0x27]=function(s,_,id) return passenger(s,id)[5] and 1 or 0 end
commands[0x28]=commands[0x1a]
commands[0x29]=function(s,_,id) return passenger(s,id).after end
commands[0x2a]=function(s,_,id) return passenger(s,id)[5] end

-- A stop starts with the same train and its passengers still aboard.
-- Forest.height supplies the fixed platform height during the walks.
commands[0x12]=function(s,stop,line,location)
  assert(line==kinds[stop.platform] and location==1,"wrong train at stop")
  Train.park(s.g)
end
commands[0x149]=function(s) s.g.field.unseen=map end
commands[0x17]=function(s,stop,id)
  assert(id==255 or id==2 and double[stop.platform],"unexpected rider")
  s.riders=s.riders or {}
  s.riders[id]=true
end
commands[0x18]=function(s,_,id)
  assert(s.riders and s.riders[id],"rider already released")
  s.riders[id]=nil
end
commands[0x14d]=function(s) release(s.g) end
commands[0xca]=function(s,stop,phase)
  assert(phase==99 or phase==100,"unexpected platform transfer")
  s.returnPlatform=phase==99 and stop.platform or nil
end

-- The car has already awarded the BP. Keep the resolved streak and its
-- stop in sync before the script writes the save, without paying twice.
commands[0x5]=function(s,stop)
  local saved=state(s.g.player)
  assert(Stop.valid(saved),"invalid Subway result")
  -- The Wi-Fi Train has ranks instead of an ongoing winning streak.
  if stop.platform~=73 then saved.best[stop.platform]=math.max(saved.best[stop.platform] or 0,stop.wins) end
end
-- Member 152 +0x123c defers sending the result. WifiTrain.car already
-- recorded it for the attendant to offer again on the next visit.
commands[0x64]=function(s,stop,defer)
  local wifi=state(s.g.player).wifi
  assert(stop.platform==73 and stop.scored and defer==1 and wifi and wifi.result,"missing Wi-Fi Train result")
  s:write(0x8031,0)
end
local function finished(stop) return stop.platform==73 or stop.boss and not super[stop.platform] end
commands[0x15d]=function(s,stop)
  assert(finished(stop),"unexpected end of line")
  state(s.g.player).run=nil
end
commands[0x141]=function(s,stop)
  assert(s.g.player.vars[0x4133]==(finished(stop) and 3 or 2),"invalid Subway stop")
  assert(Stop.valid(state(s.g.player)),"invalid Subway record")
end
-- The new team is provisional until the partner also accepts.
commands[0x142]=function(s,stop)
  local run=assert(state(s.g.player).run,"missing challenge")
  run.team=assert(s.team,"missing team")
  if double[stop.platform] then run.partner=assert(s.partner,"missing partner") end
end
commands[0x13c]=function(s)
  local saved=state(s.g.player)
  assert(require("src.core.game5.activities.Subway").valid(saved,s.g.battle),"invalid Subway team")
  s.team,s.partner=nil,nil
end

-- Events 10345 to 10347 choose the team for the next seven cars and ask
-- the partner how to fight.
function Stop.choose(s,id)
  if s.zone.id~=zone or id<10344 or id>10347 then return end
  local g=s.g
  if id==10344 then
    require("src.core.game5.activities.WifiDesk").send(g,state(g.player))
    return true
  end
  local Subway=require("src.core.game5.activities.Subway")
  local activities=state(g.player)
  local run=assert(activities.run,"missing challenge")
  local ok
  if id==10345 then ok=Subway.ready(g,run.platform)
  elseif id==10346 then
    g:say(Subway.line(g,9,31))
    local slots=Subway.pick(g,#run.team)
    local team,err
    if slots then
      team,err=Subway.team(g.battle.data,g.player,run.platform,slots)
      if err then g:say(err) end
    end
    if team then s.team,ok=team,true end
  else
    local partner=Subway.ask(g,assert(s.team,"missing team"),103)
    if partner then s.partner,ok=partner,true end
  end
  s:write(0x8010,ok and 1 or 0)
  return true
end

function Stop.transfer(s,id,x,height,y,dir)
  if s.zone.id~=zone then return false end
  local g=s.g
  local p=g.player
  local stop=assert(Stop.state(p),"missing Subway stop")
  local on=id==75 and x==7 and height==0 and y==4 and dir==0
  assert(on or id==s.returnPlatform and id==stop.platform and x==11 and height==0 and y==15 and dir==3,
    "unsupported Subway line")
  -- Members 150 and 882 read these when they load.
  p.vars[0x4130],p.vars[0x4132]=0,0
  s.done=true
  g.afterScript=function()
    state(p).stop=nil
    release(g)
    local Subway=require("src.core.game5.activities.Subway")
    if on then Subway.resume(g,stop.platform) else Subway.home(g,stop.platform) end
  end
  return true
end

function Stop.arrive(g,stop)
  local p=g.player
  state(p).stop=stop
  p.vars[0x4133]=1
  p.flags[615]=true
  g.blackHold=true
  require("src.core.game5.Story").warp(g,{map=map,x=75,y=12,dir="down",swift=true})
  g.blackHold=nil
  if p.map==map then return true end
  state(p).stop=nil
  p.vars[0x4133]=0
  release(g)
end

-- +0x43dc4 numbers the platforms.
local station=66
local platforms={[67]=0,[69]=1,[71]=2,[73]=4,[68]=5,[70]=6,[72]=7}

function Stop.install(C)
  -- Events 10332 and 10333 of member 882 open the attendant's desk here.
  C[0x157]=function(s)
    local g,id=s.g,s.zone.id
    assert(s.member==882 and platforms[id],"unsupported Subway desk")
    local object=s.object
    g.afterScript=function()
      local function board()
        require("src.core.game5.activities.Subway").board(g,require("src.core.game5.activities.MusicalRecords").state(g.player),id)
      end
      require("src.core.game5.menu.Services").converse(g,object and "#"..object.id,board)
    end
    C[0x02](s)
  end
  local move=C[0x6d]
  C[0x6d]=function(s)
    if s.zone.id~=zone or not s.riders then return move(s) end
    local id=s.r.u16(s.pc)
    move(s)
    if s.riders[id] then hide(s,id) end
  end
  local queue=C[0x64]
  C[0x64]=function(s)
    queue(s)
    local field,p,last=s.g.field,s.g.player,#s.moves
    if s.zone.id==zone and s.moves[last].id==255 and field.unseen==map then
      field.unseen=nil
      table.insert(s.moves,last,{id=255,x=p.x,y=p.y,dir=p.dir,hidden=true})
    end
  end
  local other=C[0x15a]
  C[0x15a]=function(s)
    local platform=platforms[s.zone.id]
    if not platform and s.zone.id~=zone and s.zone.id~=station then return other(s) end
    local kind,a,b,dest=s:word(),s:value(),s:value(),s:word()
    if s.zone.id==station then
      -- +0x43016 counts the Wi-Fi Train records downloaded for the monitor.
      assert(kind==0x2b or kind==0x6f,("unsupported facility command 0x%X"):format(kind))
      local saved=state(s.g.player)
      local leaders=saved and saved.wifi and saved.wifi.leaders
      if kind==0x6f then require("src.core.game5.activities.WifiDesk").monitor(s.g,leaders) end
      return s:write(dest,leaders and #leaders.list or 0)
    end
    if platform then
      if kind==0 then return s:write(dest,platform) end
      -- +0x42d96 sets the waiting train, which SubwayTrain draws.
      assert(kind==0x12 and a==platform and b==0,("unsupported facility command 0x%X"):format(kind))
      return Train.park(s.g)
    end
    local command=assert(commands[kind],("unsupported facility command 0x%X"):format(kind))
    local result=command(s,assert(Stop.state(s.g.player),"missing Subway stop"),a,b)
    if result then s:write(dest,result) end
  end
end

return Stop
