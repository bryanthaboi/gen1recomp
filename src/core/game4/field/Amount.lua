-- The field number pad edits one decimal place at a time, starting with
-- the most significant digit. See field/number_entry.c and SavingsBox_New.
-- Mode "count" picks a number of items and never shows the balances.
local Art = require("src.core.game4.UiArt")
local Font = require("src.core.game4.Font")
local Dialogue = require("src.core.game4.Dialogue")
local Widgets = require("src.core.game4.battle.Widgets")
local Amount = {}
Amount.__index = Amount
local path="a/2/3/6"
local back,confirm,quit=10,11,12

function Amount.new(game,mode,max,done)
  local limit=math.max(0,math.min(999999,math.floor(max)))
  local digits={}
  for i=1,#tostring(limit) do digits[i]=0 end
  return setmetatable({game=game,mode=mode,limit=limit,done=done,digits=digits,
    first=144-16*#digits,place=1,pad=0,time=0,blink=0},Amount)
end

local function position(pad)
  if pad>=back then return 40+88*(pad-back),176 end
  return 32+(pad%5)*48,80+math.floor(pad/5)*48
end

local function move(pad,key)
  if key=="left" or key=="right" then
    local stride=pad>=back and 3 or 5
    local start=pad>=back and back or pad-pad%5
    return start+(pad-start+(key=="left" and -1 or 1))%stride
  elseif key=="up" then
    if pad>=back then return 5+2*(pad-back) end
    return pad>=5 and pad-5 or pad
  elseif key=="down" then
    if pad>=back then return pad end
    if pad<5 then return pad+5 end
    return pad<=6 and back or pad==7 and confirm or quit
  end
  return pad
end

local function effect(self)
  if self.game.effect then self.game:effect("confirm") end
end

local function finish(self,value)
  -- The field script owns both balances. Fire the continuation only once
  -- even if the buffered button repeats before the next field update.
  local done=self.done
  self.done=nil
  done(value)
end

local function activate(self,pad)
  effect(self)
  self.pressed,self.blink,self.flash=pad,4/60,nil
  if pad==back then
    self.place=math.max(1,self.place-1)
  elseif pad==confirm then
    local value=0
    for _,digit in ipairs(self.digits) do value=value*10+digit end
    if value<=self.limit then return finish(self,value) end
    if self.mode=="count" then return finish(self,self.limit) end
    self.balance=true
  elseif pad==quit then
    return finish(self,0)
  else
    self.digits[self.place]=pad
    self.place=math.min(#self.digits,self.place+1)
  end
end

function Amount:keypressed(key)
  if not self.done then return end
  if self.balance then self.balance=false; return end
  if key=="z" or key=="space" then return activate(self,self.pad)
  elseif key=="x" or key=="backspace" then return activate(self,back)
  elseif key=="escape" or key=="start" then self.pad=confirm; effect(self)
  elseif key=="return" then return activate(self,confirm)
  elseif key=="select" then self.balance=self.mode~="count"
  elseif key:match("^%d$") then return activate(self,tonumber(key))
  else
    local nextPad=move(self.pad,key)
    if nextPad~=self.pad then self.pad=nextPad; effect(self) end
  end
end

function Amount:mousepressed(x,y,button)
  if button~=1 or not self.done or x<0 or y<0 or x>=512 or y>=384 then return end
  if self.balance then self.balance=false; return end
  x,y=math.floor(x/2),math.floor(y/2)
  if y>=8 and y<40 then
    local place=math.floor((x-self.first+16)/32)+1
    if self.digits[place] then
      self.place,self.blink,self.flash,self.pressed=place,4/60,place,nil
      effect(self)
    else
      self.balance=self.mode~="count"
    end
    return
  end
  for i=0,quit do
    local cx,cy=position(i)
    local w,h=i>=back and 40 or 24,i>=back and 16 or 24
    if x>=cx-w and x<cx+w and y>=cy-h and y<cy+h then
      self.pad=i
      return activate(self,i)
    end
  end
end

function Amount:update(dt)
  self.time=self.time+dt
  self.blink=math.max(0,self.blink-dt)
end

local function load(self)
  local game=self.game
  local cart=game.cart
  self.text=game.dialogue or Dialogue.new(cart)
  self.font=game.font or Font.new(cart)
  self.bold=Font.new(cart,4)
  self.base=Art.screen(cart,path,9,10,8,{opaque=true})
  self.active=Art.screen(cart,path,9,10,8,{opaque=true,bank=-1})
  self.quads,self.buttons,self.numbers={},{},{}
  for i=0,9 do
    local x,y=position(i)
    self.quads[i]=love.graphics.newQuad(x-24,y-24,48,48,256,192)
  end
  for i=0,5 do self.buttons[i]=Art.cell(cart,path,5,6,i,4) end
  for i=1,20 do self.numbers[i]=Art.cell(cart,path,1,2,i,0) end
  local pal=Widgets.colors(cart,path,8)
  self.label={color=pal[15],shadow=pal[14],align="center"}
end

local function drawBalance(self)
  local g,player,text=love.graphics,self.game.player,self.text
  g.setColor(0,0,0,0.3)
  g.rectangle("fill",0,0,256,192)
  g.setColor(0.18,0.27,0.35)
  g.rectangle("fill",48,44,160,112,5,5)
  g.setColor(1,1,1)
  g.rectangle("fill",51,47,154,106,4,4)
  self.bold:draw(text:message(545,self.mode==0 and 30 or 29),128,53,{align="center"})
  for i,n in ipairs({player.savings or 0,player.money or 0}) do
    self.font:draw(text:message(191,329+i),64,42+i*32)
    self.font:draw(text:message(191,332,{n}),192,58+i*32,{align="right"})
  end
end

function Amount:draw()
  if not self.base then load(self) end
  local g=love.graphics
  local pressed=self.blink>0 and self.pressed
  g.setColor(1,1,1,1)
  g.draw(self.base)
  if pressed and pressed<back then
    local x,y=position(pressed)
    g.draw(self.active,self.quads[pressed],x-24,y-24)
  end
  for i,digit in ipairs(self.digits) do
    local x=self.first+32*(i-1)
    local offset=self.blink>0 and self.flash==i and 11 or 1
    self.numbers[digit+offset](x,24)
    if i==self.place then self.buttons[math.floor(self.time*4)%2](x,36) end
  end
  for pad=back,quit do
    local x,y=position(pad)
    self.buttons[pressed==pad and 5 or 4](x,y)
    self.bold:draw(self.text:message(196,24+pad-back),x,y-8,self.label)
  end
  self.buttons[self.pad<back and 2 or 3](position(self.pad))
  if self.balance then drawBalance(self) end
end

return Amount
