-- The game board of the Battle Arcade (battle_arcade_game_board.c). Sixteen
-- panels turn over and show an event each, a cursor runs over them, and the
-- button on the touch screen stops it. A does the same. It runs as a child of
-- the Frontier's screen, a step per frame. Where there is one screen it shows
-- the panels, a tap on them presses the button, and SELECT shows the button
-- itself until something else is pressed.
local Art = require("src.core.game4.UiArt")
local Binary = require("src.import.gen5.Binary")
local Events = require("src.core.game4.frontier.ArcadeEvents")
local Page = require("src.core.game4.frontier.Page")
local Save = require("src.core.game4.frontier.Save")
local Sound = require("src.core.game4.field.Sound")
local Widgets = require("src.core.game4.battle.Widgets")
local Board = {CELLS=16,LIMIT=900}
Board.__index = Board
local floor, min = math.floor, math.min
local rooms, props, party = "a/1/8/3", "a/1/8/4", "a/0/2/1"
local turn, shown, tick, stop, press = 1544, 1571, 1509, 1507, 1508
local CLOSED, OPEN = 120, 121
local CURSOR, BACK, WAITING = 35, 32, 2

-- ------- what is on the panels

local function bit(value,n) return floor(value/2^n)%2==1 end

-- BattleArcadeGameBoard_BuildEventPool. These seven also depend on how far the
-- set of seven is: the first four, for one, are never there before its last battle.
local rows={[27]=0,[24]=1,[25]=2,[26]=3,[28]=4,[29]=5,[31]=6}
function Board.pool(cart,round,streak)
  local rounds,streaks=Binary.reader(cart:table("arcade.roundFlags")),Binary.reader(cart:table("arcade.streakFlags"))
  local at=streak>=Save.most and 6 or streak%7
  local pool={}
  for id=0,31 do
    if bit(rounds.u8(id),min(round,6)) and (not rows[id] or bit(streaks.u8(rows[id]),at)) then pool[#pool+1]=id end
  end
  return pool
end

-- BattleArcadeGameBoard_CountEventColors and _FillPanels. gain is what the
-- last battle was worth: it decides how likely each color is.
function Board.fill(cart,round,streak,gain,roll)
  local pool,counts=Board.pool(cart,round,streak),{[0]=0,0,0,0}
  for _,id in ipairs(pool) do counts[Events.color(id)]=counts[Events.color(id)]+1 end
  local limits,odds=Binary.reader(cart:tableAt(84,0x1BA0,4)),Binary.reader(cart:tableAt(84,0x1BD4,20))
  local row=0
  while row<4 and gain<limits.u8(row) do row=row+1 end
  local panels={}
  for i=0,Board.CELLS-1 do
    local chance,color,sum=roll()%100,0,0
    for each=0,3 do
      sum=sum+odds.u8(row*4+each)
      if chance<sum then color=each break end
    end
    local first=0
    for each=0,color-1 do first=first+counts[each] end
    -- Before the seventh battle of the first round there is none that both
    -- would get. The original divides by zero there, which leaves 0, and goes
    -- on to the next color.
    local which=roll()
    first=first+(counts[color]>0 and which%counts[color] or 0)
    local at,tries=first,0
    while Events.color(pool[at+1])~=color and tries<50 do
      at,tries=(at+1)%#pool,tries+1
      if at==first then color=(color+1)%4 end
    end
    panels[i]=tries<50 and pool[at+1] or 0
  end
  return panels
end

-- ------- a turn of the board

-- challenge is one of Arcade.lua's.
function Board.new(app,challenge)
  local self=setmetatable({game=app.game,audio=app.game.audio,cart=app.cart,
    party=challenge.party,foes=challenge.foes,random=challenge.random,roll=challenge.roll,
    looks={},since={},screen=CLOSED,button=WAITING,pushed=0,time=0,left=Board.LIMIT,ticks=0,event=Events.NONE,
    light={main=-16,sub=-16},keys={}},Board)
  self.wait=Binary.reader(app.cart:tableAt(84,0x1BB3,16)).u8(challenge.speed*2)
  self.number=self.roll()
  self.at=self.roll()%Board.CELLS
  self:face()
  self.flow=coroutine.create(function() self:run(challenge) end)
  return self
end

function Board:pause(frames) for _=1,frames or 1 do coroutine.yield() end end
local function effect(self,id) Sound.effect(self,id) end

local function fade(self,out,wait)
  for step=1,6 do
    self:pause(wait)
    local level=-floor((out and step or 6-step)*16/6)
    self.light.main,self.light.sub=level,level
  end
end

-- What the panels show: one sequence for all, or for each its own.
local function look(self,seq)
  for i=0,Board.CELLS-1 do
    local new=seq or self.panels[i]
    if self.looks[i]~=new then self.looks[i],self.since[i]=new,self.time end
  end
end

-- BattleArcadeGameBoard_UpdateCursor
local function advance(self)
  self.ticks=self.ticks+1
  if self.ticks<self.wait then return end
  self.ticks=0
  self.at=self.random and self.roll()%Board.CELLS or (self.at+1)%Board.CELLS
  effect(self,tick)
end

-- The button is a circle in the middle of the touch screen.
local function pressed(self)
  local keys=self.keys
  if keys.a then return true end
  local at=keys.touch
  if type(at)~="table" then return false end
  if self.main=="upper" then return true end
  return (at[1]-128)^2+(at[2]-96)^2<32^2
end

function Board:run(challenge)
  self:pause(4)
  self.panels=Board.fill(self.cart,challenge.round,challenge.streak,challenge.gain,self.roll)
  self:pause(3)
  fade(self,false,3)
  self:pause(12)
  look(self,BACK)
  self.screen=OPEN
  effect(self,turn)
  for step=1,2 do
    self:pause(24)
    look(self,BACK+step)
    effect(self,turn)
  end
  self:pause(24)
  look(self)
  self.running,self.button,self.pushed=true,0,self.time
  effect(self,shown)
  repeat
    self:pause()
    advance(self)
    self.left=self.left-1
    local now=pressed(self)
    if now then
      if self.audio and self.audio.stopEffect then self.audio:stopEffect(Sound.select) end
      effect(self,press)
      self.button,self.pushed=1,self.time
    end
  until now or self.left<=0
  self:pause()
  self.stopped,self.other,self.event=true,nil,self.panels[self.at]
  look(self,self.event)
  effect(self,stop)
  self:pause(31)
  fade(self,true,1)
  self.over=true
end

-- ------- a child of the Frontier's screen

-- Which screen a tap is meant for, and which one is seen where there is one.
function Board:face()
  self.main=(self.game.dualScreen or self.other) and "lower" or "upper"
end

function Board:frame(keys)
  self.time,self.keys=self.time+1,keys
  if not self.game.dualScreen then
    if self.other then
      if next(keys) and not (self.running and pressed(self)) then self.other,self.keys=nil,{} end
    elseif keys.select and not self.stopped then self.other=true end
  end
  local ok,problem=coroutine.resume(self.flow)
  if not ok then error(debug.traceback(self.flow,problem),0) end
  self:face()
  return self.over
end

-- ------- drawing

local function load(self)
  local cart=self.cart
  self.ui,self.pictures=Widgets.new(cart),{}
  self.panel=Page.sprites(cart,props,18,20,19,56)
  self.knob=Page.sprites(cart,props,21,23,22,57)
  self.item=Art.cell(cart,party,20,19,0,21,0)
end
local function picture(self,screen,char,palette)
  self.pictures[screen]=self.pictures[screen] or Art.screen(self.cart,rooms,char,screen,palette,{opaque=true})
  return self.pictures[screen]
end

local function place(i) return 68+40*(i%4),36+40*floor(i/4) end

-- Both teams at the sides don't move. Whoever holds something has a sign.
function Board:draw(g)
  if not self.ui then load(self) end
  g.setColor(1,1,1)
  g.draw(picture(self,self.screen,124,186),0,0)
  for i=0,Board.CELLS-1 do
    if self.looks[i] then
      local x,y=place(i)
      self.panel.draw(self.looks[i],(self.time-self.since[i])/2,x,y)
    end
  end
  local teams={{self.party,16,24},{self.foes,238,246}}
  for _,team in ipairs(teams) do
    for i,one in ipairs(team[1]) do self.ui:icon({species=one.species,form=one.form},team[2]-16,40*i-10,0) end
  end
  if self.running then
    local x,y=place(self.at)
    self.panel.draw(CURSOR,self.time/2,x,y)
  end
  for _,team in ipairs(teams) do
    for i,one in ipairs(team[1]) do if (one.item or 0)>0 then self.item(team[3],10+40*i) end end
  end
end

function Board:lower(g)
  if not self.ui then load(self) end
  g.setColor(1,1,1)
  g.draw(picture(self,125,126,187),0,0)
  self.knob.draw(self.button,(self.time-self.pushed)/2,128,96)
end

return Board
