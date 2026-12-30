-- Ring Drop: one Pokémon of each team in a ring, and out goes whoever is
-- pushed over its edge (pokeathlon_ring_drop.c). Dragged, the player's own
-- walks after the stylus; a flick makes it dash, a tap jump, and the button
-- at the top changes it for the next.
--
-- RingDropMon has the rules for one Pokémon, RingDropMind what the computer
-- does with its own, RingDropScreen everything that is seen and heard.
local Binary=require("src.import.gen5.Binary")
local Data=require("src.core.game4.pokeathlon.Data")
local Hud=require("src.core.game4.pokeathlon.Hud")
local Mons=require("src.core.game4.pokeathlon.Mons")
local Stylus=require("src.core.game4.pokeathlon.Stylus")
local Math=require("src.core.game4.pokeathlon.events.RingDropMath")
local Mind=require("src.core.game4.pokeathlon.events.RingDropMind")
local Mon=require("src.core.game4.pokeathlon.events.RingDropMon")
local Screen=require("src.core.game4.pokeathlon.events.RingDropScreen")
local Course -- loaded late, it loads the events
local floor,min,abs=math.floor,math.min,math.abs
local one=Math.one
local Event={number=7,built=true}
local Scene={}
Scene.__index=Scene

local ticks=1800
local radius=80 -- how near a touch has to be
local quick=7 -- so many ticks a tap or a flick may take

function Event.words(ui,score) return ui:text(309,298,{score}) end

local function member(ui,rows,bumps,mon,team)
  local s,wide=mon.stats,mon.file.wide
  local function row(n,star) return rows.s32((n*5+star)*4)*one end
  -- What a jump does comes from the last row twice; the one before it is
  -- never read, on the cartridge either.
  return {mon=Mons.new(ui,mon,team),power=floor(row(0,s[Data.power])/10),damage=floor(row(1,s[Data.power])/10),
    stamina=row(2,s[Data.skill]),speed=floor(row(3,s[Data.stamina])/10),press=floor(row(5,s[Data.jump])/10),
    jump=s[Data.jump],offset=bumps.s32((wide-1)*8),radius=bumps.s32((wide-1)*8+4)%256}
end

function Event.new(ui,course)
  Course=Course or require("src.core.game4.pokeathlon.Course")
  local self=setmetatable({ui=ui,course=course,random=ui.random,phase="fade",timer=ticks,mons={},minds={},contacts={},
    pen={frames=0,last=0,x=0,y=0,fromX=0,fromY=0},shaking=0},Scene)
  local rows=Binary.reader(ui.cart:member("a/1/7/0",9))
  local bumps=Binary.reader(ui.cart:member("a/1/7/0",19))
  for team=1,Data.teams do
    local members={}
    for i,mon in ipairs(course.teams[team].mons) do members[i]=member(ui,rows,bumps,mon,team) end
    self.mons[team]=Mon.new(self,team,members)
    self.contacts[team]={}
  end
  for team=2,Data.teams do self.minds[team-1]=Mind.new(self,self.mons[team]) end
  self.screen=Screen.new(self)
  self.stylus=Stylus.new(ui,{x=72,y=90,speed=5})
  self.hud=Hud.new(ui,{event=7,start={Mon.start[1]}})
  -- It begins out of white, both screens at once.
  ui.wiped.top,ui.wiped.bottom=nil,nil
  ui.light.top,ui.light.bottom=1,1
  ui:dim(0,6)
  return self
end

function Scene:count(team,n,name) Course.count(self.course,team,n,name) end
function Scene:forget(team) self.contacts[team]={} end

-- ------- the player

local function onButton(x,y) return x>=104 and x<160 and y<32 end

-- What the stylus does is played on the next tick, as on the cartridge.
function Scene:read()
  local pen=self.stylus:tick()
  local x,y,down=floor(pen.x),floor(pen.y),pen.down
  if self.press then
    -- B stands for a touch on the button.
    x,y,down=128,16,true
    self.press=self.press>1 and self.press-1 or nil
  end
  if down and not self.wasDown then self.course.instructions=min(9999,self.course.instructions+1) end
  self.wasDown=down
  self.input=down and {x,y} or nil
end
function Scene:key(name)
  if name=="x" and self.phase=="play" and not self.wasDown then self.press=2 end
end

function Scene:control()
  local pen,input=self.pen,self.input
  if input then
    pen.x,pen.y=input[1],input[2]
    pen.began=not pen.down
    if pen.began then pen.fromX,pen.fromY=pen.x,pen.y end
    pen.down,pen.frames=true,pen.frames+1
  elseif pen.down then
    pen.last,pen.frames,pen.began,pen.down=pen.frames,0,false,false
    pen.up=true
  end
end

-- How the button looks: 0 ready, 1 ready and it is time, 3 not now; 2 and 4
-- the same while it is pressed.
function Scene:button()
  local mon,pen=self.mons[1],self.pen
  local status=3
  if mon:canSwitch() then status=floor(mon:now().left/one)<30 and 1 or 0 end
  if onButton(pen.x,pen.y) then
    if pen.began then status=status==3 and 4 or 2
    elseif pen.down then return end
  end
  mon.status=status
end

function Scene:command()
  local mon,pen=self.mons[1],self.pen
  local px,py=floor(mon.x/one),floor(mon.y/one)
  if pen.began then
    if onButton(pen.x,pen.y) then
      if mon:canSwitch() then mon:startSwitch() end
    elseif not mon.switching and mon.state~="fallOut"
      and Math.length(pen.x*one-mon.x,pen.y*one-mon.y)<=radius*one then pen.holds=true end
  elseif pen.down then
    if pen.holds then
      if mon.state=="fallOut" then pen.holds=false
      elseif abs(pen.x-px)>1 or abs(pen.y-py)>1 then mon.tx,mon.ty=pen.x*one,pen.y*one end
    end
  elseif pen.up then
    if pen.holds and (mon.state=="stand" or mon.state=="return") and not mon.exhausted and not mon.switching
      and pen.last<=quick then
      local far=Math.length((pen.x-pen.fromX)*one,(pen.y-pen.fromY)*one)
      if far<=4*one then mon.target,mon.wantsJump=nil,true
      elseif far>12*one then mon.target,mon.wantsJump={pen.x,pen.y},false end
    end
    pen.holds,pen.up=false,false
  end
end

-- ------- the ring

function Scene:collide()
  for i=1,Data.teams do
    local a=self.mons[i]
    if a:canCollide() and a.stop<=0 then
      for j=i+1,Data.teams do
        local b=self.mons[j]
        if b:canCollide() and a:touches(b) then
          local known=self.contacts
          if known[i][j] and not a.pushed then known[i][j],known[j][i]=nil,nil end
          if not known[i][j] then
            local dx,dy=a.x-b.x,a.y-b.y
            if dx==0 and dy==0 then dx=self.random(0,63)-32;dy=self.random(0,63)-32 end
            dx,dy=Math.normal(dx,dy)
            local pushed=a:push(b,dx,dy)
            pushed=b:push(a,-dx,-dy) or pushed
            a:react();b:react()
            if pushed then known[i][j],known[j][i]=true,true end
          end
        end
      end
    end
  end
end

function Scene:update()
  self.timer=self.timer-1
  self:control()
  self:button()
  -- The pictures say when a change of places is through.
  for team,mon in ipairs(self.mons) do
    if mon.switching then
      local ready=self.screen:changed(team)
      if mon.change=="out" and ready=="out" then
        mon:next();mon:place()
        mon.change="in"
      elseif mon.change=="in" and ready=="in" then
        mon.switching,mon.change=false,nil
        mon:set("return")
      end
    end
  end
  for _,mind in ipairs(self.minds) do mind:tick() end
  for team,mon in ipairs(self.mons) do
    if team==1 then self:command() end
    mon:tick()
  end
  self:collide()
  for _,mon in ipairs(self.mons) do mon:recover() end
  for _,mon in ipairs(self.mons) do
    if mon.mark>0 then mon.mark=mon.mark-1 else mon.hit,mon.hitBy=nil,nil end
  end
  self.screen:update()
end

-- ------- the event

-- A touch shorter than a tick still counts as one.
function Scene:touch(x,y) self.tap={x=x,y=y} end
function Scene:tick()
  local ui,phase=self.ui,self.phase
  ui.held,self.tap=ui.held or self.tap,nil
  self.screen:tick()
  if phase=="fade" then
    if next(ui.fades) then return end
    self.phase,phase="count","count"
  end
  if phase=="count" then
    if self.hud:begin() then self.phase="play" end
  elseif phase=="play" then
    self:update()
    self.hud:left(self.timer)
    if self.timer==0 then self.phase="finish";self.screen.frozen=true
    else self:read() end
  elseif phase=="finish" then
    local over=self.hud:finish(function() self.shown=self.mons[1].score;return self.shown end)
    if over and not self.screen.shake then self.phase="out";ui:dim(-1,6) end
  elseif not next(ui.fades) then
    self.result,self.done={},true
    for team,mon in ipairs(self.mons) do self.result[team]=mon.score end
  end
end

function Scene:bottom() self.screen:bottom() end
function Scene:top() self.screen:top() end

return Event
