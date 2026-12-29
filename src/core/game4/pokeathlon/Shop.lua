-- The two counters of the Dome that take Athlete Points: the prizes of the
-- day and the Data Cards (commands 771 and 772, shop_menu.c kinds 3 and 4).
-- They look like any other shop, but sell one of a thing and only once: a
-- prize per day, a card for ever.
local Art=require("src.core.game4.UiArt")
local Binary=require("src.import.gen5.Binary")
local Dialogue=require("src.core.game4.Dialogue")
local Font=require("src.core.game4.Font")
local Inventory=require("src.core.game4.Inventory")
local Sound=require("src.core.game4.field.Sound")
local Save=require("src.core.game4.pokeathlon.Save")
local floor=math.floor
local Shop={}
Shop.__index=Shop
local path="a/0/6/0"
local white={color={1,1,1},shadow={.29,.29,.29},align="center"}
local right={color=white.color,shadow=white.shadow,align="right"}
local firstCard,apricorns=505,{485,491}

-- Where the lists lie in the main program, Sunday first and the same again
-- for players with the National Pokédex; then the cards, six at a time.
local prizes={[0]=0xFBC82,0xFBCD6,0xFBCF2,0xFBD2A,0xFBD46,0xFBD62,0xFBD7E,0xFBDB6,0xFBDEA,0xFBE1E,0xFBE52,0xFBE86,
  0xFBEBA,0xFBEEE}
local cards={[0]=0xFBCBA,0xFBD0E,0xFBD9A,0xFBC9E,0xFBBA4}

local function list(cart,at)
  local r,out=Binary.reader(cart:tableAt("arm9",at,64)),{}
  for i=0,15 do
    local id=r.u16(i*4)
    if id==0xFFFF then break end
    out[i+1]={id=id,price=r.u16(i*4+2)}
  end
  return out
end
-- What is on offer: {id,price} and whether it is gone already.
function Shop.prizes(cart,p,day)
  local out=list(cart,prizes[(day or tonumber(os.date("%w")))+(p.nationalDex and 7 or 0)])
  for i,v in ipairs(out) do v.sold=Save.bought(p,i-1) end
  return out
end
-- The day's prizes are gone once as many were bought as there are.
function Shop.hasPrizes(cart,p)
  for _,v in ipairs(Shop.prizes(cart,p)) do if not v.sold then return true end end
  return false
end
function Shop.cards(cart,p)
  local out=list(cart,cards[math.min(4,floor(Save.nextCard(p)/6))])
  for _,v in ipairs(out) do v.sold=Save.card(p,v.id-firstCard) end
  return out
end

function Shop.new(game,kind,done)
  local text=Dialogue.new(game.cart)
  local self=setmetatable({game=game,cart=game.cart,player=game.player,audio=game.audio,kind=kind,done=done,text=text,
    selection=1,page="list",cancel=text:message(435,17)},Shop)
  self:fill()
  return self
end
function Shop.open(game,kind,done)
  game.menu,game.fieldPanel=Shop.new(game,kind,done),true
  return game.menu
end
function Shop:fill()
  self.goods=Shop[self.kind](self.cart,self.player)
  self.items={}
  for i,v in ipairs(self.goods) do self.items[i]=v.id end
end
function Shop:close()
  self.game.menu,self.game.fieldPanel=nil,nil
  self.done()
end

local function apricorn(id) return id>=apricorns[1] and id<=apricorns[2] and tostring(id-apricorns[1]) end
function Shop:owned(id)
  local tree=apricorn(id)
  if tree then return (self.player.apricorns or {})[tree] or 0 end
  if self.kind=="cards" then return Save.card(self.player,id-firstCard) and 1 or 0 end
  return Inventory.count(self.player,id)
end
local function space(self,id)
  if apricorn(id) then return self:owned(id)<99 end
  return self.kind=="cards" or Inventory.space(self.player,id)>0
end

function Shop:choose()
  local good=self.goods[self.selection]
  if not good then return end
  Sound.effect(self,Sound.select)
  local gone=self.text:message(435,self.kind=="prizes" and 25 or 26)
  if good.sold then self.notice=gone
  elseif Save.points(self.player)<good.price then self.notice=self.text:message(435,48)
  elseif not space(self,good.id) then self.notice=gone
  else self.page,self.no="confirm",false end
end

function Shop:buy()
  local p,good=self.player,self.goods[self.selection]
  local tree=apricorn(good.id)
  if tree then
    p.apricorns=p.apricorns or {}
    p.apricorns[tree]=(p.apricorns[tree] or 0)+1
  elseif self.kind=="prizes" then Inventory.add(p,good.id,1) end
  if self.kind=="prizes" then Save.buyToday(p,self.selection-1) else Save.buyCard(p,good.id-firstCard) end
  Save.addPoints(p,-good.price)
  self.notice=(tree or self.kind=="cards") and self.text:message(435,49)
    or self.text:message(435,15,{self.text:message(222,good.id),self.text:message(226,Inventory.pocket(good.id)-1)})
  Sound.effect(self,1603)
  self.page="list"
  self:fill()
end

function Shop:keypressed(key)
  local back=key=="x" or key=="escape" or key=="backspace"
  local confirm=key=="z" or key=="return" or key=="space"
  if self.notice then
    if back or confirm then
      -- A message with a second half shows that one next.
      local rest=self.notice:match("\r(.*)")
      self.notice=rest
    end
    return
  end
  if self.page=="confirm" then
    if back or confirm and self.no then self.page="list";Sound.effect(self,Sound.prompt)
    elseif confirm then self:buy()
    elseif key=="left" or key=="right" or key=="up" or key=="down" then
      self.no=not self.no;Sound.effect(self,Sound.select)
    end
  elseif back then Sound.effect(self,Sound.cancel);self:close()
  elseif confirm then self:choose()
  else
    local by=({up=-2,down=2,left=-1,right=1})[key]
    local at=by and self.selection+by
    if at and self.items[at] then self.selection=at;Sound.effect(self,Sound.select) end
  end
end

function Shop:mousepressed(x,y)
  if x<0 or y<0 or x>=512 or y>=384 then return end
  x,y=floor(x/2),floor(y/2)
  if self.notice then return self:keypressed("z") end
  if self.page=="confirm" then
    if y>=148 and y<184 and (math.abs(x-64)<=40 or math.abs(x-192)<=40) then
      self.no=x>=128
      self:keypressed("z")
    end
    return
  end
  local page=floor((self.selection-1)/6)
  if y>=36 and y<156 then
    local i=page*6+floor((y-36)/40)*2+floor(x/128)+1
    if self.items[i] then self.selection=i;self:choose() end
  elseif y>=156 then
    if x>=184 then self:keypressed("x")
    else
      local to=x<64 and page-1 or x>=96 and page+1 or page
      if to~=page and self.items[to*6+1] then self.selection=to*6+1;Sound.effect(self,Sound.select) end
    end
  end
end

function Shop:update() end

local function load(self)
  local cart=self.cart
  self.font=Font.new(cart)
  self.base=Art.screen(cart,path,16,17,15,{opaque=true})
  self.confirmBg=Art.screen(cart,path,16,20,15,{opaque=true})
  self.slot=Art.screen(cart,path,16,18,15)
  self.card=love.graphics.newQuad(0,36,128,40,256,192)
  self.highlight=Art.cell(cart,path,23,24,0,22,1)
  self.button=Art.cell(cart,path,23,24,6,22,0)
  self.wide=Art.cell(cart,path,23,24,20,22,0)
  self.cursor=Art.cell(cart,path,23,24,21,22,1)
end

function Shop:draw()
  if not self.font then load(self) end
  local g,f,text=love.graphics,self.font,self.text
  local list=self.page=="list"
  g.setColor(1,1,1)
  g.draw(list and self.base or self.confirmBg)
  f:draw(text:message(435,33),12,8,{color=white.color,shadow=white.shadow})
  f:draw(text:message(435,32,{("%6d"):format(Save.points(self.player))}),242,8,right)
  if list then
    local price={}
    for _,v in ipairs(self.goods) do price[v.id]=not v.sold and text:message(435,19,{v.price}) or "" end
    require("src.core.game4.Bag").drawGrid(self,3,36,function(id) return price[id] end)
    local pages,page=math.max(1,math.ceil(#self.items/6)),math.ceil(self.selection/6)
    if page>1 then f:draw("←",32,165,white) end
    f:draw(text:message(435,43,{page,pages}),80,165,white)
    if page<pages then f:draw("→",128,165,white) end
    self.button(220,173)
    f:draw(self.cancel,220,165,white)
  else
    local good=self.goods[self.selection]
    local icon=Inventory.icon(self.cart,good.id)
    if icon then g.draw(icon,70,56) end
    f:draw(Inventory.name(self.cart,good.id),145,64,{align="center"})
    f:draw(text:message(435,35).." "..self:owned(good.id),38,116,{align="center"})
    f:draw(text:message(435,19,{good.price}),237,116,{align="right"})
    local lines=f:wrap(text:message(435,46,{text:message(223,good.id)}),240)
    f:draw(table.concat(lines," "),128,36,white)
    self.wide(64,165);self.wide(192,165)
    self.cursor(self.no and 192 or 64,165)
    f:draw(text:message(191,42),64,157,white)
    f:draw(text:message(191,43),192,157,white)
  end
  if self.notice then
    g.setColor(1,1,1)
    local lines=f:wrap((self.notice:gsub("\r.*","")),222)
    local y=182-16*#lines
    g.rectangle("fill",4,y-4,248,16*#lines+8,5,5)
    f:draw(table.concat(lines,"\n"),16,y)
  end
end

return Shop
