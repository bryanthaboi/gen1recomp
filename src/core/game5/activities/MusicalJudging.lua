-- Offline stage 78. Performer indices, attachment slots and styles are
-- zero-based, matching the show records and the queries in member 156.
-- The caller owns stage lifetime, player input, randomness and saving.
local Binary=require("src.import.gen5.Binary")
local Timeline=require("src.core.game5.activities.MusicalTimeline")
local Judging={}
Judging.__index=Judging
local missing="Missing or damaged Musical data. Please re-import Black."

local function integer(n,limit)
  return type(n)=="number" and n%1==0 and n>=0 and n<=limit
end

local function prop(rows,actor,slot,id)
  assert(integer(slot,8) and integer(id,99) and not actor.props[slot])
  local style,kind=rows.u8(12*id+9),rows.u8(12*id+10)
  assert(style<4 and kind<5)
  actor.props[slot]={id=id,style=style,kind=kind}
end

-- A full turn is 65536.
function Judging.tip(angle) return -angle*math.pi/32768 end

local function wear(rows,actor,outfit)
  for marker,id in pairs(outfit.placed) do
    prop(rows,actor,marker-7,id)
    local angle=outfit.angles and outfit.angles[marker]
    if angle and angle~=0 then
      local own=actor.props[marker-7]
      own.angle,own.tip=angle,Judging.tip(angle)
    end
  end
end

local function performer()
  return {props={},points={[0]=0,0,0,0},busy=0,base=0}
end

-- Overlay 10 +0x1ec8. The cumulative local points unlock additional
-- candidates. Three distinct outfits are chosen from the eligible rows.
local function cast(show,rows,outfit,total,roll,people,seat)
  local positions={[0]=0,1,2,3}
  for _=1,10 do
    for i=0,3 do
      local j=roll(4)
      positions[i],positions[j]=positions[j],positions[i]
    end
  end
  local player=performer()
  wear(rows,player,outfit)
  local actors={}
  for i=0,people-1 do
    actors[positions[i]]=i==seat and player or performer()
    actors[positions[i]].person=i
  end
  local weights={[0]=show.u8(1),show.u8(2),show.u8(3),show.u8(4)}
  local remaining=math.floor(show.u8(5)/5)
  while remaining>0 do
    local amount=math.min(remaining,1+roll(3))
    local style=roll(4)
    weights[style]=weights[style]+5*amount
    remaining=remaining-amount
  end
  local pool={}
  for row=0,5 do
    local offset=12+44*row
    if show.u16(offset+8)<=total then pool[#pool+1]=offset end
  end
  assert(#pool>=3)
  for _=1,30 do
    local a,b=1+roll(#pool),1+roll(#pool)
    pool[a],pool[b]=pool[b],pool[a]
  end
  for i=people,3 do
    local actor,offset=performer(),pool[i-people+1]
    actor.species,actor.timing=show.u16(offset),show.u16(offset+6)
    actor.model,actor.entrant=show.u8(offset+2),show.u8(offset+3)
    assert(actor.species>=1 and actor.species<=649)
    for at=offset+12,offset+40,4 do
      local id=show.u16(at)
      if id~=510 and id~=511 then prop(rows,actor,show.u8(at+2),id) end
    end
    actors[positions[i]]=actor
  end
  return actors,positions[seat],weights
end

-- +0x2014 divides each budget among all four performers' worn Props.
-- A credited hand earns that Prop's value again at +0xf14. It does
-- not change the style breakdown used for the audience review.
local function valueProps(actors,weights)
  local totals={[0]=0,0,0,0}
  for i=0,3 do
    local actor=actors[i]
    for _,p in pairs(actor.props) do
      actor.points[p.style]=actor.points[p.style]+1
      totals[p.style]=totals[p.style]+1
    end
  end
  local values={}
  for style=0,3 do
    local n=totals[style]
    values[style]=n>0 and math.floor(weights[style]/n) or 0
    for i=0,3 do
      local actor=actors[i]
      actor.points[style]=actor.points[style]*values[style]
      actor.base=actor.base+actor.points[style]
    end
  end
  return values
end

-- Members 0 and 2 of the selected show and member 101 of the Prop archive.
-- The RNG must return a zero-based draw below its argument. A missing
-- total is not inferred from best Appeal counts.
-- company is {people=,seat=,points=} when friends perform together: how many
-- they are, the place of this player and the total that selects the roster.
function Judging.new(program,stream,props,outfit,total,random,company)
  if not integer(total,65535) then return nil,"Missing Musical points." end
  if type(random)~="function" or type(outfit)~="table" or type(outfit.placed)~="table" then
    return nil,"Invalid Musical stage inputs."
  end
  local timeline=Timeline.decode(stream)
  if not timeline then return nil,missing end
  local function roll(n)
    local value=random(n)
    assert(integer(value,n-1))
    return value
  end
  local function build()
    local show,rows=Binary.reader(program),Binary.reader(props)
    local sizes={7540,6272,6392,6256}
    assert(show.size==276 and rows.size==3000 and sizes[show.u8(6)+1]==#stream)
    local actors,player,weights=cast(show,rows,outfit,company and company.points or total,roll,
      company and company.people or 1,company and company.seat or 0)
    return setmetatable({actors=actors,player=player,total=total,roll=roll,weights=weights,
      timeline=timeline,tick=0,nextEvent=1,calls={},made={},values=valueProps(actors,weights)},Judging)
  end
  local ok,stage=pcall(build)
  if not ok then return nil,missing end
  return stage
end

-- Overlay 10 +0xe68 adds the player's Props once the Prop Case closes.
-- others are the outfits of friends by their performer.
function Judging:dress(props,outfit,others)
  local rows=Binary.reader(props)
  for i=0,3 do self.actors[i].points,self.actors[i].base={[0]=0,0,0,0},0 end
  local player=self.actors[self.player]
  player.props={}
  wear(rows,player,outfit)
  for i,other in pairs(others or {}) do
    self.actors[i].props={}
    wear(rows,self.actors[i],other)
  end
  self.values=valueProps(self.actors,self.weights)
end

-- Overlay 10 +0x2160.
function Judging:theme()
  local best=0
  for style=1,3 do if self.weights[style]>self.weights[best] then best=style end end
  return best
end

local function ready(actor,slot)
  local p=actor.props[slot]
  return p and not p.spent
end

-- Overlay 132 +0x1658. Mode 0 opens Appeals, mode 1 singles out a
-- performer and mode 2 reacts to each spent hand. A timer counts
-- updates, independently of the elapsed VBlanks used for arbitration.
local function schedule(stage,mode,index)
  local roll=stage.roll
  for i=0,3 do
    local a=stage.actors[i]
    if not a.person and a.busy==0 and not a.pending and not a.delay then
      local left,right=ready(a,7),ready(a,8)
      if left or right then
        local slot=left and (not right or roll(2)==0) and 7 or 8
        local t=a.timing
        if mode==0 and t>0 and t<0xfffd then
          a.delay=math.max(0,t+roll(121)-60)
        elseif mode==1 and i==index and t==0xfffd then
          a.delay=30+roll(30)
        elseif mode==2 and (t==0xffff or t==0xfffe) and roll(100)<(t==0xffff and 50 or 25) then
          a.delay=60+roll(60)
        end
        if a.delay==0 then a.delay=nil end
        if a.delay then a.slot=slot end
      end
    end
  end
end

-- An Appeal that a friend's game told of. Here it may come late.
function Judging:call(index,tick,slot)
  self.calls[#self.calls+1]={index=index,tick=tick,slot=slot}
end

local function answer(self)
  local timeline,later=self.timeline,{}
  for _,call in ipairs(self.calls) do
    local a=self.actors[call.index]
    if call.tick>self.tick or not self.strict and a.busy>0 and ready(a,call.slot) then later[#later+1]=call
    elseif call.tick>timeline.openTick and call.tick<=timeline.closeTick and a.busy==0 and ready(a,call.slot) then
      a.pending=call.slot
    end
  end
  self.calls=later
end

-- One VBlank in +0x430/436/448/4b0 order. Input precedes open and
-- close cues. A rejected press still advances the stage clock.
function Judging:step(hand,onUse,audioBusy)
  local timeline=self.timeline
  if self.closed or self:complete() then return false end
  -- +0x3ee observes zero streams one update after the end command.
  -- +0x392 waits for audio, then starts the fade. Its first update
  -- and six further polls still run the hand timers before +0x3bc.
  if self.tick>timeline.endTick+1 and not self.fade and not audioBusy then
    self.fade=7
  end
  local player=self.actors[self.player]
  local accepted=self.tick>timeline.openTick and self.tick<=timeline.closeTick
    and (hand==7 or hand==8) and player.busy==0 and ready(player,hand)
  if accepted then
    player.pending=hand
    self.made[#self.made+1]={self.tick,hand}
  end
  if self.calls[1] then answer(self) end
  for i=0,3 do
    local a=self.actors[i]
    if a.delay then
      a.delay=a.delay-1
      if a.delay==0 then a.pending,a.delay,a.slot=a.slot,nil,nil end
    end
  end
  local requests={}
  for i=0,3 do
    local a=self.actors[i]
    if a.pending then
      local slot=a.pending
      local p=a.props[slot]
      a.pending=nil
      p.spent=true
      if a.busy==0 then
        a.busy=p.kind==0 and 192 or 180
        if onUse then onUse(i,slot,p) end
      end
      requests[#requests+1]=p
      schedule(self,2,i)
    end
  end
  -- +0x13ca selects a single simultaneous request. A new group
  -- arriving before expiry invalidates both groups, even on the last tick.
  if #requests>0 then
    local chosen=requests[1+self.roll(#requests)]
    self.window={prop=chosen,eligible=not self.window,left=180}
  end
  local window=self.window
  if window then
    window.left=window.left-1
    if window.left<=0 then
      if window.eligible then window.prop.credited=true end
      self.window=nil
    end
  end
  local event=timeline.events[self.nextEvent]
  while event and event.tick==self.tick do
    schedule(self,event.mode,event.performerIndex)
    self.nextEvent=self.nextEvent+1
    event=timeline.events[self.nextEvent]
  end
  -- Overlay 112 +0x3acc runs each callback, including on its first tick.
  for i=0,3 do
    local a=self.actors[i]
    a.busy=math.max(0,a.busy-1)
  end
  self.tick=self.tick+1
  if self.fade then
    self.fade=self.fade-1
    -- A rival's delayed response can restart arbitration after closing.
    -- The final fade tick still counts, then any unresolved hand lapses.
    if self.fade==0 then self.window=nil end
  end
  return hand==nil or not not accepted
end

function Judging:cancel()
  self.closed,self.window=true,nil
end

function Judging:complete()
  return not self.closed and self.fade==0
end

-- The stage driver calls this only on successful completion. No
-- outstanding window is fast-forwarded and no saved state is written.
function Judging:finish()
  if not self:complete() then return end
  self:cancel()
  local scores,styles,order={},{},{}
  for i=0,3 do
    local actor=self.actors[i]
    local score=actor.base
    for _,p in pairs(actor.props) do
      if p.credited then score=score+self.values[p.style] end
    end
    scores[i]=score
    local best=0
    for style=0,3 do
      local value=actor.points[style]
      if value>best then best,styles[i]=value,style
      elseif value==best then styles[i]=4 end
    end
    order[i+1]=i
  end
  -- +0x122a sorts the low bytes stably. Entry 5 queries rank 3 first.
  table.sort(order,function(a,b)
    local x,y=scores[a]%256,scores[b]%256
    return x>y or x==y and a<b
  end)
  for i=0,3 do scores[i]=math.min(255,scores[i]) end
  return {scores=scores,styles=styles,order=order,player=self.player,
    total=math.min(65535,self.total+scores[self.player])}
end

return Judging
