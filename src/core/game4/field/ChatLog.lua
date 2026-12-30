-- What was said in the Union Room, the last 30 sentences (union_chat_log.c).
-- It takes the place of the menu on the lower screen, and its own place on a
-- single one. Without anyone around it holds the player's own sentences.
local Actors=require("src.core.game4.Actors")
local Art=require("src.core.game4.UiArt")
local Input=require("src.core.Input")
local Movement=require("src.core.game4.field.Movement")
local ChatLog={}
ChatLog.__index=ChatLog
local path="a/0/7/3"
local shown=3
local click,close=1509,1532
local white={color={1,1,1},shadow={82/255,82/255,90/255}}
local ink={color={82/255,82/255,90/255},shadow={165/255,165/255,173/255}}

function ChatLog.new(game,entries,done)
  return setmetatable({game=game,entries=entries,done=done,time=0,
    scroll=math.max(0,#entries-shown),press={0,0,0}},ChatLog)
end

local function leave(self)
  local done=self.done
  self.done=nil
  if done then done() end
end

local function turn(self,by)
  self.arrow,self.held=by<0 and 1 or 2,4
  local to=self.scroll+by
  if to<0 or to>#self.entries-shown then return end
  self.scroll=to
  self.game:effect(click)
end

function ChatLog:keypressed(key)
  if key=="escape" or key=="x" then return leave(self) end
  if key=="up" or key=="left" then turn(self,-1) elseif key=="down" or key=="right" then turn(self,1) end
end

function ChatLog:mousepressed(x,y)
  x,y=x/2,y/2
  if y<15 and x<232 then
    self.game:effect(close)
    return leave(self)
  end
  if x>=232 then
    if y<32 and x<248 then return turn(self,-1) elseif y>=160 and x<248 then return turn(self,1) end
    local count=#self.entries-2
    if y>=48 and y<144 and count>1 then
      self.scroll=math.min(count-1,math.floor((y-48)/math.floor(96/count)))
    end
    return
  end
  local row=math.floor((y-16)/56)+1
  if row>=1 and row<=shown and self.entries[self.scroll+row] then
    self.touched,self.held=row,6
    self.game:effect(click)
  end
end

function ChatLog:update(dt)
  -- L and R turn the pages of the original.
  if Input:wasPressed("l") then turn(self,-1) elseif Input:wasPressed("r") then turn(self,1) end
  self.time=self.time+dt*Movement.rate
  while self.time>=1 do
    self.time=self.time-1
    if self.held then
      self.held=self.held-1
      if self.held<=0 then self.held,self.arrow,self.touched=nil,nil,nil end
    end
    for i=1,shown do
      self.press[i]=math.max(0,math.min(5,self.press[i]+(self.touched==i and 1 or -1)))
    end
  end
end

local function load(self)
  local cart=self.game.cart
  self.base=Art.screen(cart,path,2,4,0,{opaque=true})
  self.rows=Art.screen(cart,path,2,3,0,{opaque=true,height=384})
  self.quads={}
  for i=0,5 do self.quads[i]=love.graphics.newQuad(0,64*i,256,56,256,384) end
  self.arrows,self.pressed={},{}
  for i=1,2 do
    self.arrows[i],self.pressed[i]=Art.cell(cart,path,5,6,3+i,1),Art.cell(cart,path,5,6,1+i,1)
  end
  self.thumb=Art.cell(cart,path,5,6,6,1)
end

function ChatLog:draw()
  if not self.base then load(self) end
  local g,game=love.graphics,self.game
  local font=game.hud.font
  g.setColor(1,1,1)
  g.draw(self.base)
  for i=1,shown do
    local entry=self.entries[self.scroll+i]
    if entry then
      local top=56*i-40
      local girl=entry.sprite==Actors.female
      g.setColor(1,1,1)
      g.draw(self.rows,self.quads[(girl and 3 or 0)+math.floor(self.press[i]/2)],0,top)
      font:draw(entry.name,8,top+9,white)
      local y=top+24
      for line in (entry.text.."\n"):gmatch("(.-)\n") do
        font:draw(line,16,y,ink)
        y=y+16
      end
    end
  end
  g.setColor(1,1,1)
  for i=1,2 do (self.arrow==i and self.pressed or self.arrows)[i](232,160*(i-1)) end
  if #self.entries>shown then
    self.thumb(232,48+math.floor(self.scroll*96/(#self.entries-shown)))
  end
  game.hud.regular:draw(game.dialogue:message(738,219,nil,true),64,0,white)
end

return ChatLog
