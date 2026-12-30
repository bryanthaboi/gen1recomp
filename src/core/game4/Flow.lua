-- What the bigger screens of the game are made of: a flow that waits a frame
-- at a time, as the original's steps do, and a picture for each of the two
-- screens. With one screen only one of them is shown: Select or a tap on a
-- free spot turns to the other. The Pokédex and the summary use it.
local Stylus = require("src.core.game4.Stylus")
local Input = require("src.core.Input")
local Flow = {}
local rate = 30 -- src/main.c:95

-- A screen gets these with its other methods.
function Flow.into(screen)
  for name,method in pairs(Flow) do if name~="into" then screen[name]=method end end
end

function Flow:run(flow)
  self.flow=coroutine.create(flow)
  self:resumeFlow()
end

function Flow:resumeFlow()
  local ok,problem=coroutine.resume(self.flow)
  if not ok then error(debug.traceback(self.flow,problem),0) end
end

-- What the flows are made of.
function Flow:wait(frames,each)
  for i=1,frames or 1 do
    if each then each(i) end
    coroutine.yield()
  end
end

-- Waits a frame, then gives the key or the place that was pressed in it.
function Flow:poll()
  self.key,self.tap=nil,nil
  coroutine.yield()
  local key,tap=self.key,self.tap
  if tap and not self.registering and not self:dual() and self.view==1 then
    self.view=2
    return
  end
  if key=="select" and not self:dual() then
    if not (self.turnLanguage and self:turnLanguage()) then self.view=3-self.view end
    return
  end
  if tap then return nil,tap[1],tap[2] end
  return key
end

-- A tap that hit nothing.
function Flow:missed() if not self:dual() then self.view=1 end end
function Flow:dual() return self.game and self.game.dualScreen end

-- From 0, light, to 16, black, in steps of 2 or of 4.
function Flow:fade(to,step)
  local from=self.dark
  step=(to>from and 1 or -1)*(step or 2)
  while self.dark~=to do
    self.dark=self.dark+step
    if step>0 and self.dark>to or step<0 and self.dark<to then self.dark=to end
    self:wait()
  end
end

-- A button is lit for four frames before anything happens.
function Flow:light(name,x,w)
  self.lit={name,x,w}
  self:wait(4)
  self.lit=nil
end

local directions={up=true,down=true,left=true,right=true,l=true,r=true}
-- Held keys repeat after 8 frames, and then every 4.
local function repeated(self)
  local key=self.holding
  if not key then return end
  if not (Input.state and Input:isDown(key)) then self.holding=nil;return end
  self.held=self.held+1
  if self.held>=8 and self.held%4==0 and not self.key then self.key,self.again=key,true end
end

local function step(self)
  self.tick=self.tick+1
  if self.frame then self:frame() end
  if coroutine.status(self.flow)=="suspended" then self:resumeFlow() end
end

function Flow:update(dt)
  if self.begin then self:begin() end
  self.time=self.time+dt*rate
  while self.time>=1-1e-6 and not self.closed do
    self.time=self.time-1
    repeated(self)
    step(self)
  end
end

function Flow:keypressed(key)
  if key=="return" or key=="space" then key="z" elseif key=="backspace" then key="x"
  elseif key=="tab" then key="select" end
  self.key,self.tap,self.again=key,nil,nil
  if directions[key] then self.holding,self.held=key,0 end
end

function Flow:mousepressed(x,y,button)
  if button~=1 then return end
  self.stylus=self.stylus or Stylus.new(self.game)
  self.stylus:press(x/2,y/2)
  self.tap,self.key={x/2,y/2},nil
end

-- The names of the rows and columns of a hit test are those of the original:
-- top, bottom, left and right, all inside.
function Flow.hit(boxes,x,y)
  for i,box in ipairs(boxes) do
    if y>=box[1] and y<=box[2] and x>=box[3] and x<=box[4] then return i end
  end
end

function Flow:shade()
  if self.dark<=0 then return end
  local g=love.graphics
  g.setColor(0,0,0,self.dark/16)
  g.rectangle("fill",0,0,256,192)
  g.setColor(1,1,1)
end

return Flow
