-- Passerby Analytics HQ, a/0/5/7 member 84. The cartridge script owns
-- recruitment, the questionnaires, completed flags, promotions and prizes.
local Scenes=require("src.core.game5.Scenes")
local TextClip=require("src.core.TextClip")
local City={}

-- Overlay 10 0x021721bc / 0x021721dc. The answer labels are consecutive
-- in general message bank 0. Answers in a trainer's profile are one-based.
local counts={[0]=2,2,2,2,2,2,2,3,3,3,3,3,4,4,4,4,4,4,4,5,5,5,6,6,6,8,8,11,17,11}
City.counts=counts
local first={[0]=1}
for i=1,29 do first[i]=first[i-1]+counts[i-1] end

-- 0x021723dc: requests 1..23 are timed, 24..46 use the same questions
-- with a target number of people. Each listed question must qualify.
local questions={{0},{8},{29},{1},{26},{25},{2},{7},{28},{3},{5,11},
  {4,6,14},{12,13},{24,20},{20},{21,22},{10},{16,17},{23},{19,9},{18},{27},{15}}
local hours={2,2,4,4,4,4,8,8,8,8,12,12,12,12,16,16,16,16,20,20,20,24,24}
local people={5,5,10,10,10,10,20,20,20,20,30,30,30,30,40,40,40,40,50,50,50,100,100}

local function state(p)
  local services=require("src.core.game5.Services").care(p)
  if not services.survey then services.survey={rank=0,request=0,passed=0,votes={}} end
  return services.survey
end

local function now(p)
  local clock=p.clock or {}
  return math.min(4294967295,math.max(clock.last or 0,os.time()+(clock.offset or 0)))
end

local function whole(n,limit)
  return type(n)=="number" and n%1==0 and n>=0 and n<=limit
end

local function message(text)
  return text==nil or type(text)=="string" and #text>0 and #text<=32 and not text:find("%c")
    and TextClip.scrub(text)==text and select(2,text:gsub("[^\128-\191]",""))<=8
end

local function contacts(list,sent)
  if list==nil then return true end
  if type(list)~="table" then return false end
  for key,value in pairs(list) do
    if type(key)~="string" or #key>64 or sent and not message(value) or not sent and value~=true then return false end
  end
  return true
end

function City.valid(t)
  if type(t)~="table" or not whole(t.rank,5) or not whole(t.request,46)
    or not whole(t.passed,99999) or type(t.votes)~="table"
    or not message(t.greeting) or not message(t.thanks) or not contacts(t.sent,true) or not contacts(t.received)
    or t.hobby~=nil and not whole(t.hobby,8) then return false end
  if t.request==0 then
    if t.started~=nil or t.collected~=nil then return false end
  elseif not whole(t.started,4294967295) or type(t.collected)~="table" then return false
  else
    for q,answered in pairs(t.collected) do
      if not counts[q] or answered~=true or type(t.votes[q])~="table" or not next(t.votes[q]) then return false end
    end
  end
  for q,votes in pairs(t.votes) do
    if not counts[q] or type(votes)~="table" then return false end
    for key,answer in pairs(votes) do
      if type(key)~="string" or #key>64 or not whole(answer,counts[q]) or answer==0 then return false end
    end
  end
  return true
end

local function answerFor(other,q)
  if q==0 then return other.version=="white" and 2 or 1 end
  if q==1 then return other.gender=="girl" and 2 or 1 end
  if q==8 then return ({[498]=1,[501]=2,[495]=3})[other.starter] end
  if q==29 then return math.min(11,1+math.floor(other.playtime/36000)) end
  local s=other.services
  return s and s.answers and s.answers[tostring(q)]
end

local function trainer(p) return p.key or p.trainerId.."/"..p.name end

-- A thank-you stays on the sender's own card. The other trainer picks
-- it up on opening that saved card, once per pair of local trainers.
function City.thank(g,card)
  local t=g.player.services and g.player.services.survey
  if not t or t.rank==0 or not card then return end
  t.sent=t.sent or {}
  if t.sent[card.key] then return end
  t.sent[card.key]=t.thanks or g.text:get(47,345,true)
  card.thanked=true
  return true
end

-- What the office can show of a trainer that was met.
function City.card(p,other)
  local t=p.services and p.services.survey
  if not t or t.rank==0 then return end
  local key=trainer(other)
  local peer=other.services and other.services.survey
  local card={key=key,greeting=peer and peer.greeting,thanked=t.sent and t.sent[key]~=nil}
  if peer and peer.sent and peer.sent[trainer(p)] then
    t.received=t.received or {}
    t.received[key]=true
    card.thanks=peer.sent[trainer(p)]
  end
  card.thankful=t.received and t.received[key]
  return card
end

-- A local C-Gear meeting is an actual second trainer. Keep only the
-- card fields and answer numbers. Reopening a card cannot add votes.
function City.meet(p,other)
  -- Overlay 32 0x021f01b2, a single count for the Trainer Card and the HQ.
  local t=state(p)
  t.passed=math.min(99999,t.passed+1)
  local card=City.card(p,other)
  if not card then return end
  local key=card.key
  if t.request==0 then return card end
  for _,q in ipairs(questions[(t.request-1)%23+1]) do
    local answer=answerFor(other,q)
    if answer and answer>0 and answer<=counts[q] then
      local votes=t.votes[q] or {}
      -- A returning trainer can answer this request, but only gets one
      -- vote in the all-time totals used by head-count surveys.
      t.collected[q]=true
      votes[key]=answer
      t.votes[q]=votes
    end
  end
  return card
end

-- Thanks from other players, by their key.
function City.thanked(p,keys)
  local t=p.services and p.services.survey
  if not t or t.rank==0 or #keys==0 then return end
  t.received=t.received or {}
  for _,key in ipairs(keys) do t.received[key]=true end
end

local function tally(t,q)
  local amounts,total,high,best={},0,-1,1
  for _,answer in pairs(t.votes[q] or {}) do
    amounts[answer]=(amounts[answer] or 0)+1
    total=total+1
  end
  for i=1,counts[q] do
    local n=amounts[i] or 0
    if n>high then high,best=n,i end
  end
  return total,first[q]+best-1
end

-- 0x0216b8d8..0x0216bb90. A timed request still needs responses to
-- qualify. Row 11 collects two answers but checks only the first one.
local function progress(p,t,id)
  local index=(id-1)%23+1
  local row=questions[index]
  local required=id==11 and 1 or #row
  local minimum=999999
  for i=1,required do
    local count=tally(t,row[i])
    minimum=math.min(minimum,count)
  end
  if id>23 then
    local left=math.max(0,people[index]-minimum)
    return left==0 and 1 or 2,left
  end
  if t.request~=id then return minimum>=999999 and 1 or 3,hours[index] end
  local elapsed=math.max(0,math.floor((now(p)-t.started)/3600))
  if elapsed<hours[index] then return 3,hours[index]-elapsed end
  for i=1,required do if not t.collected[row[i]] then return 4,0 end end
  return 1,0
end

local function edit(s,key,prompt,default)
  local dest=s:word()
  local g=s.g
  local t=state(g.player)
  Scenes.cover(g,"field",12)
  g.mode="name"
  g.naming:begin(g.player,nil,{prompt=prompt,value=t[key] or g.text:get(s.bank,default,true)})
  Scenes.reveal(g,12)
  local value=coroutine.yield()
  Scenes.cover(g,"name",12)
  Scenes.reveal(g,12)
  if value then t[key]=value end
  s:write(dest,value and 1 or 0)
end

function City.install(C)
  C[0x63]=function(s)
    local slot,id=s:byte(),s:value()
    s.slots[slot]=s.g.text:get(0,id)
  end
  C[0x1e2]=function(s)
    local hobby=s:value()
    if hobby<=8 then state(s.g.player).hobby=hobby end
  end
  C[0x210]=function(s)
    local id=s:value()
    assert(id>=1 and id<=46,"invalid survey request")
    local row=questions[(id-1)%23+1]
    for i=1,3 do assert(s:value()==(row[i] or 255),"unexpected survey question") end
    local p=s.g.player
    local t=state(p)
    t.request,t.started,t.collected=id,now(p),{}
  end
  C[0x211]=function(s)
    local t=state(s.g.player)
    t.request,t.started,t.collected=0,nil,nil
  end
  C[0x212]=function(s) s:write(s:word(),state(s.g.player).request) end
  C[0x213]=function(s)
    local id=state(s.g.player).request
    local row=id>0 and questions[(id-1)%23+1] or {}
    for i=1,3 do s:write(s:word(),row[i] or 255) end
  end
  C[0x214]=function(s)
    local q,dest=s:value(),s:word()
    local _,label=tally(state(s.g.player),q)
    s:write(dest,label)
  end
  C[0x215]=function(s)
    local id,dest=s:value(),s:word()
    local p=s.g.player
    local status=progress(p,state(p),id)
    s:write(dest,status)
  end
  C[0x216]=function(s)
    local p=s.g.player
    local t=state(p)
    local _,remaining=progress(p,t,t.request)
    s:write(s:word(),remaining)
  end
  C[0x218]=function(s) edit(s,"greeting",5,337) end
  C[0x219]=function(s) edit(s,"thanks",6,345) end
  C[0x21d]=function(s)
    local p=s.g.player
    local t=state(p)
    local thanked=0
    for _ in pairs(t.received or {}) do thanked=thanked+1 end
    local slots={[0]=p.name,t.passed,thanked}
    local text=s.g.text:get(s.bank,372+t.rank,true)
    s.g:say((text:gsub("{%x+:(%d)}",function(n) return tostring(slots[tonumber(n)]) end)))
  end
  C[0x21e]=function(s) s:write(s:word(),state(s.g.player).rank) end
  C[0x21f]=function(s)
    local t=state(s.g.player)
    t.rank=math.min(5,t.rank+1)
  end
end

return City
