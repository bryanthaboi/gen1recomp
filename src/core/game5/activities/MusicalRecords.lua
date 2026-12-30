-- The Prop Case, the last show, its visitors and the framed photo.
local Species = require("src.core.game5.Species")
local Records={}
-- ARM9 +0x6544 puts these zero-based Prop ids in a new Prop Case.
local starters={48,70,83,75,0,1,10,28,8,59,63,66,16,89,76}
-- Overlay 10 +0x1adb4. The first total reached leaves 10 to 1 visitors.
local totals={12000,8000,5500,3500,2000,1000,500,250,100,0}
-- Overlay 10 +0x1adc8, one row of 40 gifts per show.
local gifts={
  {25,26,75,33,39,40,41,42,43,44,45,48,49,50,60,64,70,71,72,81,83,85,94,0,1,2,3,4,5,8,13,14,18,36,37,16,17,20,21,32},
  {0,1,2,3,4,5,6,7,9,10,11,12,15,19,22,27,28,31,47,73,74,23,79,97,25,26,45,33,39,40,8,13,14,18,36,37,16,17,20,21},
  {8,13,14,18,36,37,38,56,57,58,59,61,62,63,65,66,68,69,77,78,91,25,26,45,33,39,40,0,1,2,3,4,5,16,17,20,21,23,29,30},
  {16,17,20,21,32,29,30,34,35,46,51,52,53,54,76,80,86,87,88,89,90,92,93,25,26,45,33,39,40,0,1,2,3,4,5,8,13,14,18,69},
}
local starter={}
for _,id in ipairs(starters) do starter[id]=true end

local function integer(n,low,high)
  return type(n)=="number" and n%1==0 and n>=low and n<=high
end

function Records.state(p)
  p.services=p.services or {visited={},claimed={},care={},objects={}}
  local s=p.services
  s.activities=s.activities or {points=0,best={},shows={}}
  return s.activities
end

function Records.owns(state,id)
  if starter[id] then return true end
  for _,gained in ipairs(state and state.props or {}) do
    if gained==id then return true end
  end
  return false
end

function Records.add(state,id)
  assert(integer(id,0,99),"invalid Prop")
  if Records.owns(state,id) then return false end
  state.props=state.props or {}
  table.insert(state.props,id)
  state.newProps=state.newProps or {}
  table.insert(state.newProps,id)
  return true
end

-- ARM9 +0xa680. The Dress Up screen clears every mark, ARM9 +0xa6f8.
function Records.isNew(state,id)
  if starter[id] then return not state.outfit end
  for _,own in ipairs(state.newProps or {}) do if own==id then return true end end
  return false
end

-- Overlay 133 +0x35d8 keeps up to eight worn Props with their slots and
-- angles.
function Records.dressed(state,rows) state.outfit,state.newProps=rows,nil end

function Records.owned(state)
  local list={}
  for id=0,99 do if Records.owns(state,id) then list[#list+1]=id end end
  return list
end

-- Overlay 10 +0x13d0. The visitors depend on the total before the show
-- plus the player's own score. All of them share the show's main style.
local function visitors(state,show,program,total,score,roll)
  local count=0
  for i,needed in ipairs(totals) do
    if total>=needed then count=11-i break end
  end
  local pool={}
  for _,id in ipairs(gifts[show]) do
    if not Records.owns(state,id) then pool[#pool+1]=id end
  end
  local kind=0
  for style=1,3 do
    if program:byte(style+2)>program:byte(kind+2) then kind=style end
  end
  local places,fans={},{}
  for i=1,10 do places[i],fans[i]=i,{type=4,gift=false,prop=0} end
  for _=1,10 do
    for i=1,10 do
      local j=1+roll(10)
      places[i],places[j]=places[j],places[i]
    end
  end
  for i=1,count do
    local fan=fans[places[i]]
    fan.type=kind
    if roll(100)<score and #pool>0 then
      fan.gift,fan.prop=true,table.remove(pool,1+roll(#pool))
    end
  end
  return fans
end

function Records.finish(state,stage,result,program,roll)
  local score=result.scores[result.player]
  state.fans=visitors(state,stage.show,program,stage.total+score,score,roll)
  local best,worn=0,{0,0,0,0}
  for i=0,3 do best=math.max(best,result.scores[i]) end
  for _,prop in pairs(stage.actors[stage.player].props) do
    worn[prop.style+1]=worn[prop.style+1]+1
  end
  state.stagings=math.min(65535,(state.stagings or 0)+1)
  state.wins=math.min(65535,(state.wins or 0)+(score==best and 1 or 0))
  state.score,state.worn=score,worn
end

function Records.fan(state,index)
  return state and state.fans and state.fans[index+1] or {type=4,gift=false,prop=0}
end

function Records.styled(state)
  for _,n in ipairs(state and state.worn or {}) do if n>0 then return true end end
  return false
end

-- Overlay 10 +0x887c describes the last outfit's strongest, second and
-- weakest styles with bank 75 words. 8 and 9 stand for a tie.
function Records.summary(state)
  local order,count={0,1,2,3},{}
  for i=0,3 do count[i]=state.worn and state.worn[i+1] or 0 end
  for last=3,1,-1 do
    for i=1,last do
      if count[order[i]]<count[order[i+1]] then order[i],order[i+1]=order[i+1],order[i] end
    end
  end
  local a,b,c,d=count[order[1]],count[order[2]],count[order[3]],count[order[4]]
  local level=a==b and a==c
  return level and 9 or order[1]+4,
    (level or b==c) and 8 or order[2]+4,
    (b==d and order[2] or c==d and order[3] or order[4])+4
end

-- Overlay 10 +0xfbc. Every performer with the top score is raised.
function Records.photo(stage,result,date)
  local best=0
  for i=0,3 do best=math.max(best,result.scores[i]) end
  local photo={show=stage.show,year=date.year,month=date.month,day=date.day,cast={}}
  for i=0,3 do
    local actor=stage.actors[i]
    local own=i==stage.player and stage.mon or actor.mon
    local worn={}
    for slot=0,8 do
      local own=actor.props[slot]
      if own then worn[#worn+1]={slot=slot,id=own.id,angle=own.angle} end
    end
    photo.cast[i+1]={id=actor.species,form=own and own.form or 0,gender=own and own.gender or nil,
      shiny=own and own.shiny==true or nil,top=result.scores[i]==best,worn=worn}
  end
  return photo
end

local function props(list,limit)
  if type(list)~="table" then return false end
  local seen,count={},0
  for i,id in pairs(list) do
    count=count+1
    if not integer(i,1,limit) or not integer(id,0,99) or seen[id] then return false end
    seen[id]=true
  end
  return count==#list
end

local function photograph(photo)
  if type(photo)~="table" or not integer(photo.show,1,4) or not integer(photo.year,1970,9999)
    or not integer(photo.month,1,12) or not integer(photo.day,1,31)
    or type(photo.cast)~="table" or #photo.cast~=4 then return false end
  for _,actor in ipairs(photo.cast) do
    if type(actor)~="table" or not Species.stored(actor.id) or not integer(actor.form,0,63)
      or actor.gender~=nil and not integer(actor.gender,0,2)
      or actor.shiny~=nil and type(actor.shiny)~="boolean"
      or type(actor.top)~="boolean" or type(actor.worn)~="table" or #actor.worn>9 then return false end
    local used={}
    for _,own in ipairs(actor.worn) do
      if type(own)~="table" or not integer(own.slot,0,8) or not integer(own.id,0,99)
        or own.angle~=nil and not integer(own.angle,-2730,2730) or used[own.slot] then return false end
      used[own.slot]=true
    end
  end
  return true
end

function Records.valid(state)
  if state.props~=nil and not props(state.props,100) then return false end
  for _,id in ipairs(state.props or {}) do if starter[id] then return false end end
  if state.newProps~=nil then
    if not props(state.newProps,100) then return false end
    for _,id in ipairs(state.newProps) do if starter[id] or not Records.owns(state,id) then return false end end
  end
  if state.outfit~=nil then
    if type(state.outfit)~="table" or #state.outfit>8 then return false end
    local slots,used={},{}
    for i,own in pairs(state.outfit) do
      if not integer(i,1,#state.outfit) or type(own)~="table" or not integer(own.slot,0,8) or slots[own.slot]
        or not integer(own.id,0,99) or used[own.id] or not Records.owns(state,own.id)
        or not integer(own.angle,-2730,2730) then return false end
      slots[own.slot],used[own.id]=true,true
    end
  end
  if state.stagings~=nil and not integer(state.stagings,0,65535)
    or state.wins~=nil and not integer(state.wins,0,state.stagings or 0)
    or state.score~=nil and not integer(state.score,0,255) then return false end
  if state.worn~=nil then
    if type(state.worn)~="table" or #state.worn~=4 then return false end
    for i=1,4 do if not integer(state.worn[i],0,9) then return false end end
  end
  if state.fans~=nil then
    if type(state.fans)~="table" or #state.fans~=10 then return false end
    for _,fan in ipairs(state.fans) do
      if type(fan)~="table" or not integer(fan.type,0,4) or type(fan.gift)~="boolean"
        or not integer(fan.prop,0,99) then return false end
    end
  end
  return state.photo==nil or photograph(state.photo)
end

-- Overlay 10 +0x8674, script command 0x16a. The answers are the words,
-- plain line and gift line of the visitor in this place.
local crowd={[0]=24,15,45,12,0}
function Records.visitor(state,index,query)
  local fan=Records.fan(state,index)
  if query==0 then return crowd[fan.type] end
  if query==1 then return 5+index end
  if query==2 then return 15+index end
  if query==3 then return fan.gift and 1 or 0 end
  if query==4 then return fan.prop end
  error("unsupported visitor query "..query)
end

-- Common scripts 10446 to 10455 belong to the ten places in the lobby.
function Records.present(p,actor)
  if p.map~="zone:77" or actor.script<10446 or actor.script>10455 then return true end
  return Records.fan(p.services and p.services.activities,actor.script-10446).type~=4
end

return Records
