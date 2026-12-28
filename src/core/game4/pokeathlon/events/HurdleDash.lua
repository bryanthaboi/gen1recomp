-- Hurdle Dash: each of the three runs a lane of its own and is touched to
-- jump; twelve run at once, the other nine out of sight
-- (pokeathlon_hurdle_dash*.c). This is the model for the other events.
--
-- Heights here are those of the touch screen. The track goes on above it: 80
-- pixels between the screens, then the upper one, whose top is at -272.
local Binary=require("src.import.gen5.Binary")
local Data=require("src.core.game4.pokeathlon.Data")
local Hud=require("src.core.game4.pokeathlon.Hud")
local Mons=require("src.core.game4.pokeathlon.Mons")
local UiArt=require("src.core.game4.UiArt")
local Course -- loaded late, it loads the events
local floor=math.floor
local Event={number=0,built=true}
local Scene={}
Scene.__index=Scene

local art="a/1/5/6"
local gap=272
local ground=120
local goal,stop=0x1000,0x1080
local lanes={48,128,208}
-- The cartridge adds this to the top speed for every level of a boost.
local boost=1
-- How high a jump is above the ground after each frame, by jump stars: up,
-- then down. Without a star the Pokémon hops into the ground instead.
local rise={[0]={-4,-4,-4,-4},{-2,-3,6,12,16,17,18,18,18},{-2,-3,6,11,15,17,18,19,20},{-2,-3,6,11,15,17,18,19,20},
  {-2,-3,6,10,14,17,18,19,20}}
local fall={[0]={4,4,4,4},{18,18,17,16,13,10,6,0,0},{20,20,19,18,17,15,11,6,0},{20,20,19,18,17,15,11,6,0},
  {20,20,19,18,17,15,11,6,0}}
-- How often a computer Pokémon clears a hurdle with a boost, and up to where
-- it trips, in percent. Which pair it has is drawn for each race.
local skills={{10,50},{20,50},{30,60},{20,70},{30,70},{40,80}}
local digits={x={176,184,200,216,224,240}}
local turns={[0]=2,[2]=1,[1]=3,[3]=0}
local sounds={touch=1546,land=2216,burrow=2218,hit=2096,boost={2214,2215,2215,2217},goal=2219,otherGoal=2209}

-- The cartridge reckons with numbers of 32 bits.
local cell=require("ffi").new("float[1]")
local function single(v) cell[0]=v;return cell[0] end
local function s32(r,at) local v=r.u32(at);return v>=0x80000000 and v-0x100000000 or v end

-- A time in frames, down to the tenth of a second below.
function Event.round(frames) return floor(frames/30)*30+floor(floor(10*(frames%30)/30)*30/10) end
-- What the results say about it.
function Event.words(ui,score) return ui:text(309,291,{floor(score/30),floor(score%30*10/30)}) end

function Event.new(ui,course)
  Course=Course or require("src.core.game4.pokeathlon.Course")
  local cart=ui.cart
  local self=setmetatable({ui=ui,course=course,frame=0,raceTime=0,rankTimer=0,phase="count",presses={},runners={},others={},
    ranks={}},Scene)
  local rows=Binary.reader(cart:member("a/1/7/0",0))
  local bumps=Binary.reader(cart:member("a/1/7/0",10))
  local function row(n,star) return s32(rows,(n*5+star)*4) end
  self.layout=cart:member("a/2/2/6",ui.random(0,2))
  for i,mon in ipairs(course.teams[1].mons) do
    local jump,wide=mon.stats[Data.jump],mon.file.wide
    local runner={lane=i,x=lanes[i],mon=Mons.new(ui,mon,1),jumpStat=jump,rise=row(0,jump),hang=row(1,jump),
      acceleration=single(row(2,mon.stats[Data.speed])/100),top=single(row(3,mon.stats[Data.stamina])/10),
      offset=s32(bumps,(wide-1)*8),radius=s32(bumps,(wide-1)*8+4)%256,
      speed=1,carried=0,distance=0,boost=0,state="run",timer=0,presses=0,height=0,scale=1,hurdles={},last=-1,dust={},dustTimer=0,
      rankScale=1,effect=0,effectAt=0}
    runner.mon:pose("walk",0)
    self.runners[i]=runner
  end
  for team=2,Data.teams do
    for member,mon in ipairs(course.teams[team].mons) do
      local skill=skills[ui.random(1,6)]
      self.others[#self.others+1]={team=team,member=member,top=single(row(3,mon.stats[Data.stamina])/10),
        acceleration=single(row(2,mon.stats[Data.speed])/100),boostChance=skill[1],tripChance=skill[2],
        speed=1,carried=0,distance=0,boost=0,stun=0,last=-1}
    end
  end
  self.hud=Hud.new(ui,{event=0,start={{48,ground},{128,ground},{208,ground}}})
  ui:reveal(6)
  return self
end

-- ------- the player's three

local function hurdleAt(self,lane,distance)
  local at=floor(distance/8)
  return at<512 and self.layout:byte((lane-1)*512+at+1)~=0 and at or nil
end

function Scene:count(runner,name) Course.count(self.course,1,runner.lane,name) end

function Scene:effect(runner,seq) runner.effect,runner.effectAt=seq,self.ui.tick end

function Scene:boost(runner)
  if runner.boost<4 then
    runner.boost=runner.boost+1
    self.ui:effect(sounds.boost[runner.boost])
    if runner.boost==1 then runner.mon:pose("run",0);self:effect(runner,1)
    elseif runner.boost==4 then runner.mon:pose("dash",0);self:effect(runner,2) end
    runner.speed=single(runner.top+boost)
  end
  self:count(runner,"dashes")
end

function Scene:jump(runner)
  runner.state,runner.phase,runner.timer="jump","rise",0
  local timed=false
  if runner.jumpStat==0 then self.ui:effect(sounds.burrow)
  else
    self.ui:effect(sounds.touch)
    self:count(runner,"jumps")
    -- Well timed is at most 24 pixels before the hurdle.
    local y=ground-runner.radius
    for _,h in ipairs(runner.hurdles) do
      if h.standing and y>=h.y and y-24<h.y then timed=true;self:boost(runner);break end
    end
  end
  runner.marker,runner.markerAt=timed and 0 or 1,self.ui.tick
end

local function hop(n) return (100-10*n)/100 end

function Scene:move(runner)
  if runner.state=="jump" then
    runner.timer=runner.timer+1
    if runner.phase=="hang" then
      if runner.timer>=runner.hang then
        runner.phase,runner.timer="fall",0
        if runner.jumpStat==0 then runner.hidden=false;self.ui:effect(sounds.burrow) end
      end
      return
    end
    local up=runner.phase=="rise"
    runner.height=(up and rise or fall)[runner.jumpStat][runner.timer] or 0
    if runner.jumpStat==0 then
      runner.scale=hop(up and runner.timer-1 or runner.rise-(runner.timer-1))
    else runner.scale=(100+2*math.max(0,runner.height))/100 end
    if runner.timer>=runner.rise then
      if up then
        runner.phase,runner.timer="hang",0
        if runner.jumpStat==0 then runner.hidden=true end
      else
        runner.state,runner.phase,runner.timer,runner.height,runner.scale="run",nil,0,0,1
        if runner.jumpStat~=0 then self.ui:effect(sounds.land) end
        runner.queued,runner.presses=false,0
      end
    elseif not up and runner.timer<runner.rise-5 then runner.queued=false end
  elseif runner.state=="trip" then
    runner.timer=runner.timer+1
    if runner.spin==0 then
      runner.dir=turns[runner.dir]
      runner.mon:pose("walk",runner.dir)
    end
    runner.spin=(runner.spin+1)%4
    if runner.timer>30 then
      runner.state,runner.timer="run",0
      runner.mon:pose("walk",0)
    end
  elseif runner.state=="run" then runner.queued,runner.presses=false,0 end
end

function Scene:dust(runner,distance)
  if runner.state~="jump" and not runner.finished then
    local every=runner.state=="trip" and 24 or runner.boost==0 and 8 or runner.boost==4 and 4 or 6
    runner.dustTimer=runner.dustTimer+1
    if runner.dustTimer>=every then
      runner.dustTimer=0
      if #runner.dust<5 then
        runner.dust[#runner.dust+1]={x=runner.x+self.ui.random(0,6)-3,y=ground,at=self.ui.tick}
      end
    end
  end
  for i=#runner.dust,1,-1 do
    local puff=runner.dust[i]
    puff.y=puff.y+distance
    if self:sprite("dust"):over(1,self.ui.tick-puff.at) then table.remove(runner.dust,i) end
  end
end

function Scene:collide(runner)
  local caught=runner.queued and runner.presses==1
  if runner.state=="jump" and not caught then return end
  local y=ground-runner.offset
  for _,h in ipairs(runner.hurdles) do
    -- A hurdle is 16 high and stands on its lower edge.
    if h.standing and y-runner.radius<=h.y and h.y-16<=y+runner.radius then
      h.standing,h.fell=false,self.ui.tick
      self.ui:effect(sounds.hit)
      -- One touch while it still came down saves it: it jumps on at once.
      if runner.queued and runner.presses==1 then
        self:count(runner,"jumps")
        runner.timer,runner.phase=3,"rise"
        self:boost(runner)
      else
        runner.speed,runner.boost=.5,0
        runner.state,runner.phase,runner.spin,runner.dir="trip",nil,0,0
        self:effect(runner,0)
        self:count(runner,"failures")
      end
      runner.queued,runner.presses=false,0
    end
  end
end

function Scene:run(runner,touched)
  if not runner.finished and runner.state~="trip" and runner.boost==0 and runner.speed<runner.top then
    runner.speed=math.min(runner.top,single(runner.speed+runner.acceleration))
  end
  if touched then
    if runner.state=="run" then self:jump(runner)
    elseif runner.state=="jump" and runner.phase=="fall" and runner.jumpStat~=0 then
      runner.queued,runner.presses=true,runner.presses+1
    end
  end
  local moved=single(runner.speed+runner.carried)
  local distance=floor(moved)
  runner.carried=single(moved-distance)
  runner.distance=runner.distance+distance
  -- Hurdles come into view at the top of the upper screen.
  local seen=runner.distance+0x150
  local at=hurdleAt(self,runner.lane,seen-8)
  if at and seen>=8 and at>runner.last then
    runner.last=at
    if #runner.hurdles<4 then runner.hurdles[#runner.hurdles+1]={y=seen%8-8-gap,standing=true} end
  end
  for i=#runner.hurdles,1,-1 do
    local h=runner.hurdles[i]
    h.y=h.y+distance
    if h.y>=520-gap then table.remove(runner.hurdles,i) end
  end
  self:dust(runner,distance)
  self:move(runner)
  if runner.finished then
    if runner.state=="run" then runner.state="slow"
    elseif runner.state=="slow" or runner.state=="jump" then
      if runner.distance>=stop then runner.state,runner.speed,runner.carried="stopped",0,0
      else
        runner.speed,runner.carried=1,0
        runner.mon:pose("walk",0)
        self:effect(runner,0)
      end
    end
    return
  end
  self:collide(runner)
  if runner.distance>=goal then
    runner.finished,runner.time=true,self.frame
    self.ui:effect(sounds.goal)
    self.rankTimer=30
  end
end

function Scene:runAll()
  local lane={}
  for _,n in ipairs(self.presses) do
    self.course.instructions=math.min(9999,self.course.instructions+1)
    if n>0 then lane[n]=true end
  end
  self.presses={}
  local done=true
  for i,runner in ipairs(self.runners) do
    local finished=runner.finished
    self:run(runner,not finished and lane[i])
    done=done and finished
  end
  return done
end

-- ------- the computer's nine

function Scene:runOther(other)
  if not other.finished and other.stun==0 and other.boost==0 and other.speed<other.top then
    other.speed=math.min(other.top,single(other.speed+other.acceleration))
  end
  if other.stun>0 then other.stun=other.stun-1
  else
    local at=hurdleAt(self,other.member,other.distance)
    if at and at~=other.last then
      local function count(name) Course.count(self.course,other.team,other.member,name) end
      local luck=self.ui.random(0,99)
      if luck<other.boostChance then
        if other.boost<4 then other.boost,other.speed=other.boost+1,single(other.top+boost) end
        count("dashes");count("jumps")
      elseif luck<other.tripChance then
        other.stun,other.boost,other.speed=30,0,.5
        count("failures")
      else count("jumps") end
      other.last=at
    end
  end
  local moved=single(other.speed+other.carried)
  local distance=floor(moved)
  other.carried=single(moved-distance)
  other.distance=other.distance+distance
  if not other.finished and other.distance>=goal then
    other.finished,other.time=true,self.frame
    self.ui:effect(sounds.otherGoal)
  end
end
function Scene:runOthers() for _,other in ipairs(self.others) do self:runOther(other) end end

-- ------- places

-- All twelve in order: whoever is in by time, then the rest by the way they
-- have come. Equal ones share a place.
function Scene:order()
  local list={}
  for i,v in ipairs(self.runners) do list[i]={runner=v,index=i} end
  for i,v in ipairs(self.others) do list[i+3]={runner=v,index=i+3} end
  local function before(a,b)
    local p,q=a.runner,b.runner
    if (p.finished or false)~=(q.finished or false) then return p.finished end
    if p.finished and p.time~=q.time then return p.time<q.time end
    if not p.finished and p.distance~=q.distance then return p.distance>q.distance end
  end
  table.sort(list,function(a,b)
    if before(a,b) then return true elseif before(b,a) then return false end
    return a.index<b.index
  end)
  for i,v in ipairs(list) do v.rank=i>1 and not before(list[i-1],v) and list[i-1].rank or i end
  return list
end

function Scene:places()
  if self.hud.started then self.rankTimer=self.rankTimer+1 end
  if self.rankTimer>=(self.standings and 30 or 150) then
    local first=not self.standings
    self.rankTimer,self.standings=0,self:order()
    for _,v in ipairs(self.standings) do
      if v.index<=3 then
        local runner=v.runner
        if first or runner.rank~=v.rank and not runner.finished then runner.rankScale=1.5 end
        runner.rank,runner.placed=v.rank,runner.finished
      end
    end
  end
  for _,runner in ipairs(self.runners) do
    if runner.rankScale>1 then runner.rankScale=math.max(1,runner.rankScale-.1) end
  end
end

-- ------- the race

function Scene:clock()
  self.frame=self.frame+1
  for _,runner in ipairs(self.runners) do
    if not runner.finished then self.raceTime=self.raceTime+1;return end
  end
end

function Scene:total()
  local sum=0
  for _,runner in ipairs(self.runners) do sum=sum+runner.time end
  return sum
end

-- Whoever is still running gets the time it would have taken at its speed.
function Scene:scores()
  local scores={Event.round(self:total())}
  for team=2,Data.teams do
    local sum=0
    for _,other in ipairs(self.others) do
      if other.team==team then
        sum=sum+(other.time or self.frame+math.ceil(single((goal-other.distance)/math.max(other.speed,other.top))))
      end
    end
    scores[team]=Event.round(sum)
  end
  return scores
end

function Scene:tick()
  if next(self.ui.fades) then return end
  local phase=self.phase
  if phase=="count" then
    if self.hud:begin() then self.phase="race" end
    self.presses={}
  elseif phase=="race" then
    self:clock()
    local done=self:runAll()
    self:runOthers()
    if done then self.phase="finish" end
  elseif phase=="finish" then
    local over=self.hud:finish(function() self.shown=self:total();return self.shown end)
    if over then
      for _,runner in ipairs(self.runners) do over=over and runner.state=="stopped" end
    end
    if over then self.phase,self.timer="end",0 end
    self:clock()
    self:runAll()
    self:runOthers()
  elseif phase=="end" then
    self.timer=self.timer+1
    if self.timer>91 then self.phase="out";self.ui:dim(-1,6) end
  elseif phase=="out" then
    self.result,self.done=self:scores(),true
    return
  end
  self:places()
  for _,runner in ipairs(self.runners) do runner.mon:step() end
end

-- The lane a touch is in, 0 for none; the pad has an arrow for each.
local keys={left=1,up=2,down=2,right=3}
function Scene:key(name) if keys[name] then self.presses[#self.presses+1]=keys[name] end end
function Scene:touch(x,y)
  local lane=0
  for i,at in ipairs(lanes) do if at-24<x and x<at+24 and y>88 and y<168 then lane=i end end
  self.presses[#self.presses+1]=lane
end

-- ------- the picture

local files={hurdle={6,9,8,7},fallen={6,12,11,10},jump={13,16,15,14},boost={17,20,19,18},bar={21,24,23,22},
  rank={25,28,27,26},dust={29,32,31,30}}
function Scene:sprite(name)
  local f=files[name]
  return self.ui:sprites(art,f[1],f[2],f[3],f[4])
end

-- The three lanes, 512 high and joined at the ends. The starting line is
-- part of them; once it is out of sight plain tiles take its place.
local function track(ui,lane,plain)
  local map
  if plain then
    map=UiArt.member(ui.cart,art,1+lane)
    local sections=Binary.sections(map,"RCSN")
    local start,r=sections.NRCS.dataOffset+12,Binary.reader(map)
    for row=50,51 do
      for col=0,7 do
        local at=start+(row*32+10*(lane-1)+2+col)*2
        local tile=(col==0 and 2 or col==7 and 0x402 or 3)+floor(r.u16(at)/4096)*4096
        map=map:sub(1,at)..string.char(tile%256,floor(tile/256))..map:sub(at+3)
      end
    end
  end
  return ui:image(art,1,map or 1+lane,0,{height=512,key=plain and "plain"..lane})
end
local function line(ui)
  if not ui.shared.finishLine then
    ui.shared.finishLine={UiArt.tiles(ui.cart,art,1,0,1,1,{first=96}),UiArt.tiles(ui.cart,art,1,0,1,1,{first=97}),
      UiArt.tiles(ui.cart,art,1,0,1,1,{first=98})}
  end
  return ui.shared.finishLine
end

-- One lane, drawn for a screen whose top is base pixels down the track.
function Scene:lane(runner,base)
  local g=love.graphics
  local image=track(self.ui,runner.lane,runner.distance>=112)
  local y=(runner.distance-320-base)%512-512
  g.draw(image,0,y);g.draw(image,0,y+512)
  local passed=runner.distance-16
  if passed>=3656 and passed<4168 then
    -- The line lies on a whole tile, chosen when it came into view.
    runner.lineRow=runner.lineRow or (64-floor(passed/8)%64)%64-2
    local pictures=line(self.ui)
    local top=(runner.lineRow*8+runner.distance-320-base)%512
    if top>=496 then top=top-512 end
    for row=0,1 do
      for col=0,7 do
        g.draw(pictures[col==0 and 1 or col==7 and 3 or 2],(10*(runner.lane-1)+2+col)*8,top+row*8)
      end
    end
  end
end

function Scene:hurdles(runner,base)
  for _,h in ipairs(runner.hurdles) do
    if h.standing then self:sprite("hurdle"):draw(0,0,runner.x,h.y-base)
    elseif base==0 then self:sprite("fallen"):draw(1,self.ui.tick-h.fell,runner.x,h.y) end
  end
end

function Scene:bottom()
  local g,ui=love.graphics,self.ui
  local back=ui:palette(art,0)[0]
  g.setColor(back);g.rectangle("fill",0,0,256,192);g.setColor(1,1,1)
  for i=3,1,-1 do self:lane(self.runners[i],0) end
  for _,runner in ipairs(self.runners) do self:hurdles(runner,0) end
  for _,runner in ipairs(self.runners) do
    for _,puff in ipairs(runner.dust) do self:sprite("dust"):draw(1,ui.tick-puff.at,puff.x,puff.y) end
  end
  for _,runner in ipairs(self.runners) do
    runner.mon:draw(runner.x,ground,{height=runner.height,scale=runner.scale,hidden=runner.hidden,centre=true})
    if runner.rank then
      self:sprite("rank"):draw(runner.rank+(runner.placed and 11 or -1),0,runner.x,runner.placed and 40 or 156,
        {scale=runner.rankScale})
    end
  end
  for _,runner in ipairs(self.runners) do
    if runner.marker then self:sprite("jump"):draw(runner.marker,ui.tick-runner.markerAt,runner.x,ground+16) end
    if runner.effect>0 then
      self:sprite("boost"):draw(runner.effect,ui.tick-runner.effectAt,runner.x,ground-runner.height)
    end
  end
  local timer=ui:hud().timer
  local seconds,tenths=floor(self.raceTime/30),floor(floor(self.raceTime%30*100/30)/10)
  local show={floor(seconds/60)+1,12,floor(seconds%60/10)+1,seconds%60%10+1,11,tenths+1}
  self:sprite("dust"):draw(0,0,160,184)
  for i,seq in ipairs(show) do timer:draw(seq,0,digits.x[i],184) end
  if self.shown then
    ui:message(309,156,{floor(self.shown/30),floor(10*(self.shown%30)/30)},0,160,256,{font=ui.bold,ink=15,shade=14})
  end
  self.hud:bottom()
end

function Scene:top()
  local ui=self.ui
  love.graphics.draw(ui:image(art,1,5,0,{opaque=true}))
  for i=3,1,-1 do self:lane(self.runners[i],-gap) end
  for _,runner in ipairs(self.runners) do self:hurdles(runner,-gap) end
  for i,v in ipairs(self.standings or {}) do
    if i>8 then break end
    local team=v.index<=3 and 1 or self.others[v.index-3].team
    local member=(v.index-1)%3+1
    local x=(i-1)*32+16
    local bar=self:sprite("bar")
    bar:draw(team+11,0,x,14)
    ui:icon(self.course.teams[team].mons[member],x-16,-2)
    bar:draw(math.min(8,v.rank)+15,0,x,14)
  end
  self.hud:top()
end

return Event
