-- The seal shop (ScrCmd_SealMart, sealMartItems). It opens at its goods, has
-- nothing to sell to, and shows no pictures. HeartGold still has it from the
-- games before, but no script of its own opens it. The panels are Mart.lua's.
local Art=require("src.core.game4.UiArt")
local Capsules=require("src.core.game4.BallCapsules")
local Dialogue=require("src.core.game4.Dialogue")
local Font=require("src.core.game4.Font")
local Records=require("src.core.game4.Records")
local Sound=require("src.core.game4.field.Sound")
local SealMart={}
SealMart.__index=SealMart
local path="a/0/6/0"
local price=100
local floor,min,max=math.floor,math.min,math.max
local white={color={1,1,1},shadow={0.29,0.29,0.29},align="center"}
local right={color=white.color,shadow=white.shadow,align="right"}
local stock={[0]={1,8,29,43,15,22,36},{2,9,30,37,44,16,23},{3,10,31,38,45,17,24},{4,25,32,39,46,11,18},
  {26,33,40,47,5,12,19},{27,34,41,48,6,13,20},{7,49,28,42,14,21,35}}
SealMart.stock=stock

function SealMart.new(game,onClose,number)
  return setmetatable({game=game,audio=game.audio,cart=game.cart,player=game.player,onClose=onClose,
    items=assert(stock[number],"Unknown seal shop"),selection=1,page="list",quantity=1,
    text=Dialogue.new(game.cart)},SealMart)
end

local function limit(self) return min(99,floor(self.player.money/price)) end
local function name(self,plural)
  return self.text:message(plural and 16 or 15,select(2,Capsules.seal(self.cart,self.items[self.selection])))
end
local function rows(self) return self.game.dualScreen and 3 or 2 end
local function top(self) return self.game.dualScreen and 36 or 32 end

local function buy(self)
  local p,n=self.player,self.quantity
  Capsules.change(p,self.items[self.selection],n)
  p.money=p.money-n*price
  Records.add(p,36,n*price)
  self.notice=self.text:message(435,23,{name(self,n>1)})
  self.page="list"
  Sound.effect(self,1603)
end

function SealMart:keypressed(key)
  local back=key=="x" or key=="escape" or key=="backspace"
  local confirm=key=="z" or key=="return" or key=="space"
  local dx=key=="left" and -1 or key=="right" and 1 or 0
  local dy=key=="up" and -1 or key=="down" and 1 or 0
  local moved=dx~=0 or dy~=0
  if self.notice then
    if confirm or back then self.notice=nil end
  elseif self.page=="list" then
    if back then
      Sound.effect(self,Sound.cancel)
      return self.onClose()
    elseif confirm then
      Sound.effect(self,Sound.select)
      if limit(self)<1 then self.notice=self.text:message(435,11)
      else self.quantity,self.page=1,"quantity" end
    elseif moved then
      Sound.effect(self,Sound.select)
      self.selection=(self.selection-1+dx+2*dy)%#self.items+1
    end
  elseif self.page=="quantity" then
    if back then
      Sound.effect(self,Sound.cancel)
      self.page="list"
    elseif confirm then
      Sound.effect(self,Sound.select)
      if Capsules.room(self.player,self.items[self.selection])<self.quantity then
        self.page,self.notice="list",self.text:message(435,24)
      else self.page,self.no="confirm",false end
    elseif moved then
      Sound.effect(self,1591)
      if dy~=0 then self.quantity=(self.quantity-1-dy)%limit(self)+1
      else self.quantity=max(1,min(limit(self),self.quantity+10*dx)) end
    end
  elseif back or confirm and self.no then
    self.page="list"
    Sound.effect(self,Sound.prompt)
  elseif confirm then buy(self)
  elseif moved then
    self.no=not self.no
    Sound.effect(self,Sound.select)
  end
end

function SealMart:mousepressed(x,y,button)
  if button~=1 or x<0 or y<0 or x>=512 or y>=384 then return end
  x,y=floor(x/2),floor(y/2)
  if self.notice then return self:keypressed("z") end
  if self.page=="list" then
    local size=2*rows(self)
    local page=floor((self.selection-1)/size)
    if y>=top(self) and y<top(self)+20*size then
      local i=page*size+floor((y-top(self))/40)*2+floor(x/128)+1
      if self.items[i] then self.selection=i; return self:keypressed("z") end
    elseif y>=156 then
      if x>=184 then return self:keypressed("x") end
      local to=x<64 and page-1 or x>=96 and page+1 or page
      if to~=page and to>=0 and to*size<#self.items then
        self.selection=to*size+1
        Sound.effect(self,Sound.select)
      end
    end
  elseif y>=148 and y<184 then
    if self.page=="confirm" then
      if math.abs(x-64)>40 and math.abs(x-192)>40 then return end
      self.no=x>=128
      return self:keypressed("z")
    end
    if math.abs(x-50)<=32 then return self:keypressed("z") end
    if math.abs(x-204)<=32 then return self:keypressed("x") end
  elseif self.page=="quantity" and y>=54 and y<94 then
    if x<68 then return self:keypressed("down") end
    if x>188 then return self:keypressed("up") end
  end
end

function SealMart:update() end

local function load(self)
  local cart=self.cart
  self.font=Font.new(cart)
  self.base=Art.screen(cart,path,16,17,15,{opaque=true})
  self.quantityBg=Art.screen(cart,path,16,20,15,{opaque=true})
  self.counter=Art.screen(cart,path,16,19,15)
  self.amount=love.graphics.newQuad(96,100,160,48,256,192)
  self.slot=Art.screen(cart,path,16,18,15)
  self.card=love.graphics.newQuad(0,36,128,40,256,192)
  self.highlight=Art.cell(cart,path,23,24,0,22,1)
  self.button=Art.cell(cart,path,23,24,6,22,0)
  self.wide=Art.cell(cart,path,23,24,20,22,0)
  self.cursor=Art.cell(cart,path,23,24,21,22,1)
end

local function window(self,text)
  local g,f=love.graphics,self.font
  g.setColor(1,1,1,1)
  local lines=f:wrap(text,222)
  local y=182-16*#lines
  g.rectangle("fill",4,y-4,248,16*#lines+8,5,5)
  f:draw(table.concat(lines,"\n"),16,y)
end

local function drawList(self)
  local g,f=love.graphics,self.font
  local size=2*rows(self)
  local page=floor((self.selection-1)/size)
  for i=0,size-1 do
    local id=self.items[page*size+i+1]
    if id then
      local x,y=128*(i%2),top(self)+40*floor(i/2)
      g.draw(self.slot,self.card,x,y)
      f:draw(self.text:message(15,(select(2,Capsules.seal(self.cart,id)))),x+32,y+3)
      f:draw(self.text:message(435,18,{price}),x+116,y+20,{align="right"})
      if page*size+i+1==self.selection then self.highlight(x+48,y+20) end
    end
  end
  local pages=math.ceil(#self.items/size)
  if page>0 then f:draw("←",32,165,white) end
  f:draw(self.text:message(435,43,{page+1,pages}),80,165,white)
  if page+1<pages then f:draw("→",128,165,white) end
  self.button(220,173)
  f:draw(self.text:message(435,17),220,165,white)
end

function SealMart:draw()
  if not self.font then load(self) end
  local g,f=love.graphics,self.font
  g.setColor(1,1,1,1)
  g.draw(self.page=="list" and self.base or self.quantityBg)
  f:draw(self.text:message(435,30).."   "..self.text:message(435,31,{self.player.money}),242,8,right)
  if self.page=="list" then drawList(self)
  else
    local id=self.items[self.selection]
    f:draw(name(self),145,64,{align="center"})
    f:draw(self.text:message(435,35).." "..(Capsules.counts(self.player)[id] or 0),38,116,{align="center"})
    g.draw(self.counter,self.amount,96,100)
    f:draw(floor(self.quantity/10).."  "..self.quantity%10,152,116,{align="center"})
    f:draw(self.text:message(435,38,{self.quantity*price}),237,116,{align="right"})
    if self.page=="quantity" then
      local prompt=self.text:message(435,12,{name(self)})
      if f:width(prompt)>248 then prompt=prompt:match("%? (.+)") or prompt end
      f:draw(prompt,128,36,white)
      for _,at in ipairs({{34,74},{222,74},{50,165},{204,165}}) do self.button(at[1],at[2]) end
      f:draw(self.text:message(802,39),50,157,white)
      f:draw(self.text:message(435,17),204,157,white)
      f:draw("-",34,66,white)
      f:draw("+",222,66,white)
    else
      f:draw(self.text:message(435,14,{self.quantity,self.quantity*price}),128,36,white)
      self.wide(64,165)
      self.wide(192,165)
      self.cursor(self.no and 192 or 64,165)
      f:draw(self.text:message(191,42),64,157,white)
      f:draw(self.text:message(191,43),192,157,white)
    end
  end
  if self.notice then window(self,self.notice) end
end
return SealMart
