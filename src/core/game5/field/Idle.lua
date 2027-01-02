-- People and Pokémon who move by themselves. They look around, turn on the
-- spot, stroll near their home or walk a round. This only runs while the
-- player is free to walk. Their places stay out of the save and the events.
local Trainers=require("src.core.game5.script.Trainers")
local Idle={}

local delta={up={0,-1},down={0,1},left={-1,0},right={1,0}}
local opposite={up="down",down="up",left="right",right="left"}
local names={u="up",d="down",l="left",r="right",n="up",s="down",w="left",e="right"}
local all="udlr"

-- What each movement type does. 0 and 14 to 17 stand still.
local looks={[2]=all,[6]="ul",[7]="ur",[8]="dl",[9]="dr",[10]="udl",[11]="udr",[12]="ulr",[13]="dlr",
  [45]="ud",[46]="lr"}
local strolls={[3]=all,[4]="ud",[5]="lr"}
local spins={[18]="uldr",[19]="urdl"}
-- The sides of a round. The last letter names the column or the row that
-- ends the third side.
local rounds={
  [21]="newsx",[22]="ewsnx",[23]="snewz",[24]="wsnez",[25]="wesnx",[26]="wesnx",[27]="snwez",[28]="esnwz",
  [29]="wnsez",[30]="nsewz",[31]="ewnsx",[32]="sewnx",[33]="enswz",[34]="nswez",[35]="wensx",[36]="swenx",
  [37]="nwsez",[38]="senwz",[39]="wsenx",[40]="enwsx",[41]="neswz",[42]="swnez",[43]="wnesx",[44]="eswnx",
}
-- Field ticks, 30 a second.
local stride=8
local rests={16,32,48,64}

-- Dice of their own, so that nobody's whims change a wild encounter.
local seed=1
function Idle.random(n)
  seed=seed*48271%2147483647
  return seed%n+1
end
local function rest() return rests[Idle.random(4)] end
local function pick(list)
  local i=Idle.random(#list)
  return names[list:sub(i,i)]
end

local function walks(a) return strolls[a.movement] or a.movement==20 or rounds[a.movement] end
local function moves(a)
  return not a.rail and not a.runtime and (looks[a.movement] or spins[a.movement] or walks(a))
end

-- Where an actor is now. a holds the place from the event or from a script,
-- which wins as soon as it changes.
function Idle.at(field,p,a)
  local state=field.idle
  if state==false then
    -- A save is loaded with everyone back home, maybe where the player stands.
    if moves(a) and walks(a) and p.rail==nil and a.x==p.x and a.y==p.y then return end
    return a
  end
  local m=state and state.map==p.map and state.people[a.id]
  if not m then return a end
  if m.base.x~=a.x or m.base.y~=a.y or m.base.dir~=a.dir then
    state.people[a.id]=nil
    return a
  end
  if m.x==a.x and m.y==a.y and m.dir==a.dir then return a end
  local copy={}
  for key,value in pairs(a) do copy[key]=value end
  copy.x,copy.y,copy.dir=m.x,m.y,m.dir
  return copy
end

-- A trainer who came to battle stays where the battle was.
function Idle.stop(field,p,id)
  local state=field.idle
  if state and state.map==p.map then state.still[id]=true end
end

-- The collision grid asks who takes the step. Nobody but the player is on a
-- path or an upper walkway.
local function probe(p,x,y)
  return setmetatable({x=x,y=y},{__index=function(_,key)
    if key~="upper" and key~="rail" then return p[key] end
  end})
end

local function taken(g,x,y)
  local p,m=g.player,g.motion
  return p.x==x and p.y==y or m and p.x+(m.x or 0)==x and p.y+(m.y or 0)==y
end

-- Whether a step is refused, and whether it leads too far from home.
local function blocked(g,m,dir)
  local d=delta[dir]
  local x,y=m.x+d[1],m.y+d[2]
  local far=m.rangeX>=0 and math.abs(x-m.home.x)>m.rangeX
    or m.rangeY>=0 and math.abs(y-m.home.y)>m.rangeY
  if far or taken(g,x,y) then return true,far end
  local kind,_,upper=g.field:tile(probe(g.player,m.x,m.y),x,y)
  return kind~="floor" or upper~=nil,false
end

local function begin(g,a,m,dir)
  m.dir=dir
  if blocked(g,m,dir) then m.wait=stride return end
  local d,field,map=delta[dir],g.field,g.player.map
  m.x,m.y,m.wait=m.x+d[1],m.y+d[2],stride
  field.strides=field.strides or {}
  field.strides[map]=field.strides[map] or {}
  field.strides[map][a.id]={dir=dir,since=g.time}
end

-- Out until the end of the range, and back.
local function sway(g,a,m)
  if m.back and m.x==m.home.x and m.y==m.home.y then m.back=nil end
  local dir=m.back and opposite[m.home.dir] or m.home.dir
  local _,far=blocked(g,m,dir)
  if far then m.back,dir=not m.back or nil,opposite[dir] end
  begin(g,a,m,dir)
end

local function round(g,a,m,sides)
  local x,y,leg=m.x==m.home.x,m.y==m.home.y,m.leg or 0
  local stop=sides:sub(5)
  if leg==2 and (stop=="x" and x or stop=="z" and y) then leg=3 end
  if leg==3 and x and y then leg=0 end
  local dir=names[sides:sub(leg+1,leg+1)]
  local _,far=blocked(g,m,dir)
  if far then
    leg=(leg+1)%4
    dir=names[sides:sub(leg+1,leg+1)]
  end
  m.leg=leg
  begin(g,a,m,dir)
end

local function tick(g,a,m)
  if m.wait>0 then m.wait=m.wait-1 return end
  local kind=a.movement
  if kind==20 then sway(g,a,m)
  elseif rounds[kind] then round(g,a,m,rounds[kind])
  elseif spins[kind] then
    local list=spins[kind]
    local i=list:find(m.dir:sub(1,1),1,true)%4+1
    m.dir,m.wait=names[list:sub(i,i)],23
  else
    m.wait=rest()
    if not m.rested then m.rested=true return end
    if looks[kind] then m.dir=pick(looks[kind]) return end
    m.rested=nil
    begin(g,a,m,pick(strolls[kind]))
  end
end

local function person(g,a)
  local event=g.field:zone(g.player.map).actors[a.id]
  local m={x=a.x,y=a.y,dir=a.dir,base={x=a.x,y=a.y,dir=a.dir},wait=0,home=event,
    rangeX=a.rangeX or -1,rangeY=a.rangeY or -1}
  -- A script can move someone away for good.
  if not event or m.rangeX>=0 and math.abs(a.x-event.x)>m.rangeX
      or m.rangeY>=0 and math.abs(a.y-event.y)>m.rangeY then m.home=m.base end
  if walks(a) and a.x==g.player.x and a.y==g.player.y then
    for _,dir in ipairs({"up","down","left","right"}) do
      local d=delta[dir]
      local free,_,upper=g.field:tile(probe(g.player,a.x,a.y),a.x+d[1],a.y+d[2])
      if free=="floor" and upper==nil and not taken(g,a.x+d[1],a.y+d[2]) then
        m.x,m.y=a.x+d[1],a.y+d[2]
        break
      end
    end
  end
  return m
end

-- Everyone of the map who moves, and where a script last put them.
local function people(g,state)
  local out={}
  for _,a in ipairs(g.field:actors(g.player)) do
    if not a.hidden and moves(a) and not state.still[a.id] and not g.field.solids[a.model] then
      local m=state.people[a.id] or person(g,a)
      state.people[a.id]=m
      out[#out+1]={a,m}
    end
  end
  return out
end

-- Returns an event when a trainer turned or walked until they saw the player.
function Idle.update(g,dt)
  local field,p=g.field,g.player
  if p.rail~=nil or not field.zone or field:pose(p) then return end
  local state=field.idle
  if not state or state.map~=p.map then
    state={map=p.map,people={},still={},time=0}
    field.idle=state
  end
  state.time=state.time+dt*30
  if state.time+1e-6<1 then return end
  local list
  while state.time+1e-6>=1 do
    state.time=math.max(0,state.time-1)
    -- A trainer who sees the player coming stops everybody.
    if g.motion and Trainers.spotted(g) then return end
    list=list or people(g,state)
    local turned
    for _,row in ipairs(list) do
      local a,m=row[1],row[2]
      local x,y,dir=m.x,m.y,m.dir
      tick(g,a,m)
      if m.x~=x or m.y~=y or m.dir~=dir then turned=turned or {} turned[a.id]=true end
    end
    -- Whoever stands still only sees a player who takes a step.
    if turned and not g.motion then
      local seen=Trainers.spotted(g)
      if seen and (turned[seen.id] or seen.partner and turned[seen.partner.id]) then return seen end
    end
  end
end

return Idle
