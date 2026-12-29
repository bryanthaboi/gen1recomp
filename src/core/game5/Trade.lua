-- A trade with a person in the field, ov117 0x021d4b88. It runs in the
-- current event, from a black screen to a black screen.
local Scenes = require("src.core.game5.Scenes")
local TradeView = require("src.core.game5.TradeView")
local Trade = {}
local floor,min,max = math.floor,math.min,math.max
local received = 0x518
-- Frames of the parts: 0x021d4664, 0x021d48f0, 0x021dfe48, 0x021dff40 and
-- 0x021e0008.
local still,goodbye,pause,sent,care = 0x2a,0xc8,6,0xc8,0x1a4
local arrival,awake = 0x267,0x279

local function frame(self)
  Scenes.timed(self.g,"stage",1/60)
  Trade.advance(self)
end
local function wait(self,ticks) for _=1,ticks do frame(self) end end

-- 0x021e7794
local sounds={[0x20]=0x781,[0x21]=0x567,[0x26]=0x56b,[0x2d]=0x56b,[0x38]=0x56b,[0x40]=0x56b,[0x1e]=0x785,
  [0x6e]=0x5a7,[0x82]=0x78d,[0xf1]=0x786,[0x140]=0x787,[0x16c]=0x5af,[0x199]=0x5ce,[0x1e4]=0x593,[0x1ee]=0x56b,
  [0x202]=0x56b,[0x210]=0x56b,[0x21a]=0x56b,[0x223]=0x56b,[0x239]=0x788,[0x267]=0x789,[0x25d]=0x785}
-- 0x021e7754 and 0x021e7764
local once={[1]=0x55e,[0xd]=0x76d}
local thrice={[1]=0x55e,[0xd]=0x76d,[0xf]=0x55e,[0x19]=0x76d,[0x1b]=0x55e,[0x27]=0x76d}

function Trade.advance(self)
  local due=floor((self.g.time-self.started)*60+1e-6)
  while self.ticks<due do
    self.ticks=self.ticks+1
    if self.jump then
      self.jump=self.jump+1
      local list=self.returning and thrice or once
      if not self.quiet and list[self.jump] then self.g.audio:effect(list[self.jump]) end
    end
    if self.phase=="light" and self.view.tick<TradeView.length then
      self.view:step()
      local t=self.view.tick
      if sounds[t] then self.g.audio:effect(sounds[t]) end
      if t==arrival then
        if not self.theirs.egg then self.g.audio:cry(self.theirs.id) end
        self.jump=self.lazy and math.huge or 0
      end
    end
  end
end

-- 0x021d5220 and 0x021d53d0: one hop of 15, or three of 10.
local function height(self,high)
  local t=self.jump
  if not t or t==math.huge then return 0 end
  if high then return t<12 and 15*math.sin(t*math.pi/12) or 0 end
  return t<39 and t%13<12 and 10*math.sin(t%13*math.pi/12) or 0
end

-- mon goes to the trainer called name, theirs comes back. home is that
-- trainer's id, as a Pokémon that returns to its trainer faces the player.
function Trade.run(g,mon,theirs,name,home)
  local data,p=g.battle.data,g.player
  local speaker,talker=g.speaker,g.talker
  local function motionless(m) return m.egg or data:personal(m.id,m.form).grounded end
  local self={g=g,screen=Trade,view=TradeView.new(g.cart),started=g.time,ticks=0,phase="leave",
    mon=mon,theirs=theirs,returning=home~=nil and mon.otId==home,ours=theirs.otId==p.trainerId,
    quiet=motionless(mon),lazy=motionless(theirs)}
  g.stage,g.speaker,g.talker=self,nil,nil
  local function line(id)
    return (g.text:get(159,id):gsub("{0100:%d}",function() return name end)
      :gsub("{0102:0}",function() return g.battle:label(mon) end)
      :gsub("{0102:1}",function() return g.battle:label(theirs) end):gsub("{.-}",""))
  end
  local function tell(id)
    self.lines={}
    for s in line(id):gmatch("[^\n]+") do self.lines[#self.lines+1]=s end
  end
  wait(self,32+still)
  self.shown=true
  if not mon.egg then g.audio:cry(mon.id) end
  self.jump=self.quiet and math.huge or 0
  wait(self,6)
  if not self.returning then self.turned=true end
  wait(self,4)
  tell(129)
  wait(self,goodbye-9)
  self.lines,self.jump=nil,nil
  self.phase="light"
  while self.view.tick<TradeView.length do frame(self) end
  self.phase,self.jump,self.arrived="arrive",nil,self.ticks
  wait(self,pause)
  g.audio:fanfare(received)
  tell(48)
  wait(self,sent)
  tell(49)
  wait(self,care-sent)
  self.phase,self.lines="over",nil
  g.stage,g.speaker,g.talker=nil,speaker,talker
  self.view:release()
end

local function pictures(self,art)
  local g,view,t=self.g,self.view,self.view.tick
  local rest=TradeView.rest
  local time=self.ticks/60
  if self.phase=="leave" and self.shown or self.phase=="light" and t<4 then
    local at={rest[1],rest[2]+height(self,not self.returning),rest[3]}
    view:picture(art,g,self.mon,at,time,self.turned,min(16,t*8))
  elseif self.phase=="light" then
    -- 0x021d4e94 and 0x021d4f0a
    if t>=0xfa and t<0x199 then
      view:picture(art,g,self.mon,{-50,-500+800*min(1,(t-0xfa)/150),10,2},time,true)
    end
    if t>=0xfb and t<0x199 then
      view:picture(art,g,self.theirs,{60,300-670*min(1,(t-0xfb)/150),-10},time,false)
    end
    if t>=arrival then
      view:picture(art,g,self.theirs,{rest[1],rest[2]+height(self,self.ours),rest[3]},
        max(0,t-awake)/60,self.ours and t<arrival+6,t==arrival and 16 or t==arrival+1 and 8 or 0)
    end
  elseif self.phase=="arrive" then
    view:picture(art,g,self.theirs,rest,(self.view.tick-awake+self.ticks-self.arrived)/60,false)
  end
end

function Trade.stage(g,index)
  local self=g.stage
  local lg=love.graphics
  local battle=g.battle
  Trade.advance(self)
  lg.push("all")
  lg.setColor(1,1,1,1)
  if index==1 then
    battle.view=battle.view or require("src.core.game5.battle.View").new(g.cart,battle)
    if self.phase=="light" then self.view:draw() end
    pictures(self,battle.view.art)
    if self.phase=="light" then self.view:particles() end
  else
    if self.phase~="leave" then self.view:lower() end
    if self.lines then
      local View=require("src.core.game5.View")
      View.frame(g,0,0,256,48)
      View.lines(g,self.lines,8,8)
    end
  end
  local light=self.phase=="light" and self.view:light() or 0
  if light>0 then
    lg.setColor(1,1,1,light)
    lg.rectangle("fill",0,0,256,192)
  end
  lg.pop()
end

return Trade
