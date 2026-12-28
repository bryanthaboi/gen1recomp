-- Badge tiers and secondary counters from scrcmd_mart.c. The panels are those
-- of touch_mart_app. With one screen the description from the upper one takes
-- the place of the third row, as in the Bag.
local Art = require("src.core.game4.UiArt")
local Bag = require("src.core.game4.Bag")
local Dialogue = require("src.core.game4.Dialogue")
local Font = require("src.core.game4.Font")
local Inventory = require("src.core.game4.Inventory")
local Records = require("src.core.game4.Records")
local Sound = require("src.core.game4.field.Sound")
local Mart = {}
Mart.__index = Mart
local path = "a/0/6/0"
local white = {color={1,1,1},shadow={0.29,0.29,0.29},align="center"}
local right = {color=white.color,shadow=white.shadow,align="right"}
local stock = {
  {4,0},{3,3},{2,5},{17,0},{26,1},{25,5},{24,7},{23,8},{28,3},
  {18,0},{22,0},{21,1},{19,1},{20,1},{27,5},{78,1},{79,1},{76,3},{77,5},
}

-- The second clerk's stock, by the counter number the script passes.
local counters = {
  [0]={146,14},{141,14,6},{140,14,6},{17,26,25,24,28,18,22,19,20,21,27},
  {4,3,2,78,63,79,76,77,137,138,139,145},{59,57,58,55,56,60,61,62},{46,47,49,52,48,45},
  {397,344,381,410,343,360,349,379,365,352,341,342},{36,34,35,37},{146,14,6},{143,14,6},
  {17,26,25,27,28},{146,6,13},{2,77,25,24,23,28,27},{146,8,13,15},{146,13,15},{144,13,15},{146,15},
  {17,26,25,24,28,18,22,19,20,21,27},{4,3,2,78,63,79,76,77,137,138,139,145},
  {348,354,414,405,339,368,347,355,403,382,399,406},{146,141,140},{59,57,58,55,56,60,61,62},
  {46,47,49,52,48,45},{142,13,15},{142,8,15},{142,6,14},{63,30,31,32,79,143},{86,4,17},
  {3,26,25,18,22,76,28,146},
}

function Mart.stock(p,clerk)
  if type(clerk)=="number" then return assert(counters[clerk],"Unknown Mart counter "..clerk) end
  if clerk=="early" or (p.map==68 and not p.eggReturned) then return {17,18,22} end
  local list={}
  for _,entry in ipairs(stock) do
    if (p.badges or 0)>=entry[2] then list[#list+1]=entry[1] end
  end
  return list
end

-- Some shops have words of their own (std_special_mart): the pharmacy, the
-- Bitter Merchant, Mahogany Town and Mt. Moon Square.
local manners = {[0x16F]=1,[0x170]=2,[0x171]=3,[0x18A]=4}
function Mart.manner(p)
  for flag,manner in pairs(manners) do if p.flags and p.flags[tostring(flag)] then return manner end end
  return 0
end

function Mart.new(cart,p,onClose,clerk)
  local text = Dialogue.new(cart)
  -- The shops with their own words have greeted the player already.
  local greeting = Mart.manner(p)==0 and text:message(40,38) or nil
  return setmetatable({greeting=greeting,cart=cart,player=p,onClose=onClose,clerk=clerk,selection=1,
    text=text,choice=1,actions={text:message(191,321),text:message(191,322),text:message(191,323)},
    cancel=text:message(435,17),page="welcome",quantity=1},Mart)
end

local function price(self,id) return Inventory.price(self.cart,id) end

local function populate(self)
  self.items=Mart.stock(self.player,self.clerk)
  self.selection=math.max(1,math.min(self.selection,#self.items))
  self.page="list"
end

-- Room in the Bag is only looked at once a number is chosen.
local function limit(self)
  local id = self.items[self.selection]
  return math.min(99,math.floor((self.player.money or 3000)/price(self,id)))
end

-- With two screens there is room for three rows of goods.
local function dual(self) return self.game and self.game.dualScreen end
local function rows(self) return dual(self) and 3 or 2 end
local function top(self) return dual(self) and 36 or 32 end

local function transact(self)
  local id,n,p = self.items[self.selection],self.quantity,self.player
  local amount = n*price(self,id)
  if n<1 or n>limit(self) then return end
  if not Inventory.add(p,id,n) then return end
  p.money=(p.money or 3000)-amount
  local pocket=self.text:message(226,Inventory.pocket(id)-1)
  self.notice=self.text:message(435,15,{self.text:message(n==1 and 222 or 224,id),pocket})
  Records.add(p,36,amount)
  self.bonus=id==4 and n>=10
  Sound.effect(self,1603)
  self.page="receipt"
end

local function greet(self)
  self.page,self.greeting="welcome",self.text:message(435,6+Mart.manner(self.player))
end

-- Selling is up to the Bag, which opens for it.
local function sell(self)
  local bag=Bag.new(self.cart,self.player,function()
    self.bag=nil
    greet(self)
  end)
  bag.audio,bag.game,bag.selling=self.audio,self.game,true
  if self.game then bag:recall() end
  self.bag=bag
end

function Mart:keypressed(key)
  if self.bag then return self.bag:keypressed(key) end
  local back=key=="x" or key=="escape" or key=="backspace"
  local confirm=key=="z" or key=="return" or key=="space"
  local up,down,left,right=key=="up",key=="down",key=="left",key=="right"
  if self.notice then
    if confirm or back then
      self.notice=nil
      if self.bonus then
        -- The Premier Ball comes after the thanks, if there is room for it.
        self.bonus=nil
        if Inventory.add(self.player,12) then
          Records.add(self.player,51)
          self.notice=self.text:message(435,20)
          return
        end
      end
      if self.page=="receipt" then populate(self) end
    end
  elseif self.page=="welcome" then
    if back or (confirm and self.choice==3) then Sound.effect(self,Sound.cancel);return self.onClose() end
    if up or down or confirm then Sound.effect(self,Sound.select) end
    if confirm then
      if self.choice==2 then return sell(self) end
      self.selection=1
      populate(self)
    elseif up or down then self.choice=(self.choice-1+(up and -1 or 1))%3+1 end
  elseif self.page=="list" then
    if back or (#self.items==0 and confirm) then
      greet(self)
      Sound.effect(self,Sound.cancel)
    elseif #self.items==0 then return
    elseif confirm then
      Sound.effect(self,Sound.select)
      if limit(self)<1 then
        self.notice=self.text:message(435,11)
      else
        self.quantity,self.page=1,"quantity"
      end
    elseif up or down or left or right then
      Sound.effect(self,Sound.select)
      local stride=#self.items==2 and 1 or 2
      local delta=up and -stride or down and stride or left and -1 or 1
      self.selection=(self.selection-1+delta)%#self.items+1
    end
  elseif self.page=="quantity" then
    if back or confirm then Sound.effect(self,back and Sound.cancel or Sound.select)
    elseif up or down or left or right then Sound.effect(self,1591) end
    if back then self.page="list"
    elseif confirm then
      local id=self.items[self.selection]
      if Inventory.space(self.player,id)<self.quantity then
        self.page,self.notice="list",self.text:message(435,16)
      else self.page,self.no="confirm",false end
    elseif up or down then self.quantity=(self.quantity-1+(up and 1 or -1))%limit(self)+1
    elseif left or right then self.quantity=math.max(1,math.min(limit(self),self.quantity+(left and -10 or 10))) end
  elseif self.page=="confirm" then
    if back or (confirm and self.no) then self.page="list";Sound.effect(self,Sound.prompt)
    elseif confirm then transact(self)
    elseif up or down or left or right then self.no=not self.no;Sound.effect(self,Sound.select) end
  end
end

function Mart:mousepressed(x,y,button)
  if self.bag then return self.bag:mousepressed(x,y,button) end
  if button~=1 or x<0 or y<0 or x>=512 or y>=384 then return end
  x,y=math.floor(x/2),math.floor(y/2)
  if self.notice then return self:keypressed("z") end
  if self.page=="welcome" then
    local i=math.floor((y-36)/40)+1
    if self.actions[i] and x>=64 and x<192 then
      self.choice=i
      return self:keypressed("z")
    end
  elseif self.page=="list" then
    local size=2*rows(self)
    local page=math.floor((self.selection-1)/size)
    if y>=top(self) and y<top(self)+20*size then
      local i=page*size+math.floor((y-top(self))/40)*2+math.floor(x/128)+1
      if self.items[i] then self.selection=i; return self:keypressed("z") end
    elseif y>=156 then
      if x>=184 then return self:keypressed("x")
      elseif x<64 and page>0 then self.selection=(page-1)*size+1
      elseif x>=96 and (page+1)*size<#self.items then self.selection=(page+1)*size+1 end
      if page~=math.floor((self.selection-1)/size) then Sound.effect(self,Sound.select) end
    end
  elseif y>=148 and y<184 then
    if self.page=="confirm" then
      if math.abs(x-64)>40 and math.abs(x-192)>40 then return end
      self.no=x>=128
      return self:keypressed("z")
    end
    if math.abs(x-50)<=32 then return self:keypressed("z") end
    if math.abs(x-204)<=32 then return self:keypressed("x") end
  elseif self.page=="quantity" then
    if y>=54 and y<94 then
      if x<68 then return self:keypressed("down") end
      if x>188 then return self:keypressed("up") end
    end
  end
end

local function load(self)
  local cart=self.cart
  self.font=Font.new(cart)
  self.base=Art.screen(cart,path,16,17,15,{opaque=true})
  self.plain=Art.screen(cart,path,16,21,15,{opaque=true})
  self.quantityBg=Art.screen(cart,path,16,20,15,{opaque=true})
  self.counter=Art.screen(cart,path,16,19,15)
  self.amount=love.graphics.newQuad(96,100,160,48,256,192)
  self.slot=Art.screen(cart,path,16,18,15)
  self.upper=Art.screen(cart,path,0,2,1)
  self.about=love.graphics.newQuad(0,136,256,56,256,192)
  self.card=love.graphics.newQuad(0,36,128,40,256,192)
  self.highlight=Art.cell(cart,path,23,24,0,22,1)
  self.button=Art.cell(cart,path,23,24,6,22,0)
  self.wide=Art.cell(cart,path,23,24,20,22,0)
  self.cursor=Art.cell(cart,path,23,24,21,22,1)
end

function Mart:update(dt) if self.bag then self.bag:update(dt) end end

local function window(self,text)
  local g,f=love.graphics,self.font
  g.setColor(1,1,1,1)
  local lines=f:wrap(text,222)
  local y=182-16*#lines
  g.rectangle("fill",4,y-4,248,16*#lines+8,5,5)
  f:draw(table.concat(lines,"\n"),16,y)
end

-- MartData_PrintItemDescription: what the chosen goods are for. Without it a
-- machine is only a number.
local function describe(self,id)
  if not id then return end
  local g,two=love.graphics,dual(self)
  if two then self.game:screen(1) end
  local down=two and 0 or 109-141
  g.draw(self.upper,self.about,0,136+down)
  local icon=Inventory.icon(self.cart,id)
  if icon then g.draw(icon,6,156+down) end
  local lines=self.font:wrap(self.text:message(221,id),212)
  self.font:draw(table.concat(lines,"\n",1,math.min(#lines,3)),40,144+down,
    {color=white.color,shadow=white.shadow})
  if two then self.game:screen(2) end
end

function Mart:draw()
  if self.bag then return self.bag:draw() end
  if not self.font then load(self) end
  local g,f=love.graphics,self.font
  local welcome,list=self.page=="welcome", self.page=="list"
  g.setColor(1,1,1,1)
  g.draw(welcome and self.plain or list and self.base or self.quantityBg)
  if not welcome then f:draw(self.actions[self.choice],12,8,{color=white.color,shadow=white.shadow}) end
  f:draw(self.text:message(435,30).."   "..self.text:message(435,31,{self.player.money or 3000}),242,8,right)
  if welcome then
    for i,name in ipairs(self.actions) do
      local y=i*40-4
      g.draw(self.slot,self.card,64,y)
      if self.choice==i then self.highlight(112,y+20) end
      f:draw(name,128,y+12,{align="center"})
    end
    if self.greeting then window(self,self.greeting) end
  elseif list then
    local size=2*rows(self)
    Bag.drawGrid(self,rows(self),top(self),function(id) return self.text:message(435,18,{price(self,id)}) end)
    describe(self,self.items[self.selection])
    local pages=math.max(1,math.ceil(#self.items/size))
    local page=math.ceil(self.selection/size)
    if page>1 then f:draw("←",32,165,white) end
    f:draw(self.text:message(435,43,{page,pages}),80,165,white)
    if page<pages then f:draw("→",128,165,white) end
    self.button(220,173)
    f:draw(self.cancel,220,165,white)
  else
    local id = self.items[self.selection]
    local icon=Inventory.icon(self.cart,id)
    if icon then g.draw(icon,70,56) end
    local name=Inventory.name(self.cart,id)
    f:draw(name,145,64,{align="center"})
    f:draw(self.text:message(435,35).." "..Inventory.count(self.player,id),38,116,{align="center"})
    g.draw(self.counter,self.amount,96,100)
    f:draw(math.floor(self.quantity/10).."  "..self.quantity%10,152,116,{align="center"})
    f:draw(self.text:message(435,38,{self.quantity*price(self,id)}),237,116,{align="right"})
    if self.page=="quantity" then
      local prompt=self.text:message(435,12,name)
      if f:width(prompt)>248 then prompt=prompt:match("%? (.+)") or prompt end
      f:draw(prompt,128,36,white)
      self.button(34,74)
      self.button(222,74)
      self.button(50,165)
      self.button(204,165)
      f:draw(self.text:message(802,39),50,157,white)
      f:draw(self.cancel,204,157,white)
      f:draw("-",34,66,white)
      f:draw("+",222,66,white)
    else
      local amount=self.quantity*price(self,id)
      local prompt=self.text:message(435,14,{name,amount})
      f:draw(prompt,128,36,white)
      self.wide(64,165); self.wide(192,165)
      self.cursor(self.no and 192 or 64,165)
      f:draw(self.text:message(191,42),64,157,white)
      f:draw(self.text:message(191,43),192,157,white)
    end
  end
  if self.notice then window(self,self.notice) end
end
return Mart
