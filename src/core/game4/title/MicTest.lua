-- The microphone test of the title screen (overlay_mic_test.c, a/1/7/6).
-- Loudspeakers show how loud it is, and notes rise from the middle.
local Chatot=require("src.core.game4.Chatot")
local Screen=require("src.core.game4.mail.Screen")
local Art=require("src.core.game4.UiArt")
local MicTest=Screen.class()
MicTest.pace=1 -- overlay_mic_test.c:644
local g=love and love.graphics
local path,bank="a/1/7/6",234
local function art(first) return {path=path,colors=first,tiles=first+1,cells=first+2,anims=first+3} end
local speaker,middle,note,back=art(6),art(10),art(14),art(18)
local rad=math.rad

-- 256 samples of 8056 a second make one reading: from 128 for silence up.
local block,speed=256,8056
function MicTest.level(volume)
  return volume<=140 and 0 or volume<=152 and 1 or volume<=166 and 2 or volume<=187 and 3 or 4
end

local function spawn(self)
  for i=1,3 do
    if not self.notes[i] then
      local pace=(math.random(0,4097)+4915)/4096
      local angle=rad(math.random(60,121))
      self.notes[i]={x=128,y=64,dx=pace*math.cos(angle),dy=-pace*math.sin(angle),
        wide=math.random(6,21),turn=0,delay=1}
      return
    end
  end
end

-- The volume falls back slowly after a loud moment.
function MicTest:reading(volume)
  local level
  if self.volume<volume then level,self.volume,self.rose=MicTest.level(volume),volume,true
  else level,self.volume=MicTest.level(self.volume),self.volume-2 end
  self.loud=level
  if level==0 then self.singing=nil;return end
  if self.rose then self.singing,self.rose=self.tick,nil end
  local any=self.notes[1] or self.notes[2] or self.notes[3]
  if any then self.left=self.left-1 end
  if not any or self.left==0 then
    spawn(self)
    if any then self.left=10 end
  end
end

local function listen(self)
  local recorder=self.recorder
  if not recorder or not recorder:poll() then return end
  local list,count=recorder.samples,math.floor(block*recorder.rate/speed)
  while self.read+count<=#list do
    local sum=0
    for i=1,count do sum=sum+math.abs(list[self.read+i]) end
    self.read=self.read+count
    self:reading(math.floor(128+128*sum/count))
  end
  -- Nothing of what was said is kept.
  local rest={}
  for i=self.read+1,#list do rest[#rest+1]=list[i] end
  recorder.samples,self.read=rest,0
end

local function rise(self)
  for i=1,3 do
    local n=self.notes[i]
    if n and n.delay then n.delay=nil
    elseif n then
      n.x,n.y,n.turn=n.x+n.dx,n.y+n.dy,(n.turn+6)%360
      if n.y<-16 then self.notes[i]=nil end
    end
  end
end

function MicTest:run()
  self.volume,self.loud,self.notes,self.left,self.read=0,0,{},10,0
  self:fade(false,6)
  self.recorder=Chatot.recorder()
  repeat
    self.frames()
    listen(self)
    rise(self)
  until self.key=="x" or Screen.inside(self.touch,184,160,64,32)
  self:effect(Screen.select)
  if self.recorder then self.recorder:finish() end
  self.pushed=self.tick
  for _=1,16 do self.frames();rise(self) end
  self:fade(true,6)
end

function MicTest.open(game,done) return Screen.open(MicTest,game,{},done) end

local function words(self,id,x,y,font,colors,ink,shadow)
  local c=self:colors(path,colors)
  self:font(font):draw(self.text:message(bank,id,nil,true),x,y,{color=c[ink],shadow=c[shadow]})
end
local function button(self)
  self:sprite(back,self.pushed and 1 or 0,216,176,self.pushed and self.tick-self.pushed)
  words(self,2,192,168,4,1,14,15)
end
function MicTest:drawUpper()
  g.draw(self:picture("upper",Art.screen,path,2,3,0,{opaque=true}))
  for _,x in ipairs({64,192}) do
    g.push()
    g.translate(x,96)
    -- The left one is turned around.
    if x==64 then g.scale(-1,1) end
    self:sprite(speaker,self.loud,0,0)
    g.pop()
  end
  self:sprite(middle,self.singing and 1 or 0,128,96,self.singing and self.tick-self.singing)
  for i=1,3 do
    local n=self.notes[i]
    if n and not n.delay then self:sprite(note,0,math.floor(n.x)+math.floor(math.sin(rad(n.turn))*n.wide),math.floor(n.y)) end
  end
  words(self,0,8,8,0,0,15,2)
end
function MicTest:drawLower()
  -- With one screen the loudspeakers matter more than the request.
  if not self.game.dualScreen and self.recorder and self.recorder.heard then
    self:drawUpper()
    return button(self)
  end
  g.draw(self:picture("lower",Art.screen,path,4,5,1,{opaque=true}))
  words(self,1,40,64,0,1,15,2)
  button(self)
end

return MicTest
